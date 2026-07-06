#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

MINIVM=${MINIVM:-minivm}
CONTROLLER=${CONTROLLER:-k0s-controller}
DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
PURGE=${PURGE:-0}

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

instance_exists() {
	"$MINIVM" show "$1" >/dev/null 2>&1
}

instance_running() {
	"$MINIVM" list | awk -v name="$1" '$1 == name && $2 == "running" { found = 1 } END { exit !found }'
}

delete_instance() {
	name=$1
	i=0
	while [ "$i" -lt 30 ]; do
		if "$MINIVM" delete "$name"; then
			return
		fi
		i=$((i + 1))
		sleep 1
	done
	die "failed to delete $name"
}

have "$MINIVM" || die "$MINIVM is required"

if instance_exists "$CONTROLLER"; then
	if instance_running "$CONTROLLER"; then
		log "stopping $CONTROLLER"
		"$MINIVM" poweroff "$CONTROLLER" >/dev/null 2>&1 || "$MINIVM" kill "$CONTROLLER" >/dev/null 2>&1 || true
	else
		log "$CONTROLLER is already stopped"
	fi
	log "deleting $CONTROLLER"
	delete_instance "$CONTROLLER"
else
	log "$CONTROLLER does not exist"
fi

if [ "$PURGE" = 1 ]; then
	log "removing $DEMO_DIR"
	rm -rf "$DEMO_DIR"
else
	log "keeping $DEMO_DIR; use PURGE=1 make demo-down to remove generated demo config"
fi
