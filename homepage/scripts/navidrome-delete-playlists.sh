#!/usr/bin/env bash
# Apaga TODAS as playlists do Navidrome (de todos os usuários).
#
# Uso:
#   ./navidrome-delete-playlists.sh        # lista as playlists e pede confirmação
#   ./navidrome-delete-playlists.sh -y     # apaga sem perguntar
#
# Como funciona: para o container, faz backup do banco
# (/opt/navidrome/data/navidrome.db.bak-<data>), remove as playlists direto no
# SQLite e sobe o container de novo.
#
# Obs.: playlists que vêm de arquivos .m3u/.pls/.nsp dentro da pasta de músicas
# são reimportadas no próximo scan. Para sumirem de vez, apague esses arquivos.
set -euo pipefail

CONTAINER="${ND_CONTAINER:-navidrome}"
DATA_DIR="${ND_DATA:-/opt/navidrome/data}"
# Imagem local qualquer que tenha python3 (a do Navidrome não tem).
PY_IMAGE="${PY_IMAGE:-localhost/nextcloud-ffmpeg:latest}"

assume_yes=false
[[ "${1:-}" == "-y" || "${1:-}" == "--yes" ]] && assume_yes=true

db_py() {
    sudo podman run --rm -i -v "$DATA_DIR:/data:z" --entrypoint python3 "$PY_IMAGE" - "$@"
}

LIST_PY='
import sqlite3
c = sqlite3.connect("/data/navidrome.db")
rows = c.execute("""select p.name, p.song_count, coalesce(u.user_name, p.owner_id), coalesce(p.path, "")
                    from playlist p left join user u on u.id = p.owner_id order by p.name""").fetchall()
for name, n, owner, path in rows:
    print(f"  - {name}  ({n} músicas, dono: {owner}{", arquivo: " + path if path else ""})")
print(f"TOTAL={len(rows)}")
'

DELETE_PY='
import sqlite3, shutil, sys, time
c = sqlite3.connect("/data/navidrome.db")
c.execute("pragma wal_checkpoint(TRUNCATE)")
bak = "/data/navidrome.db.bak-" + time.strftime("%Y%m%d-%H%M%S")
shutil.copy("/data/navidrome.db", bak)
for t in ("playlist_tracks", "playlist_fields", "playlist"):
    if c.execute("select 1 from sqlite_master where type=\"table\" and name=?", (t,)).fetchone():
        c.execute(f"delete from {t}")
c.commit()
c.execute("pragma wal_checkpoint(TRUNCATE)")
print("Backup:", bak.replace("/data", sys.argv[1]))
print("Playlists restantes:", c.execute("select count(*) from playlist").fetchone()[0])
'

if ! sudo podman container exists "$CONTAINER"; then
    echo "Erro: container '$CONTAINER' não encontrado." >&2
    exit 1
fi

echo ">> Playlists atuais:"
out=$(db_py <<<"$LIST_PY")
echo "$out" | grep -v '^TOTAL=' || true
total=$(echo "$out" | sed -n 's/^TOTAL=//p')
if [[ "$total" == "0" ]]; then
    echo "Nenhuma playlist para apagar."
    exit 0
fi

if ! $assume_yes; then
    read -r -p "Apagar as $total playlist(s) acima? [s/N] " ans
    [[ "$ans" =~ ^[sSyY]$ ]] || { echo "Cancelado."; exit 0; }
fi

was_running=$(sudo podman inspect -f '{{.State.Running}}' "$CONTAINER")
echo ">> Parando $CONTAINER"
sudo podman stop "$CONTAINER" >/dev/null
trap '[[ "$was_running" == "true" ]] && sudo podman start "$CONTAINER" >/dev/null' EXIT

echo ">> Apagando playlists"
db_py "$DATA_DIR" <<<"$DELETE_PY"

if [[ "$was_running" == "true" ]]; then
    echo ">> Iniciando $CONTAINER"
    sudo podman start "$CONTAINER" >/dev/null
    trap - EXIT
fi
echo ">> Concluído."
