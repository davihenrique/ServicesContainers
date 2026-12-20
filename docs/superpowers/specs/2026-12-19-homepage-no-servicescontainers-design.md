# Homepage como serviço do ServicesContainers

## Intenção

Separar responsabilidades entre dois repos que convivem:

- **ServicesContainers** cuida do container da homepage e versiona os dados: `services.json` e os ícones (`imgs/*.svg`).
- **HomePageServer** cuida só do código da aplicação (Angular).

Um push em qualquer um dos dois atualiza a homepage no srv01.

## Objetivos

- Criar a pasta `homepage/` no ServicesContainers, com `compose.yml`, `Dockerfile`, `nginx.conf`, `update.sh`, `services.json` e `imgs/`.
- Construir a imagem a partir de um `git clone` do HomePageServer, feito no servidor, em `/opt/homepage/src`.
- Fazer os dois repos dispararem o mesmo `update.sh`.

## Não objetivos

- Mudar a aplicação Angular, além de ajustes de caminho.
- Mudar a porta: continua `127.0.0.1:20010`, e o HTTPS da 443 continua pelo `tailscale serve`.

## Anti-objetivos

- A homepage não pode ficar fora do ar por causa de um build quebrado. A imagem é construída antes e o container só é trocado se o build passar.
- Nenhum segredo novo no CI. O clone usa uma deploy key somente leitura que fica no servidor.

## Restrições

- O podman como root não alcança URLs do tailnet. Por isso o container usa rede *host*, e o nginx fala com o Kuma em `127.0.0.1:20910`.
- O HomePageServer é privado no Gitea. O clone usa `~/.ssh/homepage_clone` (criada para isso), cadastrada como Deploy Key de leitura em GH/HomePageServer (passo manual do usuário).
- O deploy do ServicesContainers roda `podman compose down/up --build`, que é genérico para todos os serviços.

## Abordagens consideradas

1. **Escolhida: clone no host + script `update.sh`.** O clone ou fetch acontece fora do build, e a imagem usa o código clonado como contexto. O cache do podman fica correto: muda o código, muda a camada. Os dois repos chamam o mesmo script, e o deploy genérico ganha um gancho opcional por serviço.
2. **Clone dentro do Dockerfile, com build secret.** Exige furar o cache a cada deploy e montar a chave no build. É mais frágil.
3. **Build do Angular na CI do HomePageServer, com rsync do resultado.** É o modelo atual. Não atende ao pedido de clonar e construir pelo container do ServicesContainers.

## Desenho

- **`homepage/Dockerfile`** (contexto `/opt/homepage`): estágio `node` que copia `src/` (o clone), roda `npm ci` e `npm run build`; depois um estágio `nginx:alpine` com o `browser/`.
- **`homepage/compose.yml`**:
  - `network_mode: host`;
  - volumes `nginx.conf`, `services.json` em `/usr/share/nginx/html/data/services.json` e `imgs/` em `/usr/share/nginx/html/data/icons`, todos `:ro`.
- **`homepage/nginx.conf`**: `listen 127.0.0.1:20010`; `services.json` sem cache; proxy `/api/uptime/` para `http://127.0.0.1:20910/api/status-page/`.
- **`homepage/update.sh [ref]`**:
  - clona ou atualiza `src/` no `ref` (padrão: `main`);
  - `podman compose build`, depois `up -d`;
  - usa `flock` para que dois deploys simultâneos não colidam.
- **Deploy genérico (`restart-changed.sh`)**: se o serviço tiver um `update.sh`, ele é chamado no lugar do `down/up` padrão.
- **HomePageServer**:
  - o workflow, no push para `main`, faz `ssh davi@srv01 sh /opt/homepage/update.sh <sha>`;
  - saem do repo `deploy/`, `Dockerfile`, `docker-compose.yml` e o build/rsync da CI;
  - `public/data` fica só com um exemplo, para desenvolvimento local.
- **Limpeza**:
  - o tratamento de arquivo na raiz (`services.json`) sai dos scripts de deploy;
  - remover `/opt/services.json`, o quadlet rootless e `~/homepage`.
- **Monitor**: novo monitor AutoKuma para o container `homepage`.

## Deixado para quem constrói

- A versão do Node da imagem de build. Decisão minha: a mesma da CI atual, Node 24.
- O ID do monitor no AutoKuma. Decisão minha: `homepage`.
