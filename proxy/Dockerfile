# Proxy SOCKS5 (Dante) + página com o guia de uso (GUIA.md convertido para HTML).
# Os pacotes entram no build: instalar a cada start dependia do DNS e já falhou.
FROM docker.io/library/alpine:latest

# dante-server: o proxy. lowdown: Markdown -> HTML. busybox-extras: o httpd da página.
RUN apk add --no-cache dante-server lowdown busybox-extras

COPY GUIA.md /guia/GUIA.md
COPY start.sh /start.sh

CMD ["sh", "/start.sh"]
