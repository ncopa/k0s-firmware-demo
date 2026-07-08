#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

cd "$ROOT"

DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
KUBECONFIG=${KUBECONFIG:-$DEMO_DIR/kubeconfig}
FIRMWARE=${FIRMWARE:-$ROOT/k0s-fw.efi}
METADATA_DIR=${METADATA_DIR:-$DEMO_DIR/metadata}
METADATA_PID=${METADATA_PID:-$METADATA_DIR/metadata-serve.pid}
WORKER_NODE=${WORKER_NODE:-k0s-fw-worker-1}
WORKLOAD_APP=${DEMO_WORKLOAD_NAME:-demo-workload}


if [ -t 1 ]; then
	bold=$(printf '\033[1m')
	dim=$(printf '\033[2m')
	blue=$(printf '\033[34m')
	reset=$(printf '\033[0m')
else
	bold=
	dim=
	blue=
	reset=
fi

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

require_metadata_server() {
	if [ -s "$METADATA_PID" ] && kill -0 "$(cat "$METADATA_PID")" 2>/dev/null; then
		return
	fi

	cat >&2 <<EOF
$PROG: metadata server is not running

Start it in a separate terminal or tmux window so the audience can see
NoCloud metadata requests while the worker boots:

  cd $ROOT
  make demo-metadata

With tmux:

  tmux new-window -n metadata 'cd $ROOT && make demo-metadata'

Then rerun:

  make demo-worker
EOF
	exit 1
}

pause() {
	if [ $# -ge 1 ]; then
		printf '\n%s%s%s\n' "$dim" "$1" "$reset"
	fi
	printf '\n%sPress Enter to continue%s' "$dim" "$reset"
	IFS= read -r _ || true
	printf '\n'
}

section() {
	printf '\n%s%s%s\n' "$bold" "$1" "$reset"
}

run() {
	printf '\n%s$ %s%s\n' "$blue" "$*" "$reset"
	"$@"
}

[ -f "$KUBECONFIG" ] || die "kubeconfig not found: $KUBECONFIG; run 'make demo-up' before the talk"
[ -f "$FIRMWARE" ] || die "firmware image not found: $FIRMWARE; run 'make firmware' before the talk"
require_metadata_server

clear
section "1. The cluster is already running"

export KUBECONFIG

run kubectl get nodes
run kubectl get pods -A

pause
section "2. The worker is a boot artifact"
run ls -lh "$FIRMWARE"

pause
section "3. Boot the firmware image"
pause "When the login prompt appears, exit QEMU with Ctrl-A X."
run ./scripts/fw-run.sh

section "4. Clean up stopped worker"
run kubectl delete node "$WORKER_NODE" --ignore-not-found
run kubectl delete pod -l "app.kubernetes.io/name=$WORKLOAD_APP" --ignore-not-found
