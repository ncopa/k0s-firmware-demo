#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

KUBECONFIG=${KUBECONFIG:-$ROOT/.demo/kubeconfig}
FIRMWARE=${FIRMWARE:-$ROOT/k0s-fw.efi}
KUBECONFIG_DISPLAY=${KUBECONFIG_DISPLAY:-.demo/kubeconfig}
FIRMWARE_DISPLAY=${FIRMWARE_DISPLAY:-k0s-fw.efi}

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
exec ./scripts/fw-run.sh
