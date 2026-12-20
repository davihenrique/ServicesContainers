# PostgreSQL + página com o guia de conexão (GUIA.md convertido para HTML no build).
# A página é servida pelo httpd de um BusyBox estático, que roda ao lado do postgres.

# GUIA.md -> index.html
FROM docker.io/library/alpine:latest AS pagina
RUN apk add --no-cache lowdown
COPY GUIA.md pagina.sh /src/
RUN sh /src/pagina.sh "PostgreSQL · srv01" /src/GUIA.md > /index.html

# BusyBox estático (com o applet httpd): o mesmo binário serve no Alpine e no Ubuntu
FROM docker.io/library/busybox:musl AS busybox

FROM docker.io/library/postgres:18-alpine
COPY --from=busybox /bin/busybox /usr/local/bin/busybox-static
COPY --from=pagina /index.html /www/index.html
COPY start.sh /start.sh

ENTRYPOINT ["sh", "/start.sh"]
CMD ["postgres"]
