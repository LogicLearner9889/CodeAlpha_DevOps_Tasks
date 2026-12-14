#!/usr/bin/env bash
# Continuously report container health. Exit code 1 if any container is unhealthy.
# Usage: scripts/monitor.sh [interval_seconds] [--once]
set -uo pipefail

INTERVAL="${1:-10}"
ONCE="${2:-}"
CONTAINERS=(webserver-app webserver-proxy)

[[ "$INTERVAL" =~ ^[0-9]+$ ]] || { echo "Interval must be an integer" >&2; exit 2; }
command -v docker >/dev/null 2>&1 || { echo "Docker is not installed" >&2; exit 2; }

check_once() {
  local rc=0
  printf '\n%s\n' "=== $(date '+%Y-%m-%d %H:%M:%S') ==="
  printf '%-18s %-10s %-10s %-9s %s\n' CONTAINER STATE HEALTH RESTARTS CPU/MEM
  for c in "${CONTAINERS[@]}"; do
    if ! docker inspect "$c" >/dev/null 2>&1; then
      printf '%-18s %s\n' "$c" "NOT FOUND"; rc=1; continue
    fi
    state="$(docker inspect -f '{{.State.Status}}' "$c")"
    health="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$c")"
    restarts="$(docker inspect -f '{{.RestartCount}}' "$c")"
    usage="$(docker stats --no-stream --format '{{.CPUPerc}} / {{.MemUsage}}' "$c" 2>/dev/null || echo n/a)"
    printf '%-18s %-10s %-10s %-9s %s\n' "$c" "$state" "$health" "$restarts" "$usage"
    if [[ "$state" != "running" || "$health" == "unhealthy" ]]; then
      rc=1
      echo "  last health output: $(docker inspect -f '{{if .State.Health}}{{range .State.Health.Log}}{{.Output}}{{end}}{{end}}' "$c" | tail -c 200)"
    fi
  done
  return $rc
}

if [[ "$ONCE" == "--once" ]]; then check_once; exit $?; fi
trap 'echo; echo "Monitoring stopped."; exit 0' INT TERM
while true; do check_once || echo "WARNING: one or more containers need attention."; sleep "$INTERVAL"; done
