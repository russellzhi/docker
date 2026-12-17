#!/bin/sh
set -eu
# Reuse the demo locations and FastCGI settings without changing HTTP sites.
for i in 1 2; do
    {
        echo "server {"
        echo "    listen 1800$i ssl;"
        echo "    ssl_certificate /certs/localhost.crt;"
        echo "    ssl_certificate_key /certs/localhost.key;"
        sed '1d; /^[[:space:]]*listen /d' "/sites/demo$i.conf"
    } > "/etc/nginx/conf.d/demo$i.conf"
done
nginx -t
exec nginx -g 'daemon off;'
