#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
if [[ ! -e .env ]]; then
    cp .env.example .env
fi
mkdir -p backups/mysql backups/gogs
docker compose config --quiet
python3 scripts/offline.py prepare
docker compose pull --policy missing nginx mysql redis gogs
docker compose build php74 php86 maintenance
docker compose up -d --no-build --pull never --wait
docker compose ps
