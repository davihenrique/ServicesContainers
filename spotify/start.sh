#!/bin/sh
# Sobe a tela virtual, a placa de som falsa, o noVNC e o Spotify (reiniciado se fechar).
set -u

mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
rm -f /tmp/.X99-lock /tmp/.X11-unix/X99
# PID velho do PulseAudio sobrevive ao restart do container e o impede de subir
rm -rf "$XDG_RUNTIME_DIR/pulse" /tmp/pulse-*

Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &

# -n: ignora o default.pa; carrega so o socket local e o null sink
pulseaudio -n --daemonize=no --exit-idle-time=-1 \
  -L module-native-protocol-unix \
  -L "module-null-sink sink_name=fake sink_properties=device.description=Fake" &

i=0
until [ -e /tmp/.X11-unix/X99 ] && pactl info >/dev/null 2>&1; do
  i=$((i + 1))
  if [ "$i" -gt 100 ]; then
    echo "Xvfb/PulseAudio nao subiram" >&2
    exit 1
  fi
  sleep 0.2
done
pactl set-default-sink fake

# VNC com senha (o noVNC pede ao conectar). O arquivo evita a senha na linha de comando.
if [ -z "${VNC_PASSWORD:-}" ]; then
  echo "VNC_PASSWORD nao definida" >&2
  exit 1
fi
x11vnc -storepasswd "$VNC_PASSWORD" "$XDG_RUNTIME_DIR/vncpasswd" >/dev/null
unset VNC_PASSWORD
x11vnc -display :99 -forever -shared -rfbauth "$XDG_RUNTIME_DIR/vncpasswd" -localhost -rfbport 5900 -quiet &
websockify --web /usr/share/novnc 6080 localhost:5900 &

while true; do
  dbus-run-session -- spotify --no-zygote --no-sandbox --disable-gpu
  echo "spotify saiu (codigo $?), reiniciando em 5s" >&2
  sleep 5
done
