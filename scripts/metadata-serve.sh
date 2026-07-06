#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

PYTHON=${PYTHON:-python3}
METADATA_DIR=${METADATA_DIR:-$ROOT/.demo/metadata}
METADATA_PORT=${METADATA_PORT:-8080}
GUEST_METADATA_URL=${GUEST_METADATA_URL:-http://10.0.2.2:$METADATA_PORT/}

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
local-hostname: k0s-fw-worker-1
EOF
	fi
	if [ ! -f "$METADATA_DIR/user-data" ]; then
		cat > "$METADATA_DIR/user-data" <<'EOF'
#cloud-config
runcmd:
  - echo metadata-ok >/run/metadata-ok
EOF
	fi
}

need "$PYTHON"
write_default_metadata

PIDFILE=${METADATA_DIR:-$ROOT/.demo/metadata}/metadata-serve.pid
echo $$ > "$PIDFILE"

# Clean up PID file on exit
trap 'rm -f "$PIDFILE"' EXIT

cat <<EOF
Serving NoCloud metadata for the firmware boot demo

Host directory: $METADATA_DIR
Guest URL:      $GUEST_METADATA_URL

Build firmware with:
  make firmware

Boot it with:
  make fw-run

EOF

exec "$PYTHON" -m http.server "$METADATA_PORT" --directory "$METADATA_DIR"
