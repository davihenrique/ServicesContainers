# SQL Server + página com o guia de conexão (GUIA.md convertido para HTML no build).
# A página é servida pelo httpd de um BusyBox estático, que roda ao lado do sqlservr.
# O login e a senha não entram na imagem: o start.sh os coloca na página (credenciais.awk).

# GUIA.md -> index.html
FROM docker.io/library/alpine:latest AS pagina
RUN apk add --no-cache lowdown
COPY GUIA.md pagina.sh /src/
RUN sh /src/pagina.sh "SQL Server · srv01" /src/GUIA.md > /index.html

# BusyBox estático (com o applet httpd): roda na imagem Ubuntu sem instalar pacotes
FROM docker.io/library/busybox:musl AS busybox

FROM mcr.microsoft.com/mssql/server:2025-latest
COPY --from=busybox /bin/busybox /usr/local/bin/busybox-static
COPY --from=pagina /index.html /www/index.html
COPY start.sh credenciais.awk /

# O ENTRYPOINT da imagem (permissions_check.sh) é mantido: ele roda o CMD no fim
CMD ["sh", "/start.sh"]
