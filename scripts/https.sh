#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p nginx/certs
cert=nginx/certs/localhost.crt
key=nginx/certs/localhost.key
if [[ ! -e $cert && ! -e $key ]]; then
    openssl req -x509 -newkey rsa:2048 -nodes -days 365 -sha256 \
        -subj '/CN=localhost' -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
        -addext 'basicConstraints=critical,CA:FALSE' -addext 'extendedKeyUsage=serverAuth' \
        -keyout "$key" -out "$cert"
fi
openssl x509 -in "$cert" -noout -checkend 0
test -s "$key"
docker compose up -d --no-build --pull never --wait https
for port in 18001 18002; do
    curl -fsS --retry 5 --retry-all-errors --cacert "$cert" "https://127.0.0.1:$port/" -o /dev/null
done
