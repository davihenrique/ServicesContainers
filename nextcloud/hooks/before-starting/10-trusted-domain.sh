#!/bin/sh
# Hook "before-starting" da imagem do Nextcloud: roda a cada start do container, como www-data.
# Garante que o domínio do tailnet (o OVERWRITEHOST do compose.yml, sem a porta) esteja nos
# trusted_domains, sem mexer nos que já existem. Nunca falha: um erro aqui impediria o start.

DOMAIN="${OVERWRITEHOST%%:*}"
[ -n "$DOMAIN" ] || exit 0

OCC="php /var/www/html/occ"
if ! JSON=$($OCC config:system:get trusted_domains --output=json); then
    echo "[trusted-domain] não consegui ler trusted_domains, nada alterado" >&2
    exit 0
fi

# Já está na lista: nada a fazer
if printf '%s' "$JSON" | DOMAIN="$DOMAIN" php -r '
    $list = json_decode(stream_get_contents(STDIN), true) ?: [];
    exit(in_array(getenv("DOMAIN"), $list, true) ? 0 : 1);'; then
    exit 0
fi

# Próximo índice livre (maior índice + 1), para não sobrescrever nenhum domínio
INDEX=$(printf '%s' "$JSON" | php -r '
    $list = json_decode(stream_get_contents(STDIN), true) ?: [];
    echo $list ? max(array_keys($list)) + 1 : 0;')

if $OCC config:system:set trusted_domains "$INDEX" --value="$DOMAIN"; then
    echo "[trusted-domain] $DOMAIN adicionado aos trusted_domains (índice $INDEX)"
else
    echo "[trusted-domain] falha ao adicionar $DOMAIN" >&2
fi
exit 0
