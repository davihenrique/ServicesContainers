# PostgreSQL do srv01

Um servidor PostgreSQL rodando no `srv01`, para usar em projetos e testes.

## Dados de conexão

| | |
|---|---|
| **Servidor** | `srv01.tail5569e.ts.net` |
| **Porta** | `5432` (padrão) |
| **Usuário** | o do secret `POSTGRES_USER` no Gitea (superusuário) |
| **Senha** | a do secret `POSTGRES_PASSWORD` no Gitea |
| **Banco inicial** | `postgres` |
| **Onde funciona** | só em aparelhos conectados ao **Tailscale** |

> O banco não está aberto na internet nem na rede local: o acesso passa pelo Tailscale, que já criptografa a conexão. Por isso o servidor não usa SSL: use `sslmode=disable` (ou `prefer`, o padrão da maioria dos clientes).

## Testar

```sh
psql "postgresql://USUARIO@srv01.tail5569e.ts.net:5432/postgres" -c "select version();"
```

## Criar um banco e um usuário para o seu projeto

Evite usar o superusuário nas aplicações: crie um usuário por projeto.

```sql
CREATE USER meuapp WITH PASSWORD 'troque-esta-senha';
CREATE DATABASE meuapp OWNER meuapp;
```

## Como usar

### String de conexão (URL)

```
postgresql://meuapp:SENHA@srv01.tail5569e.ts.net:5432/meuapp
```

### .NET (Npgsql)

```
Host=srv01.tail5569e.ts.net;Port=5432;Database=meuapp;Username=meuapp;Password=SENHA
```

### JDBC (Java, DBeaver, IntelliJ)

```
jdbc:postgresql://srv01.tail5569e.ts.net:5432/meuapp
```

### Python (psycopg)

Requer `pip install "psycopg[binary]"`:

```python
import psycopg

with psycopg.connect("postgresql://meuapp:SENHA@srv01.tail5569e.ts.net:5432/meuapp") as conn:
    print(conn.execute("select now()").fetchone())
```

### Node.js (pg)

```js
import pg from "pg";

const client = new pg.Client("postgresql://meuapp:SENHA@srv01.tail5569e.ts.net:5432/meuapp");
await client.connect();
console.log((await client.query("select now()")).rows);
```

### Interface gráfica

DBeaver, pgAdmin, DataGrip ou a extensão PostgreSQL do VS Code: crie uma conexão PostgreSQL com os dados da tabela acima.

## Backup e restauração

Do seu computador (precisa do `pg_dump` da mesma versão do servidor ou mais nova):

```sh
pg_dump -h srv01.tail5569e.ts.net -U meuapp -Fc meuapp > meuapp.dump
pg_restore -h srv01.tail5569e.ts.net -U meuapp -d meuapp --clean meuapp.dump
```

No servidor, de todos os bancos de uma vez:

```sh
sudo podman exec postgres sh -c 'pg_dumpall -U "$POSTGRES_USER"' > backup.sql
```

## Problemas comuns

| Sintoma | Causa provável |
|---|---|
| Não conecta, tempo esgotado | O aparelho não está no Tailscale, ou o Tailscale está desligado |
| `server does not support SSL` | O cliente exige SSL: use `sslmode=disable` ou `prefer` |
| `password authentication failed` | Usuário ou senha errados. `POSTGRES_USER` e `POSTGRES_PASSWORD` só valem na criação do banco: se mudaram no Gitea depois, os antigos continuam valendo |
| `pg_dump: server version mismatch` | O `pg_dump` local é mais antigo que o servidor: atualize o cliente |

## Detalhes técnicos

- **Servidor:** imagem oficial `postgres:18-alpine` (`postgres/` no repo ServicesContainers).
- **Portas:** banco em `127.0.0.1:5432` e esta página em `127.0.0.1:20510`, publicados no tailnet pelo `tailscale serve`: TCP puro na 5432 e HTTPS na 20510.
- **Dados:** `/opt/postgres/data` no servidor.
- **Esta página:** gerada a partir do `postgres/GUIA.md` no build da imagem. Para mudar o texto, edite o arquivo e faça o deploy.
