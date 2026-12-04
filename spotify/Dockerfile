# Cliente oficial do Spotify sem tela e sem som.
# Xvfb = tela virtual, PulseAudio com null sink = placa de som falsa que consome o audio
# em tempo real (as musicas duram o tempo normal), noVNC = acesso a tela para o login.
FROM docker.io/library/debian:trixie-slim

# Chave do repositorio apt do Spotify (pubkey_<ultimos 16 digitos do fingerprint>.gpg).
# Se o apt reclamar de assinatura, veja a chave nova em https://www.spotify.com/download/linux/
ARG SPOTIFY_KEY=5384CE82BA52C83A
ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl gpg \
 && curl -fsSL "https://download.spotify.com/debian/pubkey_${SPOTIFY_KEY}.gpg" \
    | gpg --dearmor -o /usr/share/keyrings/spotify.gpg \
 && echo "deb [signed-by=/usr/share/keyrings/spotify.gpg] https://repository.spotify.com stable non-free" \
    > /etc/apt/sources.list.d/spotify.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
    spotify-client \
    xvfb x11vnc novnc websockify \
    pulseaudio pulseaudio-utils \
    dbus dbus-x11 fonts-dejavu-core procps \
 && apt-get purge -y gpg \
 && apt-get autoremove -y \
 && rm -rf /var/lib/apt/lists/*

# A raiz da porta 6080 redireciona para o noVNC, ja conectando e ajustando a tela a janela
RUN printf '%s\n' '<!DOCTYPE html>' \
    '<meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&resize=scale">' \
    > /usr/share/novnc/index.html

RUN useradd -m -u 1000 spotify \
 && mkdir -p /home/spotify/.config/spotify \
 && chown -R spotify:spotify /home/spotify

COPY start.sh /usr/local/bin/start.sh

USER spotify
WORKDIR /home/spotify
ENV DISPLAY=:99 \
    XDG_RUNTIME_DIR=/tmp/runtime-spotify

EXPOSE 6080
CMD ["sh", "/usr/local/bin/start.sh"]
