#!/bin/sh
# Sobe o httpd da página do guia e passa para o entrypoint oficial do postgres.
set -eu

# Porta 8080 do container -> 127.0.0.1:20510 no host. Depois do bind, roda como o usuário postgres.
busybox-static httpd -p 8080 -h /www -u postgres

exec docker-entrypoint.sh "$@"
