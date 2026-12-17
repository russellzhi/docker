#!/bin/sh
set -eu
resources="${1:?offline resource directory required}"
for extension in redis apcu imagick; do
    mkdir -p /tmp/extension-build
    tar -xzf "$resources/extensions/$extension.tgz" -C /tmp/extension-build --strip-components=1
    (cd /tmp/extension-build && phpize && ./configure && make -j2 && make install)
    docker-php-ext-enable "$extension"
    rm -rf /tmp/extension-build
done
