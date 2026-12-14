#!/usr/bin/env bash
# Reads each agent's connection secret from the running controller and stores it in .env
set -Eeuo pipefail
source "$(dirname "$0")/lib.sh"
trap 'fail "get-agent-secrets failed at line $LINENO"' ERR

require_cmd curl "needed to query Jenkins"
load_env
wait_for_http "$JENKINS_LOCAL_URL/login" 240 || die "Jenkins is not reachable at $JENKINS_LOCAL_URL"

for pair in "${AGENTS[@]}"; do
  name="${pair%%:*}"; key="${pair##*:}"; secret=""
  for endpoint in jenkins-agent.jnlp slave-agent.jnlp; do
    for attempt in 1 2 3 4 5; do
      xml="$(curl -fsS --max-time 15 -u "$JENKINS_ADMIN_USER:$JENKINS_ADMIN_PASSWORD" \
            "$JENKINS_LOCAL_URL/computer/$name/$endpoint" 2>/dev/null || true)"
      secret="$(printf '%s' "$xml" | grep -o '<argument>[^<]*</argument>' | sed -n '1{s/<[^>]*>//g;p}')"
      [[ "$secret" =~ ^[0-9a-f]{64}$ ]] && break 2
      secret=""; sleep 3
    done
  done
  [[ -n "$secret" ]] || die "Could not read the secret for $name. Check that the node exists: $JENKINS_LOCAL_URL/computer/"
  set_env "$key" "$secret"
  ok "Stored secret for $name"
done
