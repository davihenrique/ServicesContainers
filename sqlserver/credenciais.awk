# Troca os marcadores da página pelo login administrador (do ambiente, que vem dos secrets
# MSSQL_USER e MSSQL_PASSWORD no deploy). Roda no start do container; o resultado vai para
# /tmp/www, que não fica na imagem nem no volume.
#   @@USUARIO@@  -> nome do login
#   @@SENHA@@    -> senha, borrada até clicar, com um botão Copiar

# Escapa o texto para HTML, caractere por caractere (sem gsub: o & na troca do gsub é especial)
function esc(s,    r, i, c) {
  r = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "&") c = "&amp;"
    else if (c == "<") c = "&lt;"
    else if (c == ">") c = "&gt;"
    else if (c == "\"") c = "&quot;"
    else if (c == "'") c = "&#39;"
    r = r c
  }
  return r
}

# Troca todas as ocorrências de ph por val, sem interpretar nada em val
function troca(s, ph, val,    p, r) {
  r = ""
  while ((p = index(s, ph)) > 0) {
    r = r substr(s, 1, p - 1) val
    s = substr(s, p + length(ph))
  }
  return r s
}

BEGIN {
  usuario = "<code>" esc(ENVIRON["MSSQL_USER"]) "</code>"
  senha = "<span class=\"segredo\" title=\"Clique para mostrar\" onclick=\"this.classList.toggle('visivel')\"><code>" \
    esc(ENVIRON["MSSQL_PASSWORD"]) "</code></span> " \
    "<button type=\"button\" onclick=\"navigator.clipboard.writeText(this.previousElementSibling.textContent).then(() => { this.textContent = 'Copiado'; setTimeout(() => this.textContent = 'Copiar', 1500) })\">Copiar</button>"
}

{
  linha = troca($0, "@@USUARIO@@", usuario)
  print troca(linha, "@@SENHA@@", senha)
}
