#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cd app/gogs
docker compose up -d --pull missing
curl -fsSL --retry 5 --retry-all-errors http://127.0.0.1:3000/ -o /dev/null
echo 'Gogs: http://127.0.0.1:3000/'
