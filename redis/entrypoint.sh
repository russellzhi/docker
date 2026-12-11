#!/bin/sh
set -eu
: "${REDIS_PASSWORD:?REDIS_PASSWORD must not be empty}"
# Hex-encode the password so quotes, spaces and newlines cannot alter the config.
password_hex="$(printf '%s' "$REDIS_PASSWORD" | od -An -v -tx1 | tr -d ' \n' | sed 's/../\\x&/g')"
umask 077
# A previous run left this file owned by redis; recreate it before writing as root.
rm -f /tmp/project-redis-auth.conf
printf 'requirepass "%s"\n' "$password_hex" > /tmp/project-redis-auth.conf
# The official entrypoint drops privileges before starting Redis.
chown redis:redis /tmp/project-redis-auth.conf
exec /usr/local/bin/docker-entrypoint.sh redis-server /usr/local/etc/redis/redis.conf --include /tmp/project-redis-auth.conf
