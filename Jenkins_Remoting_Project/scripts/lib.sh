#!/usr/bin/env bash
# Shared helpers for all scripts. Source this file; do not execute it.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env"
JENKINS_LOCAL_URL="${JENKINS_LOCAL_URL:-http://localhost:8080}"
# name:ENV_KEY pairs
AGENTS=("agent-amd64:SECRET_AMD64" "agent-arm64:SECRET_ARM64" "agent-isolated:SECRET_ISOLATED")

log()  { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[ OK ] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
fail() { printf '[FAIL] %s\n' "$*" >&2; }
die()  { fail "$*"; exit 1; }

require_cmd() { command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1 ($2)"; }

detect_compose() {
  if docker compose version >/dev/null 2>&1; then COMPOSE=(docker compose)
  elif command -v docker-compose >/dev/null 2>&1; then COMPOSE=(docker-compose)
  else die "Docker Compose not found. Install Docker Compose v2: https://docs.docker.com/compose/install/"; fi
}
compose() { (cd "$ROOT_DIR" && "${COMPOSE[@]}" "$@"); }

load_env() {
  [[ -f "$ENV_FILE" ]] || die ".env not found. Run scripts/setup.sh first."
  set -a; # shellcheck disable=SC1090
  source "$ENV_FILE"; set +a
  [[ -n "${JENKINS_ADMIN_PASSWORD:-}" ]] || die "JENKINS_ADMIN_PASSWORD is empty in .env"
  JENKINS_ADMIN_USER="${JENKINS_ADMIN_USER:-admin}"
}

set_env() {  # set_env KEY VALUE
  local key="$1" val="$2"
  if grep -q "^${key}=" "$ENV_FILE"; then
    sed -i.bak "s|^${key}=.*|${key}=${val}|" "$ENV_FILE" && rm -f "$ENV_FILE.bak"
  else
    printf '%s=%s\n' "$key" "$val" >>"$ENV_FILE"
  fi
}

wait_for_http() {  # wait_for_http URL [TIMEOUT_SECONDS]
  local url="$1" timeout="${2:-240}" waited=0
  until curl -fsS -o /dev/null --max-time 5 "$url" 2>/dev/null; do
    (( waited >= timeout )) && return 1
    sleep 3; waited=$((waited + 3))
  done
}
