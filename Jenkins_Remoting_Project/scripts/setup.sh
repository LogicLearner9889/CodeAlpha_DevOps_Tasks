#!/usr/bin/env bash
# One-command setup: build controller, start it, fetch agent secrets, start agents.
set -Eeuo pipefail
source "$(dirname "$0")/lib.sh"
trap 'fail "Setup failed at line $LINENO. Run: docker compose logs jenkins"' ERR

require_cmd docker "install Docker: https://docs.docker.com/get-docker/"
require_cmd curl "needed for health checks"
docker info >/dev/null 2>&1 || die "Docker daemon is not running or you lack permission to use it."
detect_compose

if [[ ! -f "$ENV_FILE" ]]; then
  cp "$ROOT_DIR/.env.example" "$ENV_FILE"; chmod 600 "$ENV_FILE"
  if command -v openssl >/dev/null 2>&1; then pw="$(openssl rand -hex 16)"
  elif command -v python3 >/dev/null 2>&1; then pw="$(python3 -c 'import secrets;print(secrets.token_hex(16))')"
  else die "Need openssl or python3 to generate a password."; fi
  set_env JENKINS_ADMIN_PASSWORD "$pw"
  ok "Created .env with a generated admin password"
fi
chmod 600 "$ENV_FILE"
load_env

log "Building controller image (installs plugins, first build takes a few minutes)"
compose build jenkins
log "Starting controller"
compose up -d jenkins
log "Waiting for Jenkins to become ready"
wait_for_http "$JENKINS_LOCAL_URL/login" 300 || die "Jenkins did not become ready in time."
ok "Controller is up"

"$ROOT_DIR/scripts/get-agent-secrets.sh"

log "Starting agents"
compose up -d
ok "Setup complete"
printf '\nOpen   : %s\nLogin  : %s / (see JENKINS_ADMIN_PASSWORD in .env)\nVerify : ./scripts/verify.sh\n' \
  "$JENKINS_LOCAL_URL" "$JENKINS_ADMIN_USER"
