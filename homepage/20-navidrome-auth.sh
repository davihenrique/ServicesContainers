#!/bin/sh
# Roda como root antes do nginx (entrypoint da imagem nginx). Monta a autenticação do player
# de música (/api/music/ no nginx.conf) a partir de NAVIDROME_USER e NAVIDROME_PASSWORD, que
# vêm do .env (secrets do Gitea). O navegador nunca vê usuário nem senha: o nginx acrescenta
# os parâmetros de login da API Subsonic a cada pedido.
#
# Usa token + salt (t = md5(senha + salt)), não a senha: quem ler o arquivo não descobre a
# senha. O salt é novo a cada start do container.
set -eu

DEST=/etc/nginx/navidrome-auth.conf

# Codifica todos os bytes como %XX: seguro para qualquer caractere no nome do usuário
urlenc() {
  printf '%s' "$1" | od -An -v -tx1 | tr -d ' \n' | sed 's/../%&/g'
}

if [ -z "${NAVIDROME_USER:-}" ] || [ -z "${NAVIDROME_PASSWORD:-}" ]; then
  echo "20-navidrome-auth: NAVIDROME_USER/NAVIDROME_PASSWORD não definidos, player desligado" >&2
  echo 'set $navidrome_auth "";' > "$DEST"
else
  salt=$(head -c 8 /dev/urandom | od -An -v -tx1 | tr -d ' \n')
  token=$(printf '%s%s' "$NAVIDROME_PASSWORD" "$salt" | md5sum | cut -d' ' -f1)
  user=$(urlenc "$NAVIDROME_USER")
  echo "set \$navidrome_auth \"u=$user&t=$token&s=$salt\";" > "$DEST"
fi
chmod 600 "$DEST"
