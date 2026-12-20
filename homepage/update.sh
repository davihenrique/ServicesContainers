#!/bin/sh
# Atualiza a homepage: clona/atualiza o HomePageServer (branch main) em src/, constrói a
# imagem e recria o container. Se o build falhar, o container atual continua no ar.
# Chamado pelo deploy dos dois repos (ServicesContainers e HomePageServer), como davi.
#
# O repo é privado: o clone usa a chave ~/.ssh/homepage_clone, cadastrada como Deploy Key
# (somente leitura) no GH/HomePageServer.
set -eu
cd "$(dirname "$0")"

REPO="ssh://git@127.0.0.1:2222/GH/HomePageServer.git"
BRANCH="main"
PODMAN="sudo -n podman"
export GIT_SSH_COMMAND="ssh -i $HOME/.ssh/homepage_clone -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new"

# Um deploy por vez: os dois repos podem disparar juntos
exec 9> .update.lock
flock 9

if [ ! -d src/.git ]; then
  rm -rf src
  git clone -q --depth 1 --branch "$BRANCH" "$REPO" src
else
  git -C src fetch -q --depth 1 origin "$BRANCH"
  git -C src reset -q --hard FETCH_HEAD
  git -C src clean -qfdx
fi
echo "HomePageServer: $(git -C src log -1 --format='%h %s')"

# Widget de recursos e botão Rodar Script: o systemd do usuário roda o stats.py e o
# scripts-runner.py sob demanda (ver systemd/).
# Idempotente: copia as unidades e garante o socket escutando.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
mkdir -p "$HOME/.config/systemd/user"
cp systemd/homepage-stats.socket systemd/homepage-stats@.service \
   systemd/homepage-scripts.socket systemd/homepage-scripts@.service "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now homepage-stats.socket homepage-scripts.socket

# Pasta da lista editada pela página: não está no repo, e o compose não a cria sozinho
mkdir -p user

$PODMAN compose build
# --force-recreate: o podman-compose não recria o container só porque a imagem mudou, e o
# container antigo continuaria no ar. Chega aqui só se o build passou.
$PODMAN compose up -d --force-recreate
