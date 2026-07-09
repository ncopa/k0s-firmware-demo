#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
KUBECONFIG=${KUBECONFIG:-$DEMO_DIR/kubeconfig}
export KUBECONFIG

if [ -t 1 ]; then
	cmd_color=$(printf '\033[96m')
	reset=$(printf '\033[0m')
else
	cmd_color=
	reset=
fi

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

run() {
	printf '\n%s$ %s%s\n' "$cmd_color" "$*" "$reset"
	"$@"
}

[ -f "$KUBECONFIG" ] || die "kubeconfig not found: $KUBECONFIG; run 'make demo-up' before the talk"

run kubectl get nodes
run kubectl get pods -A
