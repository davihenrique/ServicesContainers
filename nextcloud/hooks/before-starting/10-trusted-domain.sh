#!/bin/sh
# Hook "before-starting" da imagem do Nextcloud: roda a cada start do container, como www-data.
# Garante nos trusted_domains o domínio do tailnet (o OVERWRITEHOST do compose.yml, sem a porta)
# e os de EXTRA_TRUSTED_DOMAINS (separados por espaço), sem mexer nos que já existem.
# Nunca falha: um erro aqui impediria o start.

OCC="php /var/www/html/occ"

# Quando o db sobe junto (deploy), ele pode ainda não aceitar conexões: espera até 60 s
i=0
until OUT=$($OCC config:system:get trusted_domains --output=json 2>&1); do
    i=$((i + 1))
    if [ "$i" -ge 30 ]; then
        echo "[trusted-domain] occ não respondeu em 60 s, nada alterado: $OUT" >&2
        exit 0
    fi
    sleep 2
done

for DOMAIN in ${OVERWRITEHOST%%:*} $EXTRA_TRUSTED_DOMAINS; do
    if ! JSON=$($OCC config:system:get trusted_domains --output=json); then
        echo "[trusted-domain] não consegui ler trusted_domains, nada alterado" >&2
        exit 0
    fi

    # Já está na lista: nada a fazer
    if printf '%s' "$JSON" | DOMAIN="$DOMAIN" php -r '
        $list = json_decode(stream_get_contents(STDIN), true) ?: [];
        exit(in_array(getenv("DOMAIN"), $list, true) ? 0 : 1);'; then
        continue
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
done
exit 0
