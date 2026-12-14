#!/usr/bin/env bash
# Stops everything. Pass --purge to also delete Jenkins data and the generated .env.
set -Eeuo pipefail
source "$(dirname "$0")/lib.sh"
require_cmd docker "install Docker first"; detect_compose
if [[ "${1:-}" == "--purge" ]]; then compose down -v --remove-orphans; rm -f "$ENV_FILE"; ok "Removed containers, volumes and .env"
else compose down --remove-orphans; ok "Stopped (data kept). Use --purge to delete data."; fi
