# SQL Server do srv01

Um servidor Microsoft SQL Server rodando no `srv01`, para usar em projetos e testes.

## Dados de conexão

| | |
|---|---|
| **Servidor** | `srv01.tail5569e.ts.net` |
| **Porta** | `1433` (padrão) |
| **Usuário** | @@USUARIO@@ (administrador, `sysadmin`) |
| **Senha** | @@SENHA@@ |
| **Autenticação** | SQL Server (usuário e senha), não Windows |
| **Edição** | Developer (para desenvolvimento e testes) |
| **Onde funciona** | só em aparelhos conectados ao **Tailscale** |

Clique na senha para mostrar. Usuário e senha vêm dos secrets `MSSQL_USER` e `MSSQL_PASSWORD` do Gitea: o login é criado pelo container, e a senha dele é atualizada para a do secret a cada start. Para trocar, mude o secret e faça o deploy. O `sa` também existe, com a senha do secret `MSSQL_SA_PASSWORD`, mas é de uso interno do container.

> O banco não está aberto na internet nem na rede local: o acesso passa pelo Tailscale, que já criptografa a conexão. O certificado do SQL Server é autoassinado, então os clientes precisam de **TrustServerCertificate** (ou "Confiar no certificado do servidor") ligado.

## Testar

Com o `sqlcmd` (go-sqlcmd ou mssql-tools):

```sh
sqlcmd -S srv01.tail5569e.ts.net,1433 -U USUARIO -C -Q "SELECT @@VERSION"
```

O `-C` confia no certificado do servidor. Note a **vírgula** entre servidor e porta: é o formato do SQL Server.

## Criar um banco e um usuário para o seu projeto

Evite usar o administrador nas aplicações: crie um login por projeto.

```sql
CREATE DATABASE meuapp;
GO
CREATE LOGIN meuapp WITH PASSWORD = 'Troque-Esta-Senha1';
GO
USE meuapp;
CREATE USER meuapp FOR LOGIN meuapp;
ALTER ROLE db_owner ADD MEMBER meuapp;
GO
```

## Como usar

### .NET (Microsoft.Data.SqlClient, Entity Framework)

```
Server=srv01.tail5569e.ts.net,1433;Database=meuapp;User Id=meuapp;Password=SENHA;TrustServerCertificate=True
```

### JDBC (Java, DBeaver, IntelliJ)

```
jdbc:sqlserver://srv01.tail5569e.ts.net:1433;databaseName=meuapp;encrypt=true;trustServerCertificate=true
```

### Python (pyodbc)

Requer o *ODBC Driver 18 for SQL Server* e `pip install pyodbc`:

```python
import pyodbc

conn = pyodbc.connect(
    "DRIVER={ODBC Driver 18 for SQL Server};"
    "SERVER=srv01.tail5569e.ts.net,1433;DATABASE=meuapp;"
    "UID=meuapp;PWD=SENHA;TrustServerCertificate=yes"
)
print(conn.execute("SELECT GETDATE()").fetchone())
```

### Node.js (mssql)

```js
import sql from "mssql";

await sql.connect({
  server: "srv01.tail5569e.ts.net", port: 1433, database: "meuapp",
  user: "meuapp", password: "SENHA",
  options: { trustServerCertificate: true },
});
console.log((await sql.query`SELECT GETDATE() AS agora`).recordset);
```

### Interface gráfica

- **SSMS** (Windows): Nome do servidor `srv01.tail5569e.ts.net,1433`, Autenticação do SQL Server, e marque **Confiar no certificado do servidor**.
- **DBeaver, DataGrip, Azure Data Studio** ou a extensão MSSQL do VS Code: os mesmos dados, com o certificado confiável ligado.

## Backup e restauração

O arquivo é gravado em `/var/opt/mssql/backup` no container, que é `/opt/sqlserver/data/backup` no servidor. No servidor:

```sh
sudo podman exec -u mssql sqlserver mkdir -p /var/opt/mssql/backup
sudo podman exec sqlserver sh -c \
  'SQLCMDPASSWORD="$MSSQL_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S localhost -U "$MSSQL_USER" -C -Q "$1"' - \
  "BACKUP DATABASE meuapp TO DISK = '/var/opt/mssql/backup/meuapp.bak'"
```

Para restaurar, coloque o `.bak` em `/opt/sqlserver/data/backup` e use `RESTORE DATABASE meuapp FROM DISK = '...'`.

## Problemas comuns

| Sintoma | Causa provável |
|---|---|
| Não conecta, tempo esgotado | O aparelho não está no Tailscale, ou o Tailscale está desligado |
| `The certificate chain was issued by an authority that is not trusted` | Falta `TrustServerCertificate=True` (ou `-C` no `sqlcmd`) |
| `Login failed for user` | Usuário ou senha errados: confira os secrets `MSSQL_USER` e `MSSQL_PASSWORD`. Se acabou de subir, o login é criado alguns segundos depois do SQL Server (veja `podman logs sqlserver`) |
| Usou `servidor:1433` e não conectou | No .NET, ODBC e SSMS a porta vai depois de **vírgula**: `servidor,1433` |

## Detalhes técnicos

- **Servidor:** imagem oficial `mcr.microsoft.com/mssql/server:2025-latest` (`sqlserver/` no repo ServicesContainers).
- **Portas:** banco em `127.0.0.1:1433` e esta página em `127.0.0.1:20520`, publicados no tailnet pelo `tailscale serve`: TCP puro na 1433 e HTTPS na 20520.
- **Dados:** `/opt/sqlserver/data` no servidor.
- **Esta página:** gerada a partir do `sqlserver/GUIA.md` no build da imagem. Para mudar o texto, edite o arquivo e faça o deploy. Usuário e senha são preenchidos a cada start do container, a partir do `.env` que o deploy grava com os secrets: não ficam no repo nem na imagem.
