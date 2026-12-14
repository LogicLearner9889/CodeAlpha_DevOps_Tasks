#!/usr/bin/env bash
# Build and deploy the stack with pre-flight checks and post-deploy verification.
set -Eeuo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

log()  { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
fail() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }
trap 'fail "Deployment failed at line $LINENO. Run scripts/troubleshoot.sh for diagnostics."' ERR

command -v docker >/dev/null 2>&1 || fail "Docker is not installed or not in PATH."
docker info >/dev/null 2>&1       || fail "Docker daemon is not running or you lack permission."
docker compose version >/dev/null 2>&1 || fail "Docker Compose v2 plugin is required."

if [[ ! -f .env ]]; then
  log ".env not found, creating it from .env.example"
  cp .env.example .env
fi
set -a; source .env; set +a
PORT="${HOST_PORT:-8080}"

if (command -v ss >/dev/null 2>&1) && ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${PORT}$"; then
  if ! docker compose ps --status running 2>/dev/null | grep -q webserver-proxy; then
    fail "Host port ${PORT} is already in use. Set HOST_PORT in .env to another value."
  fi
fi

log "Validating compose file"
docker compose config -q

log "Building images and starting containers"
docker compose up -d --build --wait --wait-timeout 90

log "Verifying endpoints"
for path in /healthz /health /ready; do
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://localhost:${PORT}${path}" || true)"
  [[ "$code" == "200" ]] || fail "Endpoint ${path} returned HTTP ${code:-none}"
  log "  ${path} -> ${code}"
done

log "Deployment successful: http://localhost:${PORT}"
docker compose ps
