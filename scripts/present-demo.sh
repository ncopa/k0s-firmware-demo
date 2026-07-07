#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
KUBECONFIG=${KUBECONFIG:-$DEMO_DIR/kubeconfig}
FIRMWARE=${FIRMWARE:-$ROOT/k0s-fw.efi}
KUBECONFIG_DISPLAY=${KUBECONFIG_DISPLAY:-.demo/kubeconfig}
FIRMWARE_DISPLAY=${FIRMWARE_DISPLAY:-k0s-fw.efi}
METADATA_DIR=${METADATA_DIR:-$DEMO_DIR/metadata}
METADATA_PID=${METADATA_PID:-$METADATA_DIR/metadata-serve.pid}

if [ -t 1 ]; then
	bold=$(printf '\033[1m')
	dim=$(printf '\033[2m')
	green=$(printf '\033[32m')
	blue=$(printf '\033[34m')
	reset=$(printf '\033[0m')
else
	bold=
	dim=
	green=
	blue=
	reset=
fi

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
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
  make metadata-token
  make metadata-serve

With tmux:

  tmux new-window -n metadata 'cd $ROOT && make metadata-token && make metadata-serve'

Then rerun:

  scripts/present-demo.sh
EOF
	exit 1
}

pause() {
	printf '\n%sPress Enter to continue%s' "$dim" "$reset"
	IFS= read -r _ || true
	printf '\n'
}

section() {
	printf '\n%s%s%s\n' "$bold" "$1" "$reset"
	printf '%s\n' "$2"
}

run() {
	printf '%s$ %s%s\n' "$blue" "$*" "$reset"
	"$@"
}

show_cmd() {
	printf '%s$ %s%s\n' "$blue" "$*" "$reset"
}

need kubectl
[ -f "$KUBECONFIG" ] || die "kubeconfig not found: $KUBECONFIG; run 'make demo-up' before the talk"
[ -f "$FIRMWARE" ] || die "firmware image not found: $FIRMWARE; run 'make firmware' before the talk"
require_metadata_server

clear
printf '%sYour Kubernetes Node Is Not a Server%s\n' "$bold" "$reset"
printf '%sWe will boot a worker image as a firmware-like artifact.%s\n' "$green" "$reset"

pause
section "1. The boring part is already running" \
	"The controller exists so the demo can focus on the worker boot model."

export KUBECONFIG

show_cmd kubectl get pods -A -o wide
kubectl get pods -A -o wide

pause
section "2. The worker is a boot artifact" \
	"No installed operating system disk is needed for this boot test."
show_cmd ls -lh "$FIRMWARE_DISPLAY"
ls -lh "$FIRMWARE"

pause
section "3. Boot the firmware image" \
	"QEMU will boot the UKI in the foreground. Watch for ttyAMA0, OpenRC, and the Alpine login prompt."
printf '%sWhen the login prompt appears, exit QEMU with Ctrl-A X.%s\n' "$dim" "$reset"
pause
show_cmd make fw-run

cd "$ROOT"
show_cmd "Starting worker boot (Ctrl-A X to exit, then we'll check if it joined the cluster)"
./scripts/fw-run.sh

# After QEMU exits, show whether the worker appeared in the cluster
echo ""
section "4. Verify: the worker joined the cluster" \
	"After exiting QEMU, let's check if the new node appeared."
show_cmd kubectl get nodes -o wide
kubectl get nodes -o wide --kubeconfig "$KUBECONFIG"
