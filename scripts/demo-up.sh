#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

MINIVM=${MINIVM:-minivm}
K0SCTL=${K0SCTL:-k0sctl}

CONTROLLER=${CONTROLLER:-k0s-controller}
CONTROLLER_USER=${CONTROLLER_USER:-alpine}
CONTROLLER_MEMORY=${CONTROLLER_MEMORY:-4G}
CONTROLLER_DISK_SIZE=${CONTROLLER_DISK_SIZE:-8G}
CONTROLLER_IMAGE=${CONTROLLER_IMAGE:-$ROOT/cache/alpine-controller.vhd}
CONTROLLER_IMAGE_URL=${CONTROLLER_IMAGE_URL:-file://$CONTROLLER_IMAGE}

DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
CONTROLLER_USER_DATA=${CONTROLLER_USER_DATA:-$DEMO_DIR/controller.user-data.yaml}
K0SCTL_CONFIG=${K0SCTL_CONFIG:-$DEMO_DIR/k0sctl.yaml}
KUBECONFIG=${KUBECONFIG:-$DEMO_DIR/kubeconfig}
K0SCTL_HOME=${K0SCTL_HOME:-$DEMO_DIR}
K0S_VERSION=${K0S_VERSION:-v1.36.2+k0s.0}
K0S_BIN=${K0S_BIN:-$ROOT/cache/k0s}
SSH_KEY=${SSH_KEY:-$DEMO_DIR/id_ed25519}
SSH_KNOWN_HOSTS=${SSH_KNOWN_HOSTS:-$DEMO_DIR/.ssh/known_hosts}
SOCKET_VMNET_GATEWAY=${SOCKET_VMNET_GATEWAY:-192.168.105.1}
K0SCTL_TIMEOUT=${K0SCTL_TIMEOUT:-5m}
CONTROLLER_IP_WAIT=${CONTROLLER_IP_WAIT:-60}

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

need() {
	have "$1" || die "$1 is required"
}

instance_exists() {
	"$MINIVM" show "$1" >/dev/null 2>&1
}

instance_running() {
	"$MINIVM" list | awk -v name="$1" '$1 == name && $2 == "running" { found = 1 } END { exit !found }'
}

ensure_demo_key() {
	need ssh-keygen
	mkdir -p "$DEMO_DIR" "$DEMO_DIR/.ssh"
	if [ -f "$SSH_KEY" ]; then
		log "using existing $SSH_KEY"
		return
	fi
	log "creating $SSH_KEY"
	ssh-keygen -t ed25519 -N '' -f "$SSH_KEY" -C k0s-firmware-demo >/dev/null
}

quote_yaml() {
	printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"
}

ensure_user_data() {
	if [ -f "$CONTROLLER_USER_DATA" ]; then
		if ! grep -F -q -f "$SSH_KEY.pub" "$CONTROLLER_USER_DATA"; then
			die "$CONTROLLER_USER_DATA exists but does not authorize $SSH_KEY.pub; remove it or set SSH_KEY to an authorized key"
		fi
		log "using existing $CONTROLLER_USER_DATA"
		return
	fi
	pubkey=$(cat "$SSH_KEY.pub")
	cat > "$CONTROLLER_USER_DATA" <<EOF
#cloud-config
ssh_authorized_keys:
  - $(quote_yaml "$pubkey")
runcmd:
  - sed -i -e 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=1/' /etc/default/grub
  - update-grub
EOF
	log "created $CONTROLLER_USER_DATA"
}

ensure_socket_vmnet() {
	if "$MINIVM" socket-vmnet-status 2>/dev/null | grep -q 'socket_vmnet running'; then
		log "socket_vmnet is running"
		return
	fi
	log "starting socket_vmnet"
	sudo "$MINIVM" socket-vmnet-start --gateway="$SOCKET_VMNET_GATEWAY"
}

ensure_controller() {
	if instance_exists "$CONTROLLER"; then
		log "using existing $CONTROLLER"
		return
	fi
	log "creating $CONTROLLER"
	"$MINIVM" create "$CONTROLLER" \
		image_url="$CONTROLLER_IMAGE_URL" \
		disk_size="$CONTROLLER_DISK_SIZE" \
		memory="$CONTROLLER_MEMORY" \
		net=socket_vmnet \
		ssh_identity="$SSH_KEY" \
		user_data="$CONTROLLER_USER_DATA"
}

start_controller() {
	if instance_running "$CONTROLLER"; then
		log "$CONTROLLER is already running"
		return
	fi
	log "starting $CONTROLLER"
	"$MINIVM" start "$CONTROLLER"
}

controller_ip() {
	"$MINIVM" ip --wait="$CONTROLLER_IP_WAIT" "$CONTROLLER"
}

wait_for_ssh() {
	i=0
	ip=$(controller_ip)
	log "waiting for SSH on $CONTROLLER_USER@$ip" >&2
	while [ "$i" -lt 60 ]; do
		current_ip=$(controller_ip)
		if [ "$current_ip" != "$ip" ]; then
			ip=$current_ip
			log "controller ip changed to $ip" >&2
		fi
		if ssh -i "$SSH_KEY" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 "$CONTROLLER_USER@$ip" -- true >/dev/null 2>&1; then
			log "SSH is ready on $CONTROLLER_USER@$ip" >&2
			printf '%s\n' "$ip"
			return
		fi
		i=$((i + 1))
		if [ $((i % 5)) -eq 0 ]; then
			log "still waiting for SSH on $CONTROLLER_USER@$ip ($((i * 2))s)" >&2
		fi
		sleep 2
	done
	die "timed out waiting for SSH on $CONTROLLER_USER@$ip"
}

write_known_hosts() {
	ip=$1
	need ssh-keyscan
	mkdir -p "$(dirname "$SSH_KNOWN_HOSTS")"
	ssh-keygen -R "$ip" -f "$SSH_KNOWN_HOSTS" >/dev/null 2>&1 || true
	ssh-keyscan -T 10 "$ip" > "$SSH_KNOWN_HOSTS.tmp" 2>/dev/null
	mv "$SSH_KNOWN_HOSTS.tmp" "$SSH_KNOWN_HOSTS"
	log "wrote $SSH_KNOWN_HOSTS"
}

write_k0sctl_config() {
	ip=$1
	cat > "$K0SCTL_CONFIG" <<EOF
apiVersion: k0sctl.k0sproject.io/v1beta1
kind: Cluster
metadata:
  name: k0s-firmware-demo
spec:
  k0s:
    version: $K0S_VERSION
  hosts:
    - role: controller
      uploadBinary: true
      k0sBinaryPath: $K0S_BIN
      openSSH:
        address: $ip
        user: $CONTROLLER_USER
        keyPath: $SSH_KEY
        disableMultiplexing: true
        options:
          IdentitiesOnly: true
          UserKnownHostsFile: $SSH_KNOWN_HOSTS
EOF
	log "wrote $K0SCTL_CONFIG"
}

provision_controller() {
	need "$K0SCTL"
	ip=$1
	[ -f "$SSH_KEY" ] || die "SSH key not found: $SSH_KEY"
	[ -x "$K0S_BIN" ] || die "k0s binary not found or not executable: $K0S_BIN; run 'make cache-k0s'"
	write_known_hosts "$ip"
	log "provisioning controller with k0sctl"
	HOME="$K0SCTL_HOME" "$K0SCTL" apply --config "$K0SCTL_CONFIG" --timeout "$K0SCTL_TIMEOUT"
}

write_kubeconfig() {
	log "writing $KUBECONFIG"
	HOME="$K0SCTL_HOME" "$K0SCTL" kubeconfig --config "$K0SCTL_CONFIG" > "$KUBECONFIG"
}

need "$MINIVM"
ensure_demo_key
ensure_user_data
ensure_controller
if ! instance_running "$CONTROLLER"; then
	ensure_socket_vmnet
fi
start_controller
ip=$(wait_for_ssh)
write_k0sctl_config "$ip"
provision_controller "$ip"
write_kubeconfig

log "demo controller is ready"
log "controller ip: $(controller_ip)"
log "export KUBECONFIG=$KUBECONFIG"
