#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

cd "$ROOT"

DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
WORKER_NUMBER=${1:-1}
KUBECONFIG=${KUBECONFIG:-$DEMO_DIR/kubeconfig}
FIRMWARE=${FIRMWARE:-$ROOT/BOOTAA64.EFI}
METADATA_DIR=${METADATA_DIR:-$DEMO_DIR/metadata}
METADATA_PID=${METADATA_PID:-$METADATA_DIR/metadata-serve.pid}
INSTANCE_ID=${INSTANCE_ID:-${WORKER_NODE:-k0s-fw-worker-$WORKER_NUMBER}}
WORKER_HOSTNAME=${WORKER_HOSTNAME:-$INSTANCE_ID}
WORKER_NODE=${WORKER_NODE:-$WORKER_HOSTNAME}
INSTANCE_METADATA_DIR=${INSTANCE_METADATA_DIR:-$METADATA_DIR/$INSTANCE_ID}
METADATA_PORT=${METADATA_PORT:-8080}
METADATA_URL=${METADATA_URL:-http://10.0.2.2:$METADATA_PORT/$INSTANCE_ID/}
SSH_HOST_PORT=${SSH_HOST_PORT:-2200$WORKER_NUMBER}
TOKEN_FILE=${TOKEN_FILE:-$INSTANCE_METADATA_DIR/k0s-worker.token}
MINIVM=${MINIVM:-minivm}
CONTROLLER=${CONTROLLER:-k0s-controller}
CONTROLLER_USER=${CONTROLLER_USER:-alpine}
CONTROLLER_IP_WAIT=${CONTROLLER_IP_WAIT:-60}
SSH_KEY=${SSH_KEY:-$DEMO_DIR/id_ed25519}
SSH_PUBKEY=${SSH_PUBKEY:-$SSH_KEY.pub}
SSH_KNOWN_HOSTS=${SSH_KNOWN_HOSTS:-$DEMO_DIR/.ssh/known_hosts}
WORKLOAD_APP=${DEMO_WORKLOAD_NAME:-demo-workload}
DISK=${DISK:-$DEMO_DIR/${WORKER_HOSTNAME}.img}


if [ -t 1 ]; then
	bold=$(printf '\033[1m')
	dim=$(printf '\033[2m')
	cmd_color=$(printf '\033[96m')
	reset=$(printf '\033[0m')
else
	bold=
	dim=
	cmd_color=
	reset=
fi

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

run_to_file() {
	file=$1
	shift
	printf '\n%s$ %s > %s%s\n' "$cmd_color" "$*" "$file" "$reset"
	"$@" > "$file"
}

controller_ip() {
	"$MINIVM" ip --wait="$CONTROLLER_IP_WAIT" "$CONTROLLER"
}

machine_id() {
	if command -v md5sum >/dev/null 2>&1; then
		printf '%s' "$INSTANCE_ID" | md5sum | cut -d' ' -f1
	else
		printf '%s' "$INSTANCE_ID" | md5 -q
	fi
}

write_metadata() {
	[ -s "$SSH_KEY" ] || die "SSH key not found: $SSH_KEY; run 'make demo-up' before the talk"
	[ -s "$SSH_PUBKEY" ] || die "SSH public key not found: $SSH_PUBKEY; run 'make demo-up' before the talk"

	ip=$(controller_ip)
	machine_id=$(machine_id)
	mkdir -p "$INSTANCE_METADATA_DIR"

	run_to_file "$TOKEN_FILE" ssh \
		-i "$SSH_KEY" \
		-o IdentitiesOnly=yes \
		-o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
		-o BatchMode=yes \
		-o StrictHostKeyChecking=accept-new \
		"$CONTROLLER_USER@$ip" \
		-- doas k0s token create --role worker
	run chmod 0600 "$TOKEN_FILE"

	cat > "$INSTANCE_METADATA_DIR/meta-data" <<EOF
instance-id: $INSTANCE_ID
hostname: $WORKER_HOSTNAME
EOF

	cat > "$INSTANCE_METADATA_DIR/user-data" <<EOF
#cloud-config
#ssh_authorized_keys:
#$(sed 's/^/  - /' "$SSH_PUBKEY")
write_files:
  - path: /etc/machine-id
    permissions: '0644'
    content: "$machine_id"
  - path: /etc/k0s/worker-token
    permissions: '0600'
    content: |
$(sed 's/^/      /' "$TOKEN_FILE")
runcmd:
  - k0s install worker --token-file /etc/k0s/worker-token
  - rc-service k0sworker start
EOF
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

Then rerun:

  make demo-worker-1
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
	printf '\n%s$ %s%s\n' "$cmd_color" "$*" "$reset"
	"$@"
}

[ -f "$KUBECONFIG" ] || die "kubeconfig not found: $KUBECONFIG; run 'make demo-up' before the talk"
[ -f "$FIRMWARE" ] || die "firmware image not found: $FIRMWARE; run 'make firmware' before the talk"
require_metadata_server

clear
section "The cluster is already running"

export KUBECONFIG

run kubectl get nodes
run kubectl get pods -A
pause

section "Prepare worker join token for metadata"
need "$MINIVM"
need ssh
write_metadata
pause

if [ "$WORKER_NUMBER" = 1 ]; then
	need yq
	section "Meta data is served from $METADATA_URL"
	run yq "$INSTANCE_METADATA_DIR/meta-data"
	run yq "$INSTANCE_METADATA_DIR/user-data"
	pause
fi

section "How the boot artifact was built"
run sed -n '/^RUN ukify/,/BOOTAA64.EFI/p' Dockerfile
pause

section "The worker is a boot artifact"
cat <<'EOF'
BOOTAA64.EFI
+-----------------------------+
| Linux kernel                |
+-----------------------------+
| initramfs (Alpine Linux)    |
|   OpenRC + k0s + tiny-cloud |
+-----------------------------+
| kernel cmdline              |
+-----------------------------+
EOF
run du -sh "$FIRMWARE"
run file "$FIRMWARE"
pause

if [ "$WORKER_NUMBER" = 2 ] && ! [ -f "$DISK" ]; then
	section "Create disk image"
	run qemu-img create "$DISK" 10G
fi

set --
if [ -f "$DISK" ]; then
	section "Using disk image $DISK"
	set -- -drive "if=virtio,file=$DISK"
	pause
fi

section "Boot the firmware image"
pause "When the login prompt appears, exit QEMU with Ctrl-A X."
env METADATA_URL="$METADATA_URL" DATASOURCE="ds=nocloud;s=$METADATA_URL" SSH_HOST_PORT="$SSH_HOST_PORT" ./scripts/fw-run.sh "$@"

section "Clean up stopped worker"
run kubectl delete node "$WORKER_NODE" --ignore-not-found --wait=false --request-timeout=5s
run kubectl delete pod -l "app.kubernetes.io/name=$WORKLOAD_APP" --ignore-not-found --wait=false --request-timeout=5s
