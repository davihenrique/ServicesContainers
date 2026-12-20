#!/usr/bin/env python3
"""Roda os scripts de /opt/homepage/scripts pela homepage (botao Rodar Script), sob demanda.

O systemd do davi escuta 127.0.0.1:20012 (systemd/homepage-scripts.socket) e roda este
script a cada conexao, com o socket na entrada e na saida. O nginx da homepage repassa
/api/scripts/ para essa porta.

  GET  /            lista os scripts: [{"name": "x.sh", "description": "..."}]
  POST /run/<nome>  roda o script (corpo JSON {"args": "texto"}) e devolve a saida aos
                    poucos, em texto. A ultima linha e o marcador [[homepage-exit:<codigo>]].

Os scripts rodam como root (sudo bash <script>), com a senha do sudo de /opt/homepage/.env
(SUDO_PASSWORD, secret do Gitea) ou sem senha, se o .env nao tiver. A entrada do script
e vazia: um script que pergunta algo recebe fim de arquivo. Os argumentos sao separados como no shell (aspas
valem), mas nao passam por um shell. Um script por vez: com outro rodando, a resposta e 409.
Se a pagina fechar no meio, o script continua ate o fim; a saida vai para o journal.
"""
import fcntl
import json
import os
import re
import select
import shlex
import subprocess
import sys

SCRIPTS_DIR = "/opt/homepage/scripts"
# SUDO_PASSWORD, do secret do Gitea (bloco ENV_HOMEPAGE do deploy.yml). Sem ele, o sudo
# precisa ser sem senha.
ENV_FILE = "/opt/homepage/.env"
LOCK_FILE = "/opt/homepage/.scripts.lock"
NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*\.sh$")
EXIT_MARK = "[[homepage-exit:{}]]"


def write(data):
    # A pagina pode ter fechado: o script segue, so a saida para o navegador se perde
    try:
        os.write(1, data)
        return True
    except OSError:
        return False


def respond(status, body, content_type="application/json"):
    if isinstance(body, str):
        body = body.encode()
    write(
        f"HTTP/1.0 {status}\r\nContent-Type: {content_type}; charset=utf-8\r\n"
        f"Content-Length: {len(body)}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n".encode()
        + body
    )


def read_request():
    data = b""
    while b"\r\n\r\n" not in data:
        ready, _, _ = select.select([0], [], [], 5)
        if not ready:
            return None
        chunk = os.read(0, 4096)
        if not chunk or len(data) > 65536:
            return None
        data += chunk
    head, body = data.split(b"\r\n\r\n", 1)
    lines = head.decode("latin-1").split("\r\n")
    method, path, _ = lines[0].split(" ", 2)
    headers = {}
    for line in lines[1:]:
        key, _, value = line.partition(":")
        headers[key.strip().lower()] = value.strip()
    length = min(int(headers.get("content-length", "0") or 0), 65536)
    while len(body) < length:
        ready, _, _ = select.select([0], [], [], 5)
        if not ready:
            break
        chunk = os.read(0, 4096)
        if not chunk:
            break
        body += chunk
    return method, path.split("?", 1)[0], headers, body[:length]


def description(path):
    # Primeiro paragrafo de comentarios depois do shebang, ate uma linha "Uso:"
    lines = []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for i, line in enumerate(f):
                line = line.rstrip("\n")
                if i == 0 and line.startswith("#!"):
                    continue
                if not line.startswith("#"):
                    break
                text = line.lstrip("#").strip()
                if not text or text.lower().startswith("uso"):
                    if lines:
                        break
                    continue
                lines.append(text)
    except OSError:
        pass
    return " ".join(lines)


def list_scripts():
    try:
        names = sorted(os.listdir(SCRIPTS_DIR))
    except OSError:
        names = []
    return [
        {"name": n, "description": description(os.path.join(SCRIPTS_DIR, n))}
        for n in names
        if NAME_RE.match(n) and os.path.isfile(os.path.join(SCRIPTS_DIR, n))
    ]


def sudo_password():
    try:
        with open(ENV_FILE) as f:
            for line in f:
                key, _, value = line.rstrip("\n").partition("=")
                if key.strip() == "SUDO_PASSWORD" and value:
                    return value
    except OSError:
        pass
    return None


def run(name, headers, body):
    if not NAME_RE.match(name) or not os.path.isfile(os.path.join(SCRIPTS_DIR, name)):
        respond("404 Not Found", json.dumps({"error": f"Script {name} não encontrado."}))
        return
    # So JSON: um formulario de outro site nao consegue mandar esse tipo sem o navegador
    # pedir permissao (CORS), e a permissao nunca vem.
    if not headers.get("content-type", "").startswith("application/json"):
        respond("415 Unsupported Media Type", json.dumps({"error": "Esperado JSON."}))
        return
    try:
        args = shlex.split(str(json.loads(body or b"{}").get("args") or ""))
    except (ValueError, AttributeError) as error:
        respond("400 Bad Request", json.dumps({"error": f"Argumentos inválidos: {error}"}))
        return

    lock = open(LOCK_FILE, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        respond("409 Conflict", json.dumps({"error": "Já tem um script rodando. Espere ele terminar."}))
        return

    online = write(
        b"HTTP/1.0 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\n"
        b"Cache-Control: no-store\r\nX-Accel-Buffering: no\r\nConnection: close\r\n\r\n"
    )
    script = ["/bin/bash", os.path.join(SCRIPTS_DIR, name), *args]
    password = sudo_password()
    # Com senha: -S le a senha da entrada, e -k ignora o cache do sudo, para a senha nunca
    # sobrar na entrada do script. Depois dela, a entrada fecha (o script recebe fim de arquivo).
    sudo = ["sudo", "-k", "-S", "-p", ""] if password else ["sudo", "-n"]
    print(f"homepage-scripts: {shlex.join(sudo + script)}", file=sys.stderr, flush=True)
    env = dict(os.environ, LANG="C.UTF-8", TERM="dumb")
    proc = subprocess.Popen(
        sudo + script, stdin=subprocess.PIPE if password else subprocess.DEVNULL,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=SCRIPTS_DIR, env=env,
    )
    if password:
        try:
            proc.stdin.write((password + "\n").encode())
        except OSError:
            pass
        proc.stdin.close()
    while True:
        chunk = os.read(proc.stdout.fileno(), 4096)
        if not chunk:
            break
        sys.stderr.buffer.write(chunk)
        if online:
            online = write(chunk)
    code = proc.wait()
    sys.stderr.buffer.flush()
    print(f"homepage-scripts: {name} terminou com código {code}", file=sys.stderr, flush=True)
    write(("\n" + EXIT_MARK.format(code) + "\n").encode())


def main():
    request = read_request()
    if request is None:
        return
    method, path, headers, body = request
    if method == "GET" and path == "/":
        respond("200 OK", json.dumps(list_scripts()))
    elif method == "POST" and path.startswith("/run/"):
        run(path[len("/run/"):], headers, body)
    else:
        respond("404 Not Found", json.dumps({"error": "Caminho desconhecido."}))


if __name__ == "__main__":
    if sys.stdin.isatty():
        # No terminal: so mostra a lista, para conferir
        print(json.dumps(list_scripts(), indent=2, ensure_ascii=False))
    else:
        main()
