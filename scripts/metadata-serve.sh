#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

PYTHON=${PYTHON:-python3}
YQ=${YQ:-yq}
METADATA_DIR=${METADATA_DIR:-$ROOT/.demo/metadata}
METADATA_PORT=${METADATA_PORT:-8080}
GUEST_METADATA_URL=${GUEST_METADATA_URL:-http://10.0.2.2:$METADATA_PORT/}
TOKEN_FILE=${TOKEN_FILE:-$METADATA_DIR/k0s-worker.token}
DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
SSH_KEY=${SSH_KEY:-$DEMO_DIR/id_ed25519}
SSH_PUBKEY=${SSH_PUBKEY:-$SSH_KEY.pub}

if [ -t 1 ]; then
	bold=$(printf '\033[1m')
	blue=$(printf '\033[34m')
	reset=$(printf '\033[0m')
else
	bold=
	blue=
	reset=
fi

section() {
	printf '\n%s%s%s\n' "$bold" "$1" "$reset"
}

run() {
	printf '\n%s$ %s%s\n' "$blue" "$*" "$reset"
	"$@"
}

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

write_default_metadata() {
	mkdir -p "$METADATA_DIR"
	if [ ! -f "$METADATA_DIR/meta-data" ]; then
		cat > "$METADATA_DIR/meta-data" <<'EOF'
instance-id: k0s-fw-worker-1
hostname: k0s-fw-worker-1
EOF
	fi
}

render_user_data() {
	[ -s "$TOKEN_FILE" ] || die "worker token not found: $TOKEN_FILE; run 'make metadata-token'"
	[ -s "$SSH_PUBKEY" ] || die "SSH public key not found: $SSH_PUBKEY; run 'make demo-up'"

	cat > "$METADATA_DIR/user-data" <<EOF
#cloud-config
ssh_authorized_keys:
$(sed 's/^/  - /' "$SSH_PUBKEY")
write_files:
  - path: /etc/k0s/worker-token
    permissions: '0600'
    content: |
$(sed 's/^/      /' "$TOKEN_FILE")
runcmd:
  - command -v k0s || wget -O- https://get.k0s.sh | sh
  - k0s install worker --token-file /etc/k0s/worker-token --kubelet-extra-args=--local-storage-capacity-isolation=false
  - rc-service k0sworker start
EOF
}

need "$PYTHON"
need "$YQ"

write_default_metadata
render_user_data

PIDFILE=${METADATA_DIR:-$ROOT/.demo/metadata}/metadata-serve.pid
echo $$ > "$PIDFILE"

# Clean up PID file on exit
trap 'rm -f "$PIDFILE"' EXIT

cat <<EOF
Serving NoCloud metadata for the firmware boot demo

Host directory: $METADATA_DIR
Guest URL:      $GUEST_METADATA_URL
EOF

run "$YQ" "$METADATA_DIR"/meta-data
run "$YQ" "$METADATA_DIR"/user-data
run exec "$PYTHON" -m http.server "$METADATA_PORT" --directory "$METADATA_DIR"
