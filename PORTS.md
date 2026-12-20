# Portas

Todas as portas ficam na faixa **20000–20999** e seguem o formato `20 C S P`:

- **C** é a categoria
- **S** é o serviço dentro da categoria (1–9)
- **P** é a porta do serviço: 0 é a principal, 1–9 são as extras

A faixa fica abaixo da faixa efêmera do Linux (32768–60999), usada pelo kernel nas conexões de saída, e longe das portas padrão de serviços conhecidos (8080, 3000, 1080...).

## Acesso pelo Tailscale (HTTPS)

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

## Categorias

| C | Categoria |
|---|-----------|
| 1 | Mídia |
| 2 | Arquivos e documentos |
| 3 | Downloads |
| 4 | Rede |
| 9 | Infra, segurança e monitoramento |

## Mapa

| Porta | Acesso | Serviço | Container | Uso |
|-------|--------|---------|-----------|-----|
| 20110 | HTTPS tailnet | jellyfin | 8096 | Web/API |
| 20120 | HTTPS tailnet | navidrome | 4533 | Web/API (Subsonic) |
| 20130 | HTTPS tailnet | immich | 2283 | Web/API |
| 20140 | HTTPS tailnet | spotify | 6080 | noVNC (login) |
| 20210 | HTTPS tailnet | nextcloud | 80 | Web/WebDAV |
| 20220 | HTTPS tailnet | onlyoffice | 80 | Document Server |
| 20310 | HTTPS tailnet | qbittorrent | 20310 | WebUI (precisa ser igual dentro e fora) |
| 20311 | tcp/udp público | qbittorrent | 20311 | Torrent (igual ao `Session\Port`) |
| 20410 | TCP tailnet | socks5-proxy | 1080 | SOCKS5 |
| 20910 | HTTPS tailnet | uptime-kuma | 3001 | Web |
| 20920 | HTTPS tailnet | vaultwarden | 80 | Cofre de senhas |

## Serviço novo

1. Escolha a categoria e pegue o próximo `S` livre dela.
2. Publique no compose como `"127.0.0.1:20CS0:<porta do container>"` (extras em `20CS1`, `20CS2`...).
3. Depois do deploy, publique no tailnet e libere no firewall (no servidor, uma vez):
   ```
   sudo tailscale serve --bg --yes --https=20CS0 http://127.0.0.1:20CS0
   sudo firewall-cmd --permanent --add-port=20CS0/tcp && sudo firewall-cmd --reload
   ```
   Para um protocolo que não é HTTP, use `--tcp=20CS0 tcp://127.0.0.1:20CS0`.
4. Atualize a tabela acima.
