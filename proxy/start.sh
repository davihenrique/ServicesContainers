#!/bin/sh
# Gera a página do guia, sobe o httpd e o Dante (processo principal do container).
set -eu

# Interface de saída: a da rota padrão do container. O container só tem IPv4, então o
# Dante ignora os endereços IPv6 ao resolver nomes (external.protocol vem antes de external).
INTF=$(ip route show | awk '/default/ {print $5; exit}')

cat > /etc/sockd.conf <<EOF
logoutput: stderr
internal: 0.0.0.0 port = 1080
external.protocol: ipv4
external: $INTF
socksmethod: none
client pass { from: 0.0.0.0/0 to: 0.0.0.0/0 }
socks pass { from: 0.0.0.0/0 to: 0.0.0.0/0 }
EOF

mkdir -p /www
{
  cat <<'EOF'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Proxy SOCKS5 · srv01</title>
<style>
  :root { color-scheme: light dark; --fg: #1f2328; --bg: #fff; --muted: #59636e; --code: #f6f8fa; --line: #d1d9e0; --accent: #0969da; }
  @media (prefers-color-scheme: dark) { :root { --fg: #e6edf3; --bg: #0d1117; --muted: #9198a1; --code: #161b22; --line: #30363d; --accent: #4493f8; } }
  body { margin: 0; background: var(--bg); color: var(--fg); font: 16px/1.6 system-ui, -apple-system, "Segoe UI", sans-serif; }
  main { max-width: 860px; margin: 0 auto; padding: 32px 20px 64px; }
  h1, h2, h3 { line-height: 1.25; margin: 1.6em 0 .6em; }
  h1 { margin-top: 0; font-size: 2em; }
  h2 { padding-bottom: .3em; border-bottom: 1px solid var(--line); }
  a { color: var(--accent); }
  code { background: var(--code); padding: .15em .35em; border-radius: 6px; font: .9em ui-monospace, SFMono-Regular, Consolas, monospace; }
  pre { background: var(--code); padding: 14px 16px; border-radius: 8px; overflow-x: auto; }
  pre code { padding: 0; background: none; }
  table { border-collapse: collapse; width: 100%; margin: 1em 0; }
  th, td { border: 1px solid var(--line); padding: 6px 12px; text-align: left; vertical-align: top; }
  th { background: var(--code); }
  blockquote { margin: 1em 0; padding: 0 1em; color: var(--muted); border-left: 4px solid var(--line); }
</style>
</head>
<body>
<main>
EOF
  lowdown /guia/GUIA.md
  printf '</main>\n</body>\n</html>\n'
} > /www/index.html

# httpd do BusyBox em segundo plano (porta 8080 do container -> 127.0.0.1:20411 no host)
busybox-extras httpd -p 8080 -h /www

exec sockd
