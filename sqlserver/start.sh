#!/bin/sh
# Sobe o httpd da página do guia, agenda a criação do login administrador e passa para o
# SQL Server (processo principal do container).
set -eu

# Porta 8080 do container -> 127.0.0.1:20520 no host (roda como o usuário mssql da imagem)
busybox-static httpd -p 8080 -h /www

# Cria o login $MSSQL_USER (sysadmin) ou, se já existe, atualiza a senha dele para a do secret.
# Roda em segundo plano, esperando o SQL Server aceitar conexões. As senhas vão por variável
# de ambiente (SQLCMDPASSWORD), nunca na linha de comando.
criar_login() {
  sqlcmd=""
  for c in /opt/mssql-tools18/bin/sqlcmd /opt/mssql-tools/bin/sqlcmd; do
    if [ -x "$c" ]; then sqlcmd="$c"; break; fi
  done
  if [ -z "$sqlcmd" ]; then
    echo "start.sh: sqlcmd não encontrado, login $MSSQL_USER não criado" >&2
    return 1
  fi

  # Escapa ] no nome e ' no nome e na senha (T-SQL)
  nome=$(printf '%s' "$MSSQL_USER" | sed "s/]/]]/g")
  nome_str=$(printf '%s' "$MSSQL_USER" | sed "s/'/''/g")
  senha=$(printf '%s' "$MSSQL_PASSWORD" | sed "s/'/''/g")

  i=0
  until SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" "$sqlcmd" -S localhost -U sa -C -b -Q "SELECT 1" >/dev/null 2>&1; do
    i=$((i + 1))
    if [ "$i" -ge 120 ]; then
      echo "start.sh: SQL Server não respondeu em 4 min, login $MSSQL_USER não criado" >&2
      return 1
    fi
    sleep 2
  done

  SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" "$sqlcmd" -S localhost -U sa -C -b -Q "
    IF SUSER_ID(N'$nome_str') IS NULL
      CREATE LOGIN [$nome] WITH PASSWORD = N'$senha';
    ELSE
      ALTER LOGIN [$nome] WITH PASSWORD = N'$senha';
    ALTER SERVER ROLE sysadmin ADD MEMBER [$nome];
  " >/dev/null && echo "start.sh: login $MSSQL_USER pronto (sysadmin)"
}
criar_login &

exec /opt/mssql/bin/sqlservr
