#!/bin/sh
set -eu

cd /certs
if [ ! -e localhost.crt ] && [ ! -e localhost.key ]; then
    (
        umask 077
        tmp=$(mktemp -d)
        trap 'rm -f "$tmp/key" "$tmp/crt"; rmdir "$tmp"' EXIT
        openssl req -x509 -newkey rsa:2048 -nodes -days 365 -sha256 \
            -subj '/CN=localhost' -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
            -addext 'basicConstraints=critical,CA:FALSE' -addext 'extendedKeyUsage=serverAuth' \
            -keyout "$tmp/key" -out "$tmp/crt"
        chmod 644 "$tmp/crt"
        mv "$tmp/key" localhost.key
        mv "$tmp/crt" localhost.crt
    )
elif [ ! -s localhost.crt ] || [ ! -s localhost.key ]; then
    echo 'Incomplete certificate pair in nginx/certs. Restore both localhost.crt and localhost.key.' >&2
    exit 1
fi
if ! openssl x509 -in localhost.crt -noout -checkend 0; then
    echo 'Renew the local certificate in nginx/certs (README section 13).' >&2
fi
