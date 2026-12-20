#!/bin/bash
# Devolve ao www-data (uid/gid 33) tudo em /srv/nextcloud/davi/files que tiver outro dono,
# e atualiza o cache do Nextcloud para a pasta afetada.
set -e
F="/srv/nextcloud/davi/files"
echo "===== itens com dono diferente de 33:33 (antes) ====="
find "$F" \( ! -user 33 -o ! -group 33 \) -printf '%u:%g\n' | sort | uniq -c
echo "===== corrigindo dono ====="
find "$F" \( ! -user 33 -o ! -group 33 \) -exec chown -h 33:33 {} +
echo "===== itens com dono diferente de 33:33 (depois) ====="
find "$F" \( ! -user 33 -o ! -group 33 \) | wc -l
echo "===== atualizando cache do Nextcloud ====="
podman exec -u 33 nextcloud-app php occ files:scan --path="davi/files/Músicas/My Bloody Valentine"
echo "===== FIM ====="
