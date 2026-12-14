#!/usr/bin/env bash
# Collect diagnostic information into a timestamped report file.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

OUT="diagnostics-$(date +%Y%m%d-%H%M%S).txt"
section() { printf '\n==== %s ====\n' "$*" >> "$OUT"; }
run()     { section "$*"; ( eval "$*" ) >> "$OUT" 2>&1 || echo "(command exited non-zero)" >> "$OUT"; }

: > "$OUT"
run "docker version --format 'client={{.Client.Version}} server={{.Server.Version}}'"
run "docker compose version"
run "docker compose ps -a"
run "docker compose config -q && echo 'compose file valid'"
for c in webserver-app webserver-proxy; do
  run "docker inspect -f 'name={{.Name}} status={{.State.Status}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}} restarts={{.RestartCount}} error={{.State.Error}}' $c"
  run "docker inspect -f '{{json .State.Health}}' $c"
  run "docker logs --tail 50 $c"
done
run "docker stats --no-stream"
run "docker network inspect docker-webserver_backend -f '{{range .Containers}}{{.Name}} {{.IPv4Address}}{{println}}{{end}}'"
run "curl -s -i --max-time 5 http://localhost:\${HOST_PORT:-8080}/health"
run "df -h /var/lib/docker"

echo "Diagnostics written to $OUT"
echo "Quick findings:"
for c in webserver-app webserver-proxy; do
  if ! docker inspect "$c" >/dev/null 2>&1; then echo "  - $c does not exist. Run: make up"; continue; fi
  [[ "$(docker inspect -f '{{.State.OOMKilled}}' "$c")" == "true" ]] && echo "  - $c was OOM killed. Increase the memory limit."
  [[ "$(docker inspect -f '{{.State.Status}}' "$c")" != "running" ]] && echo "  - $c is not running. Check: docker logs $c"
  [[ "$(docker inspect -f '{{.RestartCount}}' "$c")" -gt 3 ]] && echo "  - $c restarted several times. Likely crash loop."
done
exit 0
