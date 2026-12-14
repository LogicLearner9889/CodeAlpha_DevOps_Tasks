<p align="center">
  <img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=24&pause=1000&color=3FB950&center=true&vCenter=true&width=760&lines=Jenkins+Remoting+Project;Secure+Remote+Agents+over+WebSocket;Multi-Architecture+Builds+%7C+Node+Isolation" alt="Typing animation" />
</p>

<p align="center"><img src="docs/architecture.svg" alt="Animated architecture diagram" width="100%"/></p>

<p align="center">
  <img src="https://img.shields.io/badge/Jenkins-LTS-D24939?logo=jenkins&logoColor=white"/>
  <img src="https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white"/>
  <img src="https://img.shields.io/badge/Architectures-amd64%20%7C%20arm64-3FB950"/>
  <img src="https://img.shields.io/badge/Config-as%20Code-blue"/>
</p>

# Task 2 - Jenkins Remoting

A complete, reproducible lab that uses **Jenkins Remoting** to connect remote nodes to a controller, spread build load across machines, run jobs on different CPU architectures, and isolate sensitive builds on a locked-down node. Everything is defined as code and starts with one command.

## Requirements covered

| Requirement | Implementation |
|---|---|
| Connect remote nodes with Jenkins Remoting | Three inbound agents connect to the controller over WebSocket (`agent-amd64`, `agent-arm64`, `agent-isolated`); a script also installs a real remote Linux machine as a node |
| Distribute build loads securely | Controller has 0 executors; the `load-distribution-demo` job fans six tasks out across all nodes labelled `build`; agents dial out, secrets are per-node |
| Run jobs on various architectures | `agent-amd64` (x86_64) and `agent-arm64` (aarch64, QEMU-emulated on x86 hosts); label-based routing |
| Improve security with node isolation | `agent-isolated` sits on an internal Docker network with no internet, uses exclusive mode, has tight CPU/memory/PID limits, dropped capabilities, and `no-new-privileges` |
| Hands-on remote execution | `scripts/verify.sh` runs all jobs end to end and prints which node and architecture executed each task |

## Project structure

```
.
|-- docker-compose.yml              # controller + 3 agents + 2 networks
|-- .env.example                    # settings template (real .env is generated, git-ignored)
|-- controller/
|   |-- Dockerfile                  # Jenkins LTS + plugins + config baked in
|   |-- plugins.txt
|   `-- casc/jenkins.yaml           # Configuration as Code: security, nodes, demo jobs
|-- scripts/
|   |-- setup.sh                    # one-command bootstrap
|   |-- get-agent-secrets.sh        # reads node secrets from the controller into .env
|   |-- verify.sh                   # end-to-end test
|   |-- setup-qemu.sh               # enables cross-architecture emulation
|   |-- install-agent-linux.sh      # joins a real remote machine as a node (systemd)
|   |-- teardown.sh
|   `-- lib.sh                      # shared helpers and error handling
`-- docs/architecture.svg           # animated diagram
```

## How Jenkins Remoting works here

```mermaid
flowchart LR
  subgraph build_net
    A[agent-amd64]
    B[agent-arm64]
  end
  subgraph isolated_net [isolated_net - no internet]
    C[agent-isolated]
  end
  A -- WebSocket, outbound --> J
  B -- WebSocket, outbound --> J
  C -- WebSocket, outbound --> J
  J[Jenkins Controller<br/>0 executors] --> Q[Build queue + labels]
```

- Remoting is the library that carries commands, class loading, and build output between the controller and an agent process (`agent.jar`).
- Each agent **initiates** the connection (inbound agent) using a node-specific secret. The controller never connects into the agent, so agents can sit behind NAT or firewalls.
- WebSocket mode runs over the normal HTTP(S) port. The separate TCP agent port is **disabled** (`slaveAgentPort: -1`), which shrinks the attack surface.
- Jobs pick machines with **labels** (`amd64`, `arm64`, `build`, `isolated`).

## Quick start

**Prerequisites:** Docker with Compose v2, `curl`, `python3` (for the verify script), and `openssl` or `python3` for password generation. Linux, macOS, or Windows via WSL2.

```bash
git clone <your-repo-url> jenkins-remoting && cd jenkins-remoting

# Only needed on an x86 machine, to run the arm64 agent through emulation
./scripts/setup-qemu.sh

# Build, start the controller, fetch agent secrets, start agents
./scripts/setup.sh

