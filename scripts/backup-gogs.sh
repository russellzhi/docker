#!/usr/bin/env bash
set -euo pipefail
umask 077
export LC_ALL=C
unset MYSQL_ROOT_PASSWORD
dest=/gogs-backups
conf=/data/gogs/conf/app.ini
if [[ ! -e $conf ]]; then
    if [[ ${1:-} == scheduled && ! -e /data/gogs/gogs.db && ! -e /data/gogs/data/gogs.db ]]; then
        # A fresh checkout starts the installer before a database exists.
        if ! compgen -G "$dest/gogs-*.tar.gz" >/dev/null; then exit 0; fi
    fi
    echo 'Gogs app.ini missing. Complete installation or check the data mount.' >&2
    exit 1
fi

# Parse only database settings, without evaluating or printing credentials.
setting() {
    awk -v key="$1" '
        { sub(/^[[:space:]]+/, "") }
        /^[[:space:]]*\[/ { db = (tolower($0) ~ /^[[:space:]]*\[database\]/); next }
        db && toupper($1) ~ key {
            sub(/^[^=]*=[[:space:]]*/, "")
            sub(/[[:space:]]+$/, "")
            gsub(/^["`]|["`]$/, "")
            print; exit
        }' FS='[[:space:]=]+' "$conf"
}
kind=$(setting '^(TYPE|DB_TYPE)$')
path=$(setting '^PATH$')
case "${kind,,}" in
    sqlite3|sqlite) ;;
    *) echo 'Gogs backup requires [database] TYPE = sqlite3.' >&2; exit 1 ;;
esac
case "$path" in
    /data/*) ;;
    /app/gogs/data/*) path=/data/gogs/data/${path#/app/gogs/data/} ;;
    data/*) path=/data/gogs/$path ;;
    *) echo 'Expected a Gogs SQLite database inside /data.' >&2; exit 1 ;;
esac
if [[ ! -s $path || ! -f $path || $(realpath -e "$path") != "$path" || ! $path =~ ^/data/[a-zA-Z0-9_./-]+$ ]]; then
    echo 'Missing or unsupported Gogs SQLite path.' >&2
    exit 1
fi
relative=${path#/data/}
work=$(mktemp -d "$dest/.snapshot.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/tree/$(dirname "$relative")"
snapshot="$work/tree/$relative"
timeout 300 sqlite3 -batch -bail -readonly "$path" ".timeout 10000" ".backup '$snapshot'"
[[ $(sqlite3 -batch -bail -readonly "$snapshot" 'PRAGMA integrity_check;') == ok ]] ||
    { echo 'SQLite integrity check failed.' >&2; exit 1; }
chown --reference="$path" "$snapshot"
chmod --reference="$path" "$snapshot"

# Leading ./ distinguishes the live tree from the snapshot added last.
archive="$work/backup.tar.gz"
tar -czf "$archive" --anchored --no-wildcards \
    --exclude=./gogs/log --exclude="./$relative" --exclude="./$relative-wal" \
    --exclude="./$relative-shm" --exclude="./$relative-journal" \
    -C /data . -C "$work/tree" "$relative"
gzip -t "$archive"
tar -tzf "$archive" "$relative" ./gogs/conf/app.ini >/dev/null
chown --reference="$dest" "$archive"
out="$dest/gogs-$(date -u +%Y%m%dT%H%M%S%NZ).tar.gz"
mv -- "$archive" "$out"
echo "Gogs backup completed: $out"
