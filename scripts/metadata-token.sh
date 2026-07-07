#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

MINIVM=${MINIVM:-minivm}
CONTROLLER=${CONTROLLER:-k0s-controller}
CONTROLLER_USER=${CONTROLLER_USER:-alpine}
CONTROLLER_IP_WAIT=${CONTROLLER_IP_WAIT:-60}
DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
METADATA_DIR=${METADATA_DIR:-$DEMO_DIR/metadata}
TOKEN_FILE=${TOKEN_FILE:-$METADATA_DIR/k0s-worker.token}
TOKEN_EXPIRY=${TOKEN_EXPIRY:-168h}
SSH_KEY=${SSH_KEY:-$DEMO_DIR/id_ed25519}
SSH_KNOWN_HOSTS=${SSH_KNOWN_HOSTS:-$DEMO_DIR/.ssh/known_hosts}

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

log() {
	printf '%s\n' "$*"
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

controller_ip() {
	"$MINIVM" ip --wait="$CONTROLLER_IP_WAIT" "$CONTROLLER"
}

need "$MINIVM"
need ssh

[ -f "$SSH_KEY" ] || die "SSH key not found: $SSH_KEY; run 'make demo-up' first"

ip=$(controller_ip)
mkdir -p "$METADATA_DIR"

log "creating k0s worker token on $CONTROLLER_USER@$ip with expiry $TOKEN_EXPIRY"
ssh \
	-i "$SSH_KEY" \
	-o IdentitiesOnly=yes \
	-o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
	-o BatchMode=yes \
	-o StrictHostKeyChecking=accept-new \
	"$CONTROLLER_USER@$ip" \
	-- doas k0s token create --role worker --expiry "$TOKEN_EXPIRY" > "$TOKEN_FILE.tmp"

chmod 0600 "$TOKEN_FILE.tmp"
mv "$TOKEN_FILE.tmp" "$TOKEN_FILE"
log "wrote $TOKEN_FILE"
