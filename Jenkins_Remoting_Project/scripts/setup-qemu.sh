#!/usr/bin/env bash
# Registers QEMU emulators so an x86 host can run the linux/arm64 agent (and vice versa).
set -Eeuo pipefail
source "$(dirname "$0")/lib.sh"
trap 'fail "QEMU setup failed at line $LINENO"' ERR
require_cmd docker "install Docker first"
log "Installing QEMU binfmt handlers (requires a privileged container)"
docker run --privileged --rm tonistiigi/binfmt --install all >/dev/null
ok "QEMU registered. Test: docker run --rm --platform linux/arm64 alpine uname -m"
