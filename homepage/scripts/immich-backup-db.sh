#!/usr/bin/env bash
# Backup completo do banco do Immich (pg_dumpall, compactado) em /opt/immich/backups.
# Rode antes de atualizar o Immich, principalmente antes de trocar a versão do Postgres.
# As fotos não entram: elas ficam no UPLOAD_LOCATION e a atualização não mexe nelas.
#
# Uso: sem argumentos. Guarda os 5 backups mais recentes e apaga os mais antigos.
#
# Restaurar (com o Immich parado e o banco vazio), conforme a documentação do Immich:
#   gunzip -c /opt/immich/backups/<arquivo>.sql.gz \
#     | sed "s/SELECT pg_catalog.set_config('search_path', '', false);/SELECT pg_catalog.set_config('search_path', 'public, pg_catalog', true);/g" \
#     | podman exec -i immich_postgres psql --dbname=postgres --username=<DB_USERNAME>
set -euo pipefail

CONTAINER="immich_postgres"
ENV_FILE="/opt/immich/.env"
DEST="/opt/immich/backups"
KEEP=5

# Usuário do banco: lido do .env do Immich (sem carregar o arquivo inteiro, que tem a senha)
DB_USER=$(sed -n 's/^DB_USERNAME=//p' "$ENV_FILE" | tr -d '\r"' | tail -n 1)
DB_USER="${DB_USER:-postgres}"

if ! podman container exists "$CONTAINER" ||
  [ "$(podman inspect -f '{{.State.Running}}' "$CONTAINER")" != "true" ]; then
  echo "ERRO: o container $CONTAINER não está rodando" >&2
  exit 1
fi

mkdir -p "$DEST"
chmod 700 "$DEST"

echo "===== versão do Postgres ====="
podman exec "$CONTAINER" psql --username="$DB_USER" --dbname=postgres -tAc 'SHOW server_version;'

echo "===== tamanho do banco e espaço livre ====="
podman exec "$CONTAINER" psql --username="$DB_USER" --dbname=postgres -tAc \
  "SELECT pg_size_pretty(sum(pg_database_size(datname))) FROM pg_database;"
df -h "$DEST" | tail -n 1

FILE="$DEST/immich-db-$(date +%Y%m%d-%H%M%S).sql.gz"
echo "===== gerando $FILE ====="
# Grava num temporário e só renomeia se tudo deu certo: nunca fica um backup pela metade
# com cara de completo. pipefail: uma falha do pg_dumpall derruba o script.
podman exec "$CONTAINER" pg_dumpall --clean --if-exists --username="$DB_USER" | gzip > "$FILE.tmp"
gzip -t "$FILE.tmp"
if ! gunzip -c "$FILE.tmp" | grep -q 'PostgreSQL database cluster dump complete'; then
  rm -f "$FILE.tmp"
  echo "ERRO: o dump não terminou (falta a marca de fim do pg_dumpall)" >&2
  exit 1
fi
mv "$FILE.tmp" "$FILE"
chmod 600 "$FILE"
ls -lh "$FILE"

echo "===== limpando backups antigos (mantém $KEEP) ====="
# shellcheck disable=SC2012 # nomes gerados por este script, sem espaços
ls -1t "$DEST"/immich-db-*.sql.gz | tail -n +$((KEEP + 1)) | while read -r old; do
  echo "apagando $old"
  rm -f "$old"
done

echo "===== OK: backup pronto ====="
