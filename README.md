# ServicesContainers

Serviços do servidor `srv01` (Fedora, podman rootful), cada um numa pasta com seu `compose.yml`.

## Deploy

Todo push em `main` dispara `.gitea/workflows/deploy.yml`:

- **O que mudou:** a comparação é com o commit do **último deploy que deu certo**, gravado em `/opt/.deployed-commit` no fim de cada deploy, e não com o push anterior. Se um deploy falha, o próximo leva também os arquivos dele. Para forçar um deploy completo, apague esse arquivo e rode o workflow manualmente.
- **Arquivos:** os que mudaram dentro de uma pasta de serviço vão para `/opt/<serviço>/` no servidor. Pastas apagadas do repo vão para `/opt/.trash/`.
- **Raiz:** os arquivos da raiz, como este README, não vão para o servidor.
- **Secrets:** cada serviço com secrets tem um bloco `ENV_<SERVIÇO>` no workflow, que vira o `.env` da pasta dele no servidor. Se faltar um secret, nenhum `.env` é gravado.
- **Reinício:** os serviços com arquivos ou `.env` alterados são recriados (`podman compose down` e `up -d --build`). Uma mudança só em comentário também recria o serviço. Um serviço com `update.sh` na pasta roda esse script no lugar do `down`/`up`.

## Homepage

A página inicial (`https://srv01.tail5569e.ts.net`) é dividida entre dois repos:

- **ServicesContainers**, pasta `homepage/`: o container (`compose.yml`, `Dockerfile`, `nginx.conf`, `update.sh`), a lista de serviços (`services.json`) e os ícones (`imgs/*.svg`).
- **HomePageServer**: o código da aplicação (Angular).

Um push em qualquer um dos dois roda o `/opt/homepage/update.sh` no servidor. Ele clona ou atualiza o HomePageServer (branch `main`) em `/opt/homepage/src`, constrói a imagem e só troca o container se o build passar. O clone usa a chave `~/.ssh/homepage_clone` do `davi`, cadastrada como Deploy Key, somente leitura, no repo GH/HomePageServer.

O `services.json` e os ícones são montados no container e servidos em `/data/services.json` e `/data/icons/<nome>.svg`: a mudança aparece sem rebuild do Angular. O formato do `services.json` (versão 2, com seções) está no README do HomePageServer. O campo `icon` é o nome do arquivo em `imgs/`, sem `.svg`. O campo `monitor` é o ID do monitor no Uptime Kuma, que precisa estar na status page `home`.

O `services.json` daqui é a lista **padrão**. Quando a lista é editada pela página (botão Editar), o nginx grava `/opt/homepage/user/services-user.json`, e a página passa a usar esse arquivo. Ele fica fora do repo, e o deploy nunca toca nele. **Restaurar padrão**, na página, apaga o arquivo.

O botão **Rodar Script**, na página, lista os scripts de `homepage/scripts/` (no servidor, `/opt/homepage/scripts`) e roda o escolhido, mostrando a saída ao vivo. Quem roda é o `homepage/scripts-runner.py`, do mesmo jeito que o `stats.py`: o systemd do `davi` escuta `127.0.0.1:20012` (`homepage/systemd/homepage-scripts.socket`), e o nginx repassa `/api/scripts/`. Cada script roda como root (`sudo bash <script>`), com a senha do sudo do `davi` que vem do secret `SUDO_PASSWORD` do Gitea (bloco `ENV_HOMEPAGE`, gravado em `/opt/homepage/.env`). A entrada do script é vazia: script que pergunta algo precisa de uma opção para não perguntar (por exemplo, `-y`), passada no campo Argumentos. Roda um script por vez, e fechar a página não interrompe o script. A descrição na lista é o primeiro parágrafo de comentários do script, logo depois do `#!`. A saída também fica no journal: `journalctl --user -u 'homepage-scripts@*'`.

O **player de música**, na barra fixa do rodapé, toca do Navidrome pela API Subsonic. O nginx repassa `/api/music/<método>` para `127.0.0.1:20120/rest/<método>` e acrescenta o login, então o navegador nunca vê usuário nem senha. Só passam os métodos de leitura que o player usa (playlists, álbuns, busca, capa, áudio e scrobble), e só com GET. O login vem dos secrets `NAVIDROME_USER` e `NAVIDROME_PASSWORD` do Gitea (bloco `ENV_HOMEPAGE`). No start do container, o `homepage/20-navidrome-auth.sh` transforma esses valores em token + salt, gravados em `/etc/nginx/navidrome-auth.conf`, e a senha em si não vai para a configuração do nginx. Use um usuário do Navidrome só para isso, sem admin. Sem os secrets, o player some da página.

O widget de recursos do srv01 (CPU, RAM, discos, temperatura) vem do `homepage/stats.py`. Ele não fica rodando: o systemd do `davi` escuta `127.0.0.1:20011` (`homepage/systemd/homepage-stats.socket`) e roda o script uma vez a cada pedido da página, que o nginx repassa de `/data/stats.json`. Sem a página aberta, nada roda. O `update.sh` instala e ativa essas unidades.

## Uptime Kuma (AutoKuma)

Os monitores, a notificação do Telegram e o host Docker do Uptime Kuma ficam em `autokuma/monitors/`, um arquivo por entidade. O AutoKuma os cria ou atualiza no Kuma, e remove o monitor quando o arquivo sai do repo. Status pages, usuários e configurações gerais continuam na interface do Kuma.

