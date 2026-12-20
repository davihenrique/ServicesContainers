#!/usr/bin/env bash
# Sincroniza com o Nextcloud arquivos alterados direto no disco (/srv/nextcloud).
#
# Uso:
#   ./nextcloud-sync.sh                      # todos os arquivos do usuário davi
#   ./nextcloud-sync.sh Músicas              # só uma pasta (relativa a files/)
#   ./nextcloud-sync.sh "/srv/nextcloud/davi/files/Músicas/U2"   # caminho absoluto também serve
#   NC_USER=outro ./nextcloud-sync.sh        # outro usuário do Nextcloud
#
# O que faz:
#   1. Corrige o dono dos arquivos para www-data (arquivos criados como root/davi
#      ficam invisíveis ou somente-leitura para o Nextcloud).
#   2. Roda "occ files:scan" para atualizar o índice do Nextcloud.
#   3. Roda "occ files:cleanup" para remover do banco entradas órfãs.
set -euo pipefail

CONTAINER="${NC_CONTAINER:-nextcloud-app}"
NC_USER="${NC_USER:-davi}"
HOST_DATA="/srv/nextcloud"            # pasta de dados no host
CT_DATA="/var/www/html/data"          # mesma pasta dentro do container

arg="${1:-}"
arg="${arg%/}"
if [[ -z "$arg" ]]; then
    rel=""
elif [[ "$arg" == "$HOST_DATA/$NC_USER/files"* ]]; then
    rel="${arg#"$HOST_DATA/$NC_USER/files"}"
    rel="${rel#/}"
elif [[ "$arg" == /* ]]; then
    echo "Erro: o caminho precisa estar dentro de $HOST_DATA/$NC_USER/files" >&2
    exit 1
else
    rel="$arg"
fi

scan_path="$NC_USER/files${rel:+/$rel}"
ct_path="$CT_DATA/$scan_path"

occ() { sudo podman exec -u www-data "$CONTAINER" php occ "$@"; }

if ! sudo podman container exists "$CONTAINER"; then
    echo "Erro: container '$CONTAINER' não encontrado." >&2
    exit 1
fi
if ! sudo podman exec "$CONTAINER" test -e "$ct_path"; then
    echo "Erro: '$scan_path' não existe no Nextcloud." >&2
    exit 1
fi

echo ">> Corrigindo permissões em $scan_path"
sudo podman exec "$CONTAINER" chown -R www-data:www-data "$ct_path"

echo ">> Escaneando $scan_path"
occ files:scan --path="$scan_path"

echo ">> Limpando entradas órfãs"
occ files:cleanup

echo ">> Concluído."
