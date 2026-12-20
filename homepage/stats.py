#!/usr/bin/env python3
"""Recursos do srv01 para o widget da homepage, sob demanda.

O systemd do davi escuta 127.0.0.1:20011 (systemd/homepage-stats.socket) e roda este script
a cada conexao, com o socket na entrada e na saida: ele responde HTTP com o JSON. O nginx
da homepage repassa /data/stats.json para essa porta. So le /proc, /sys e df: nao precisa
de root. Rodar no terminal imprime a resposta, para conferir.
"""
import json
import os
import select
import subprocess
import sys
import time

# Sensores de /sys/class/hwmon mostrados, e o nome na pagina
SENSORS = {"coretemp": "CPU", "k10temp": "CPU", "nvme": "NVMe"}
# Sistemas de arquivos que nao sao disco de verdade
SKIP_FS = ["tmpfs", "devtmpfs", "overlay", "squashfs", "efivarfs"]


def cpu_times():
    with open("/proc/stat") as f:
        values = [int(v) for v in f.readline().split()[1:]]
    idle = values[3] + values[4]  # idle + iowait
    return sum(values), idle


def cpu_percent():
    total1, idle1 = cpu_times()
    time.sleep(0.5)
    total2, idle2 = cpu_times()
    busy = (total2 - total1) - (idle2 - idle1)
    return round(100 * busy / max(total2 - total1, 1), 1)


def memory():
    info = {}
    with open("/proc/meminfo") as f:
        for line in f:
            key, value = line.split(":", 1)
            info[key] = int(value.split()[0]) * 1024
    total = info["MemTotal"]
    return {"total": total, "used": total - info["MemAvailable"]}


def disks():
    args = ["df", "-P", "-B1"] + [f"-x{fs}" for fs in SKIP_FS]
    lines = subprocess.run(args, capture_output=True, text=True, check=True).stdout.splitlines()
    result = []
    for line in lines[1:]:
        parts = line.split()
        mount = parts[5]
        if mount.startswith("/boot"):
            continue
        result.append({"mount": mount, "total": int(parts[1]), "used": int(parts[2])})
    return result


def temperatures():
    result = []
    base = "/sys/class/hwmon"
    for hwmon in sorted(os.listdir(base)):
        try:
            with open(f"{base}/{hwmon}/name") as f:
                label = SENSORS.get(f.read().strip())
            if not label:
                continue
            with open(f"{base}/{hwmon}/temp1_input") as f:
                result.append({"label": label, "celsius": round(int(f.read()) / 1000, 1)})
        except OSError:
            continue
    return result


def main():
    with open("/proc/uptime") as f:
        uptime = int(float(f.read().split()[0]))
    stats = {
        "hostname": os.uname().nodename,
        "cpu": {"percent": cpu_percent(), "count": os.cpu_count(), "load": [round(v, 2) for v in os.getloadavg()]},
        "memory": memory(),
        "disks": disks(),
        "temperatures": temperatures(),
        "uptime": uptime,
    }
    body = json.dumps(stats).encode()
    out = sys.stdout.buffer
    out.write(
        b"HTTP/1.0 200 OK\r\nContent-Type: application/json\r\n"
        + f"Content-Length: {len(body)}\r\nConnection: close\r\n\r\n".encode()
        + body
    )
    out.flush()


def read_request():
    # Le o pedido do nginx ate a linha em branco (ou 2 s), so para nao fechar a conexao
    # com dados pendentes. O conteudo nao importa: a resposta e sempre a mesma.
    if sys.stdin.isatty():
        return
    data = b""
    while b"\r\n\r\n" not in data and len(data) < 8192:
        ready, _, _ = select.select([sys.stdin], [], [], 2)
        if not ready:
            return
        chunk = os.read(sys.stdin.fileno(), 4096)
        if not chunk:
            return
        data += chunk


if __name__ == "__main__":
    read_request()
    main()