## Portas

Todas as portas ficam na faixa **20000–20999** e seguem o formato `20 C S P`:

- **C** é a categoria
- **S** é o serviço dentro da categoria (1–9)
- **P** é a porta do serviço: 0 é a principal, 1–9 são as extras

A faixa fica abaixo da faixa efêmera do Linux (32768–60999), usada pelo kernel nas conexões de saída, e longe das portas padrão de serviços conhecidos (8080, 3000, 1080...).

**Exceção: bancos de dados.** PostgreSQL e SQL Server ficam nas portas padrão (5432 e 1433), para os clientes e ferramentas funcionarem sem configurar porta. As páginas de guia deles seguem a faixa normal (`20CS0`).

### Acesso pelo Tailscale (HTTPS)

Cada container publica a porta **só em `127.0.0.1`**. O `tailscale serve` atende a mesma porta no IP do tailnet, com HTTPS e o certificado do próprio Tailscale:

```
https://srv01.tail5569e.ts.net:20110  ->  tailscale serve  ->  http://127.0.0.1:20110  ->  container:8096
```

Pela LAN, sem Tailscale, os serviços web não respondem. A exceção é a porta de torrent, que fica aberta para a internet.

**Containers não alcançam as URLs do tailnet.** O `tailscale serve` só aceita conexões que chegam pela interface `tailscale0`, e o host alcança normalmente. Por isso:

- Serviços que conversam entre si usam uma rede podman compartilhada e o nome do container. Nextcloud e OnlyOffice usam a rede `office`, criada uma vez com `sudo podman network create office`.
- O Uptime Kuma roda com `network_mode: host`, para os monitores testarem as URLs reais do tailnet.

A configuração do serve e do firewalld fica no servidor (feita uma vez). Para conferir:

```
tailscale serve status
```

### Categorias

| C | Categoria |
|---|-----------|
| 0 | Entrada |
| 1 | Mídia |
| 2 | Arquivos e documentos |
| 3 | Downloads |
| 4 | Rede |
| 5 | Bancos de dados |
| 9 | Infra, segurança e monitoramento |

### Mapa

| Porta | Acesso | Serviço | Container | Uso |
|-------|--------|---------|-----------|-----|
| 20010 | HTTPS tailnet, porta **443** | homepage | 20010 (rede host) | Página inicial: `https://srv01.tail5569e.ts.net` |
| 20011 | só localhost | homepage (systemd do `davi`) | — | Recursos do srv01 para o widget, sob demanda (`homepage/stats.py`) |
| 20012 | só localhost | homepage (systemd do `davi`) | — | Botão Rodar Script, sob demanda (`homepage/scripts-runner.py`) |
| 20110 | HTTPS tailnet | jellyfin | 8096 | Web/API |
| 20120 | HTTPS tailnet | navidrome | 4533 | Web/API (Subsonic) |
| 20130 | HTTPS tailnet | immich | 2283 | Web/API |
| 20140 | HTTPS tailnet | spotify | 6080 | noVNC (login) |
| 20210 | HTTPS tailnet | nextcloud | 80 | Web/WebDAV |
| 20220 | HTTPS tailnet | onlyoffice | 80 | Document Server |
| 20310 | HTTPS tailnet | qbittorrent | 20310 | WebUI (precisa ser igual dentro e fora) |
| 20311 | tcp/udp público | qbittorrent | 20311 | Torrent (igual ao `Session\Port`) |
| 20410 | TCP tailnet | socks5-proxy | 1080 | SOCKS5 |
| 20411 | HTTPS tailnet | socks5-proxy | 8080 | Guia de uso do proxy (gerado de `proxy/GUIA.md`) |
| 5432 | TCP tailnet | postgres | 5432 | PostgreSQL (porta padrão) |
| 20510 | HTTPS tailnet | postgres | 8080 | Guia de conexão do PostgreSQL (gerado de `postgres/GUIA.md`) |
| 1433 | TCP tailnet | sqlserver | 1433 | SQL Server (porta padrão) |
| 20520 | HTTPS tailnet | sqlserver | 8080 | Guia de conexão do SQL Server (gerado de `sqlserver/GUIA.md`) |
| 20910 | HTTPS tailnet | uptime-kuma | 3001 | Web |
| 20920 | HTTPS tailnet | vaultwarden | 80 | Cofre de senhas |
| 20930 | HTTPS tailnet | Cockpit (do host, fora do repo) | 9090 | Administração do servidor, com o certificado do Tailscale |

### Serviço novo

1. Escolha a categoria e pegue o próximo `S` livre dela.
2. Publique no compose como `"127.0.0.1:20CS0:<porta do container>"` (extras em `20CS1`, `20CS2`...).
3. Depois do deploy, publique no tailnet e libere no firewall (no servidor, uma vez):
   ```
   sudo tailscale serve --bg --yes --https=20CS0 http://127.0.0.1:20CS0
   sudo firewall-cmd --permanent --add-port=20CS0/tcp && sudo firewall-cmd --reload
   ```
   Para um protocolo que não é HTTP, use `--tcp=20CS0 tcp://127.0.0.1:20CS0`.
4. Atualize a tabela acima e, se ele tiver interface web, o `homepage/services.json`.
