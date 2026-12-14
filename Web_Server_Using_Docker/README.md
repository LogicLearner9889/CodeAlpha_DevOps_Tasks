# Docker Web Server

A production-style web server deployment using Docker and Docker Compose. The stack consists of a Flask application served by Gunicorn, placed behind an Nginx reverse proxy. The project demonstrates container lifecycle management, health monitoring, error handling, troubleshooting, and deployment best practices.

## Learning Objectives

| Objective | Where it is covered |
|-----------|---------------------|
| Docker containerization basics | `app/Dockerfile`, `nginx/Dockerfile` |
| Deploy and manage a web server in containers | `docker-compose.yml`, `scripts/deploy.sh` |
| Container lifecycle and commands | Section "Container Lifecycle Commands" |
| Monitor container health and troubleshoot | `scripts/monitor.sh`, `scripts/troubleshoot.sh`, Section "Troubleshooting" |
| Deployment best practices | Section "Best Practices Implemented" |

## Architecture

```
                 Host port 8080
                       |
              +--------v---------+
              |  proxy (Nginx)   |   rate limiting, error pages,
              |  unprivileged    |   security headers
              +--------+---------+
                       |  Docker bridge network "backend"
              +--------v---------+
              |  app (Gunicorn   |   JSON logs, health probes,
              |  + Flask)        |   centralised error handling
              +------------------+
```

Only the proxy publishes a port. The application container is reachable solely through the internal network.

## Project Structure

```
docker-webserver/
|-- app/
|   |-- app.py                 Flask application
|   |-- requirements.txt       Pinned dependencies
|   |-- Dockerfile             Multi-stage, non-root image
|   |-- templates/             index.html, error.html
|   `-- static/style.css
|-- nginx/
|   |-- Dockerfile             Unprivileged Nginx image
|   |-- default.conf           Reverse proxy configuration
|   `-- errors/                Custom 429 and 50x pages
|-- scripts/
|   |-- deploy.sh              Pre-flight checks, deploy, verification
|   |-- monitor.sh             Health and resource monitor
|   `-- troubleshoot.sh        Diagnostic report generator
|-- tests/test_app.py          Unit tests (pytest)
|-- docker-compose.yml
|-- .env.example
|-- .dockerignore
|-- Makefile
`-- README.md
```

## Prerequisites

* Docker Engine 24 or later
* Docker Compose v2 plugin (`docker compose version`)
* `curl` (used by the deployment script)
* Python 3.10 or later (only for running unit tests locally)

## Quick Start

```bash
cd docker-webserver
cp .env.example .env          # optional, deploy.sh creates it if missing
./scripts/deploy.sh           # or: make up
```

Open `http://localhost:8080`. The script validates the environment, builds the images, waits until both containers report healthy, and verifies the endpoints.

Stop the stack with `make down`.

## Configuration

All settings are supplied through environment variables (file `.env`).

| Variable | Default | Description |
|----------|---------|-------------|
| `APP_NAME` | Docker Web Server | Display name |
| `APP_VERSION` | 1.0.0 | Image tag and version shown in the UI |
| `APP_ENV` | production | Environment label |
| `LOG_LEVEL` | INFO | DEBUG, INFO, WARNING, ERROR |
| `WEB_CONCURRENCY` | 2 | Gunicorn worker count |
| `HOST_PORT` | 8080 | Host port published by Nginx |
| `ENABLE_DEBUG_ENDPOINTS` | false | Enables `/api/debug/*` for exercises only |

## Endpoints

| Path | Method | Description |
|------|--------|-------------|
| `/` | GET | Landing page |
| `/health` | GET | Liveness probe (process responds) |
| `/ready` | GET | Readiness probe (returns 503 when a check fails) |
| `/healthz` | GET | Nginx own health endpoint |
| `/api/info` | GET | Hostname, version, uptime, counters |
| `/api/echo` | POST | JSON validation example |

Example:

```bash
curl http://localhost:8080/api/info
curl -X POST http://localhost:8080/api/echo \
     -H "Content-Type: application/json" -d '{"message":"hello"}'
```

## Container Lifecycle Commands

| Stage | Command |
|-------|---------|
| Build images | `docker compose build` |
| Create and start (detached) | `docker compose up -d` |
| List containers | `docker compose ps` |
| Stop (SIGTERM, graceful) | `docker compose stop` |
| Start stopped containers | `docker compose start` |
| Restart | `docker compose restart app` |
| Pause / unpause | `docker pause webserver-app` / `docker unpause webserver-app` |
| Follow logs | `docker compose logs -f --tail=100` |
| Execute a command inside | `docker exec -it webserver-app sh` |
| Inspect configuration | `docker inspect webserver-app` |
| Resource usage | `docker stats --no-stream` |
| Remove containers and network | `docker compose down` |
| Remove images as well | `docker compose down --rmi local` |

