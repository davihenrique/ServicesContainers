#!/bin/sh
# Sobe o httpd da página do guia, agenda a criação do login administrador e passa para o
# SQL Server (processo principal do container).
# Roda como root (user: root no compose) só para acertar o dono de /var/opt/mssql, a pasta
# ./data do host: tudo o mais roda como o usuário mssql da imagem.
set -eu

# Confere a política de senha do SQL Server antes de subir: com senha fraca ele sai logo no
# setup e o container fica reiniciando, com o erro perdido no meio do log.
# Regra: 8+ caracteres e 3 dos 4 grupos (maiúscula, minúscula, número, símbolo).
senha_forte() {
  [ "${#2}" -ge 8 ] || { echo "start.sh: $1 tem ${#2} caracteres, o mínimo é 8 (mude o secret no Gitea)" >&2; return 1; }
  grupos=0
  for classe in '[A-Z]' '[a-z]' '[0-9]' '[^A-Za-z0-9]'; do
    if printf '%s' "$2" | grep -q "$classe"; then grupos=$((grupos + 1)); fi
  done
  [ "$grupos" -ge 3 ] || { echo "start.sh: $1 precisa de 3 destes: maiúscula, minúscula, número, símbolo (mude o secret no Gitea)" >&2; return 1; }
}
senha_forte MSSQL_SA_PASSWORD "$MSSQL_SA_PASSWORD" || exit 1
senha_forte MSSQL_PASSWORD "$MSSQL_PASSWORD" || exit 1

# A pasta ./data do host nasce com dono root: o SQL Server só grava nela como mssql
chown -R mssql:mssql /var/opt/mssql

# Troca este shell pelo comando, rodando como mssql (setpriv vem no util-linux da imagem
# Ubuntu; su como reserva). O ambiente (MSSQL_*, ACCEPT_EULA) é mantido.
exec_como_mssql() {
  export HOME=/var/opt/mssql
  if command -v setpriv >/dev/null 2>&1; then
    exec setpriv --reuid=mssql --regid=mssql --init-groups "$@"
  fi
  exec su -s /bin/sh -p mssql -c 'exec "$0" "$@"' "$@"
}

# Página com o login administrador preenchido (credenciais.awk). Vai para /tmp/www: a senha
# fica só na memória/disco temporário do container, nunca na imagem nem no volume.
rm -rf /tmp/www && mkdir -p /tmp/www
busybox-static awk -f /credenciais.awk /www/index.html > /tmp/www/index.html

# Porta 8080 do container -> 127.0.0.1:20520 no host (roda como o usuário mssql da imagem)
# -u: depois do bind, o httpd deixa de ser root
busybox-static httpd -p 8080 -h /tmp/www -u mssql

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

exec_como_mssql /opt/mssql/bin/sqlservr
