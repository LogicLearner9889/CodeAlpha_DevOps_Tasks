#!/usr/bin/env bash
# Installs a hardened systemd service that connects THIS machine to the controller as a remote node.
# Usage: sudo ./install-agent-linux.sh --url https://jenkins.example.com --name node-1 --secret <secret>
set -Eeuo pipefail
trap 'echo "[FAIL] Install failed at line $LINENO" >&2' ERR
die() { echo "[FAIL] $*" >&2; exit 1; }

URL=""; NAME=""; SECRET=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --url) URL="${2:-}"; shift 2 ;;
    --name) NAME="${2:-}"; shift 2 ;;
    --secret) SECRET="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,3p' "$0"; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
done
[[ $EUID -eq 0 ]] || die "Run as root (sudo)."
[[ "$URL" =~ ^https?://[A-Za-z0-9._:-]+(/.*)?$ ]] || die "--url must look like https://host[:port]"
[[ "$NAME" =~ ^[A-Za-z0-9._-]{1,60}$ ]] || die "--name may contain letters, digits, dot, dash, underscore"
[[ "$SECRET" =~ ^[0-9a-f]{64}$ ]] || die "--secret must be the 64-character hex secret shown on the node page"
[[ "$URL" == https://* ]] || echo "[WARN] Using plain HTTP. Use HTTPS for any machine outside a trusted network."
command -v systemctl >/dev/null || die "systemd is required."
command -v curl >/dev/null || die "curl is required."
command -v java >/dev/null || die "Java 17+ is required (e.g. apt install openjdk-17-jre-headless)."
major="$(java -version 2>&1 | sed -n '1s/.*version "\([0-9]*\).*/\1/p')"
[[ "${major:-0}" -ge 17 ]] || die "Java 17+ required, found: ${major:-unknown}"

URL="${URL%/}"
id -u jenkins-agent >/dev/null 2>&1 || useradd --system --create-home --home-dir /var/lib/jenkins-agent --shell /usr/sbin/nologin jenkins-agent
install -d -o jenkins-agent -g jenkins-agent -m 750 "/var/lib/jenkins-agent/$NAME"
install -d -m 755 /opt/jenkins-agent
install -d -m 750 -o root -g jenkins-agent /etc/jenkins-agent

echo "[INFO] Downloading agent.jar from the controller"
curl -fsSL --retry 3 --max-time 60 -o /opt/jenkins-agent/agent.jar.new "$URL/jnlpJars/agent.jar" \
  || die "Could not download agent.jar from $URL/jnlpJars/agent.jar"
mv /opt/jenkins-agent/agent.jar.new /opt/jenkins-agent/agent.jar

umask 077
printf '%s' "$SECRET" > "/etc/jenkins-agent/$NAME.secret"
chown root:jenkins-agent "/etc/jenkins-agent/$NAME.secret"; chmod 640 "/etc/jenkins-agent/$NAME.secret"

cat > "/etc/systemd/system/jenkins-agent-$NAME.service" <<UNIT
[Unit]
Description=Jenkins remote agent $NAME
After=network-online.target
Wants=network-online.target

[Service]
User=jenkins-agent
ExecStart=$(command -v java) -jar /opt/jenkins-agent/agent.jar -url $URL -webSocket -name $NAME -secret @/etc/jenkins-agent/$NAME.secret -workDir /var/lib/jenkins-agent/$NAME
Restart=always
RestartSec=10
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/jenkins-agent/$NAME

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now "jenkins-agent-$NAME.service"
sleep 3
systemctl is-active --quiet "jenkins-agent-$NAME.service" \
  || die "Service failed. Inspect: journalctl -u jenkins-agent-$NAME -n 50"
echo "[ OK ] Agent '$NAME' is running. Check $URL/computer/$NAME/"
