#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

PYTHON=${PYTHON:-python3}
METADATA_DIR=${METADATA_DIR:-$ROOT/.demo/metadata}
METADATA_PORT=${METADATA_PORT:-8080}
GUEST_METADATA_URL=${GUEST_METADATA_URL:-http://10.0.2.2:$METADATA_PORT/}

if [ -t 1 ]; then
	cmd_color=$(printf '\033[96m')
	reset=$(printf '\033[0m')
else
	cmd_color=
	reset=
fi

run() {
	printf '\n%s$ %s%s\n' "$cmd_color" "$*" "$reset"
	"$@"
}

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

need "$PYTHON"

mkdir -p "$METADATA_DIR"

PIDFILE=${METADATA_DIR:-$ROOT/.demo/metadata}/metadata-serve.pid
echo $$ > "$PIDFILE"

# Clean up PID file on exit
trap 'rm -f "$PIDFILE"' EXIT

cat <<EOF
Serving NoCloud metadata for the firmware boot demo

Host directory: $METADATA_DIR
Guest URL:      $GUEST_METADATA_URL
EOF

run exec "$PYTHON" -m http.server "$METADATA_PORT" --directory "$METADATA_DIR"