# Prove it works end to end
./scripts/verify.sh
```

Open http://localhost:8080 and log in as `admin` with the password stored in `.env` (`JENKINS_ADMIN_PASSWORD`). The first build downloads plugins and takes a few minutes.

Expected `verify.sh` output (abridged):

```
[ OK ] agent-amd64, agent-arm64, agent-isolated are online
[ OK ] remoting-matrix-demo #1 succeeded
        REMOTE-EXEC node=agent-amd64 arch=x86_64
        REMOTE-EXEC node=agent-arm64 arch=aarch64
[ OK ] load-distribution-demo #1 succeeded
[ OK ] isolated-build #1 succeeded
        EGRESS=BLOCKED (expected)
[ OK ] All checks passed
```

## Demo jobs

| Job | What it demonstrates |
|---|---|
| `remoting-matrix-demo` | Same stage runs in parallel on amd64 and arm64; prints the real CPU architecture; uses `retry` and `timeout` |
| `load-distribution-demo` | Six parallel tasks are scheduled across all `build` nodes; watch the executor panel fill up |
| `isolated-build` | Runs only on `agent-isolated`; proves outbound network access is blocked |

## Adding a real remote machine

1. In Jenkins: **Manage Jenkins > Nodes > New Node**, choose a name (for example `build-server-1`), type **Permanent Agent**, set the remote root directory, add labels, and under Launch method choose **Launch agent by connecting it to the controller** with **Use WebSocket** enabled.
2. Open the node page and copy the secret.
3. On the remote Linux machine (Java 17+ and systemd required):

```bash
sudo ./scripts/install-agent-linux.sh --url https://jenkins.example.com --name build-server-1 --secret <64-hex-secret>
```

The script validates every input, downloads `agent.jar` from your controller, stores the secret in a root-owned file with restrictive permissions, and installs a hardened systemd service that restarts automatically. For production, serve Jenkins behind HTTPS and set the Jenkins URL under **Manage Jenkins > System**.

## Security model

| Control | Where | Effect |
|---|---|---|
| Controller runs no builds | `numExecutors: 0`, `mode: EXCLUSIVE` | Untrusted build code never executes next to credentials and job config |
| Agent-to-controller access control | `remotingSecurity.enabled: true` | A compromised agent cannot read or write controller files |
| No inbound TCP port | `slaveAgentPort: -1` | Only the web port is exposed; agents use WebSocket |
| Network segmentation | `build_net` vs `isolated_net` (internal) | Isolated node cannot reach the internet or the other agents |
| Exclusive node | `mode: EXCLUSIVE` on `agent-isolated` | Only jobs that request the `isolated` label can run there |
| Least privilege containers | `cap_drop: ALL`, `no-new-privileges`, CPU/RAM/PID limits | Limits damage from a malicious build |
| Authentication | Local user, anonymous read disabled, no signup, CSRF crumbs on | No unauthenticated access |
| Secrets handling | Per-node secrets in git-ignored `.env` (mode 600) | Nothing sensitive is committed |
| Localhost binding | `127.0.0.1:8080` | Not exposed to the network until you add TLS in front |
| Sandboxed pipelines | `sandbox(true)` | Pipeline scripts run under Script Security |

## Error handling built in

- All scripts use `set -Eeuo pipefail` with an `ERR` trap that reports the failing line.
- Pre-flight checks for Docker, Compose, daemon access, `curl`, and required variables, each with an actionable message.
- Readiness waits with timeouts, and retries when reading node secrets.
- Secret format validation (64 hex characters) before saving or installing.
- Services use health checks, `depends_on: service_healthy`, and `restart: unless-stopped`.
- Pipelines use `timeout`, `retry`, and `post` handlers so stuck or flaky stages fail cleanly.
- `verify.sh` prints the build log tail when a job fails.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Node shows offline | `docker compose logs agent-amd64`; confirm the secret in `.env`, then `./scripts/get-agent-secrets.sh && docker compose up -d` |
| arm64 agent exits with `exec format error` | Run `./scripts/setup-qemu.sh` |
| `Could not read the secret` | The node must exist in Jenkins; check `docker compose logs jenkins` for Configuration as Code errors |
| Jenkins not ready after 5 minutes | First start downloads plugins; check `docker compose logs -f jenkins` |
| Port 8080 already in use | Change the host port in `docker-compose.yml` and `JENKINS_LOCAL_URL` in `scripts/lib.sh` |
| Isolated job stays queued | Confirm `agent-isolated` is online and the job uses `label 'isolated'` |

## Concepts you practice

Jenkins Remoting and agent protocols, inbound vs outbound agents, controller/agent separation, labels and executors, parallel pipelines, Configuration as Code, network segmentation, least privilege, multi-architecture builds, and automated verification.

## Cleanup

```bash
./scripts/teardown.sh            # stop, keep data
./scripts/teardown.sh --purge    # stop and delete all data and .env
```
