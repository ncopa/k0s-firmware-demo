#!/bin/sh

set -eu

PROG=${0##*/}

MINIVM=${MINIVM:-minivm}
SOCKET_VMNET_GATEWAY=${SOCKET_VMNET_GATEWAY:-192.168.105.1}

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

log() {
	printf '%s\n' "$*"
}

have() {
	command -v "$1" >/dev/null 2>&1
}

have "$MINIVM" || die "$MINIVM is required"

if "$MINIVM" socket-vmnet-status 2>/dev/null | grep -q 'socket_vmnet running'; then
	log "socket_vmnet is running"
	exit 0
fi

log "starting socket_vmnet"
sudo "$MINIVM" socket-vmnet-start --gateway="$SOCKET_VMNET_GATEWAY"
