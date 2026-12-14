#!/usr/bin/env bash
# End-to-end test: all nodes online, then run each demo job and check where it executed.
set -Eeuo pipefail
source "$(dirname "$0")/lib.sh"
trap 'fail "verify failed at line $LINENO"' ERR
require_cmd curl "needed to call the Jenkins API"; require_cmd python3 "needed to parse JSON"
load_env
AUTH=(-u "$JENKINS_ADMIN_USER:$JENKINS_ADMIN_PASSWORD")
JAR="$(mktemp)"; trap 'rm -f "$JAR"' EXIT
api() { curl -fsS --max-time 20 "${AUTH[@]}" -b "$JAR" -c "$JAR" "$@"; }

crumb_header() {
  api "$JENKINS_LOCAL_URL/crumbIssuer/api/json" | python3 -c \
    'import sys,json;d=json.load(sys.stdin);print(d["crumbRequestField"]+": "+d["crumb"])'
}

log "Checking that all nodes are online"
for _ in $(seq 1 30); do
  offline="$(api "$JENKINS_LOCAL_URL/computer/api/json?tree=computer[displayName,offline]" | python3 -c '
import sys,json
d=json.load(sys.stdin)
print(",".join(c["displayName"] for c in d["computer"] if c["displayName"]!="Built-In Node" and c["offline"]))')"
  [[ -z "$offline" ]] && break
  sleep 5
done
[[ -z "$offline" ]] || die "Nodes still offline: $offline (see: docker compose logs)"
ok "agent-amd64, agent-arm64, agent-isolated are online"

run_job() {  # run_job NAME
  local job="$1" before after res
  before="$(api "$JENKINS_LOCAL_URL/job/$job/api/json?tree=lastBuild[number]" | python3 -c \
    'import sys,json;b=json.load(sys.stdin)["lastBuild"];print(b["number"] if b else 0)')"
  api -X POST -H "$(crumb_header)" "$JENKINS_LOCAL_URL/job/$job/build" >/dev/null
  log "Triggered $job (previous build #$before)"
  for _ in $(seq 1 90); do
    sleep 4
    read -r after building res < <(api "$JENKINS_LOCAL_URL/job/$job/lastBuild/api/json?tree=number,building,result" 2>/dev/null | python3 -c \
      'import sys,json;d=json.load(sys.stdin);print(d["number"],d["building"],d["result"])' 2>/dev/null || echo "0 True None")
    if (( after > before )) && [[ "$building" == "False" ]]; then
      [[ "$res" == "SUCCESS" ]] || { api "$JENKINS_LOCAL_URL/job/$job/$after/consoleText" | tail -30; die "$job finished with $res"; }
      ok "$job #$after succeeded"
      api "$JENKINS_LOCAL_URL/job/$job/$after/consoleText" | grep -E 'REMOTE-EXEC|EGRESS' | sed 's/^/        /' | sort -u
      return 0
    fi
  done
  die "$job timed out"
}

run_job remoting-matrix-demo
run_job load-distribution-demo
run_job isolated-build
ok "All checks passed"
