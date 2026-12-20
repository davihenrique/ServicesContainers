# Proxy SOCKS5 do srv01

Um proxy SOCKS5 que faz o tráfego sair pela internet de casa, pelo servidor `srv01`. Serve para acessar um site ou serviço como se você estivesse em casa, mesmo estando fora.

## Dados de conexão

| | |
|---|---|
| **Tipo** | SOCKS5 |
| **Servidor** | `srv01.tail5569e.ts.net` |
| **Porta** | `20410` |
| **Usuário e senha** | nenhum |
| **Onde funciona** | só em aparelhos conectados ao **Tailscale** |

> O proxy não está aberto na internet nem na rede local: o acesso passa pelo Tailscale, e quem não está no tailnet não consegue conectar. Por isso ele não tem senha.

## DNS: `socks5` ou `socks5h`

- **`socks5h`** (recomendado): o servidor resolve os nomes. O site vê o DNS de casa, e endereços internos da rede de casa funcionam.
- **`socks5`**: o seu aparelho resolve o nome e manda só o IP para o proxy.

No navegador, a opção equivalente ao `socks5h` costuma se chamar "usar o proxy para DNS" ou "Proxy DNS".

> O proxy só sai por IPv4. Com `socks5h` isso não importa, porque o servidor escolhe o endereço IPv4. Com `socks5`, se o seu aparelho resolver o site para IPv6, a conexão falha com "host unreachable": por isso, prefira `socks5h`.

## Testar

O comando mostra o IP público com que você sai. Com o proxy, deve ser o IP de casa:

```sh
curl --socks5-hostname srv01.tail5569e.ts.net:20410 https://ifconfig.me
```

## Como usar

### Firefox

Configurações → Geral → Configurações de rede → **Configurar conexão**:

1. **Configuração manual de proxy**
2. **Host SOCKS**: `srv01.tail5569e.ts.net`, **Porta**: `20410`
3. Marque **SOCKS v5** e **Usar proxy para DNS ao utilizar SOCKS v5**

Só o Firefox passa pelo proxy; o resto do sistema não muda.

### Chrome, Edge e Brave

Eles usam o proxy do sistema, então o mais simples é abrir uma janela separada já com o proxy:

```sh
chrome --proxy-server="socks5://srv01.tail5569e.ts.net:20410" --user-data-dir="$HOME/.chrome-proxy"
```

No Windows, troque `chrome` pelo caminho do executável (por exemplo `"C:\Program Files\Google\Chrome\Application\chrome.exe"`). O `--user-data-dir` abre um perfil à parte, para não misturar com a janela normal.

### Terminal (curl, git e outros)

Só para um comando:

```sh
curl --proxy socks5h://srv01.tail5569e.ts.net:20410 https://exemplo.com
```

Para a sessão inteira, nos programas que respeitam as variáveis de ambiente:

```sh
export ALL_PROXY=socks5h://srv01.tail5569e.ts.net:20410
```

No PowerShell:

```powershell
$env:ALL_PROXY = "socks5h://srv01.tail5569e.ts.net:20410"
```

Só no git:

```sh
git config --global http.proxy socks5h://srv01.tail5569e.ts.net:20410
# para desfazer:
git config --global --unset http.proxy
```

### SSH

```sh
ssh -o ProxyCommand="nc -X 5 -x srv01.tail5569e.ts.net:20410 %h %p" usuario@destino
```

### Python (requests)

Requer `pip install requests[socks]`:

```python
import requests

proxies = {"http": "socks5h://srv01.tail5569e.ts.net:20410",
           "https": "socks5h://srv01.tail5569e.ts.net:20410"}
print(requests.get("https://ifconfig.me", proxies=proxies).text)
```

### Celular

O Android e o iOS não têm configuração de SOCKS para o sistema inteiro: use um navegador ou app com suporte a SOCKS5, com os mesmos dados de conexão. Para mandar **todo** o tráfego do aparelho por casa, o caminho é o *exit node* do Tailscale, não este proxy.

## Problemas comuns

| Sintoma | Causa provável |
|---|---|
| Não conecta, tempo esgotado | O aparelho não está no Tailscale, ou o Tailscale está desligado |
| `host unreachable` em alguns sites | O aparelho resolveu o site para IPv6 (modo `socks5`): use `socks5h` ou marque "Proxy DNS" |
| Funciona no `curl`, mas não no app | O app ignora `ALL_PROXY`: configure o proxy dentro do próprio app |

## Detalhes técnicos

- **Servidor:** Dante, num container Alpine (`proxy/` no repo ServicesContainers).
- **Portas:** proxy em `127.0.0.1:20410` e esta página em `127.0.0.1:20411`, publicados no tailnet pelo `tailscale serve`: TCP puro na 20410 e HTTPS na 20411.
- **Esta página:** gerada a partir do `proxy/GUIA.md` a cada start do container. Para mudar o texto, edite o arquivo e faça o deploy.
