#!/usr/bin/env bash
# Deploys an image with automatic rollback if the new version never becomes healthy.
# Usage: ./scripts/deploy.sh ghcr.io/<owner>/<repo>:<tag>
set -Eeuo pipefail
trap 'echo "[FAIL] deploy.sh failed at line $LINENO" >&2' ERR

IMAGE="${1:-}"
[[ -n "$IMAGE" ]] || { echo "Usage: $0 <image:tag>" >&2; exit 1; }
command -v docker >/dev/null || { echo "[FAIL] docker is required" >&2; exit 1; }
docker compose version >/dev/null 2>&1 || { echo "[FAIL] Docker Compose v2 is required" >&2; exit 1; }
cd "$(dirname "$0")/../deploy"

PREVIOUS="$(docker inspect --format '{{.Config.Image}}' task-api 2>/dev/null || true)"
echo "[INFO] Previous image: ${PREVIOUS:-none}"

echo "[INFO] Pulling $IMAGE"
docker pull "$IMAGE"

echo "[INFO] Starting new version"
IMAGE="$IMAGE" docker compose up -d --remove-orphans

for attempt in $(seq 1 30); do
  status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' task-api 2>/dev/null || echo missing)"
  echo "[INFO] Health check $attempt/30: $status"
  if [[ "$status" == "healthy" ]]; then echo "[ OK ] Deployed $IMAGE"; exit 0; fi
  [[ "$status" == "unhealthy" ]] && break
  sleep 4
done

echo "[FAIL] New version did not become healthy" >&2
docker logs --tail 40 task-api >&2 || true
if [[ -n "$PREVIOUS" ]]; then
  echo "[INFO] Rolling back to $PREVIOUS" >&2
  IMAGE="$PREVIOUS" docker compose up -d --remove-orphans
  echo "[WARN] Rolled back to $PREVIOUS" >&2
else
  echo "[WARN] No previous version to roll back to" >&2
fi
exit 1
