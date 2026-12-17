#!/bin/sh
set -eu
export DEBIAN_FRONTEND=noninteractive
resources="${1:?offline resource directory required}"
php /usr/local/bin/project-verify-resources "$resources" /usr/local/share/php-resources.lock.json
set -- "$resources"/debs/*.deb
if [ ! -f "$1" ]; then
    echo 'No local Debian dependency packages; run scripts/offline.py prepare first.' >&2
    exit 1
fi
# Resolve exclusively against local archives. Never contact a package server.
mkdir -p /tmp/offline-apt
: > /tmp/offline-apt/sources.list
apt-get -o Dir::Etc::sourcelist=/tmp/offline-apt/sources.list \
    -o Dir::Etc::sourceparts=/tmp/offline-apt --no-install-recommends -y install "$@"
rm -rf /tmp/offline-apt
rm -rf /var/lib/apt/lists/*