Container states: `created` -> `running` -> `paused` / `exited` -> removed. The `restart: unless-stopped` policy brings a container back after a crash or daemon restart, unless it was stopped manually.

## Health Monitoring

Each container has a Docker `HEALTHCHECK`. Docker reports `starting`, `healthy`, or `unhealthy`.

```bash
make health           # single report, exit code 1 if unhealthy
make monitor          # continuous report every 10 seconds
docker inspect --format '{{json .State.Health}}' webserver-app
```

The monitor script reports state, health, restart count, and CPU and memory usage. It exits with a non-zero code when any container is stopped or unhealthy, so it can be used by cron or external alerting.

Logs are written to stdout as one JSON object per line:

```json
{"time":"2026-12-14T10:15:02+00:00","level":"INFO","logger":"webserver","message":"request completed","request_id":"9f1c...","method":"GET","path":"/api/info","status":200,"duration_ms":1.8}
```

Each response carries an `X-Request-ID` header. Supply your own header to trace a request across the proxy and application logs.

## Error Handling

| Layer | Behavior |
|-------|----------|
| Deployment script | Strict mode (`set -Eeuo pipefail`), checks for Docker, daemon, Compose, port conflicts, and endpoint health; reports the failing line |
| Application | Central handlers for HTTP errors and unexpected exceptions; JSON for API paths, HTML for browsers; stack traces are logged, never returned to the client |
| API validation | 400 invalid JSON, 415 wrong content type, 422 failed validation, 405 wrong method |
| Readiness | `/ready` returns 503 if a dependency check fails |
| Nginx | Custom pages for 429 (rate limit) and 502/503/504 (backend down), retry to upstream on transient errors |
| Docker | Health checks, restart policy, memory limits, log rotation |

## Troubleshooting

Generate a full diagnostic report:

```bash
make troubleshoot
```

| Symptom | Likely cause | Resolution |
|---------|--------------|------------|
| `port is already allocated` | Host port in use | Change `HOST_PORT` in `.env` |
| Container restarting repeatedly | Application crash | `docker logs webserver-app`; check `RestartCount` and exit code |
| Status `unhealthy` | Probe failing | `docker inspect -f '{{json .State.Health}}' webserver-app` |
| Exit code 137 / `OOMKilled=true` | Memory limit reached | Raise `memory` in `docker-compose.yml` or lower `WEB_CONCURRENCY` |
| 502 Bad Gateway from Nginx | App down or not ready | `docker compose ps`, `docker compose logs app` |
| 429 Too Many Requests | Rate limit (10 req/s per IP) | Reduce request rate or tune `limit_req_zone` |
| Permission denied writing files | Read-only root filesystem | Write only to `/tmp` (tmpfs) or add an explicit volume |
| Build fails on dependencies | Network or version issue | `docker compose build --no-cache`, check `requirements.txt` |

Practice exercise: set `ENABLE_DEBUG_ENDPOINTS=true`, redeploy, call `/api/debug/fail`, and locate the stack trace and request ID in the logs.

```bash
curl -i http://localhost:8080/api/debug/fail
docker compose logs app | grep exception
```

Simulate a crash and observe recovery:

```bash
docker kill webserver-app
docker compose ps             # container restarts automatically
```

## Best Practices Implemented

* Multi-stage build keeps the runtime image small and free of build tooling.
* Containers run as a non-root user; Nginx uses the unprivileged image on port 8080.
* Root filesystem is read-only with a tmpfs for `/tmp`; all Linux capabilities are dropped; `no-new-privileges` is set.
* CPU and memory limits protect the host from runaway containers.
* Pinned dependency and base image versions for reproducible builds.
* Gunicorn runs as PID 1 through `exec`, enabling graceful shutdown on SIGTERM (`stop_grace_period` configured).
* `depends_on` with `service_healthy` guarantees correct start order.
* Configuration through environment variables; secrets are excluded by `.dockerignore` and `.gitignore`.
* Logging to stdout in JSON format with rotation (`max-size`, `max-file`).
* Only the reverse proxy is exposed to the host network.
* Security headers and request rate limiting at the proxy.

## Testing

```bash
pip install flask pytest gunicorn
make test
```

The suite covers pages, probes, request ID propagation, 404/405 handling for JSON and HTML clients, input validation, and unhandled exceptions.

## Cleanup

```bash
make clean      # removes containers, network, local images
```

## Production Notes

* Terminate TLS at Nginx or an external load balancer and add `Strict-Transport-Security`.
* Pull images from a private registry and pin them by digest.
* Scan images regularly (for example `docker scout cves` or Trivy).
* Forward logs to a central system and add metrics collection (Prometheus) for long-term monitoring.

## License

Released for educational use.
