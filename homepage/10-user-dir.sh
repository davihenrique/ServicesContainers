#!/bin/sh
# Roda como root antes do nginx (entrypoint da imagem nginx). Os workers do nginx (usuário
# nginx) gravam o services-user.json nesta pasta, montada do host.
set -e
mkdir -p /srv/homepage-user/.tmp
chown -R nginx:nginx /srv/homepage-user
