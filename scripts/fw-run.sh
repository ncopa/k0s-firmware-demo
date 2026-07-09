#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

QEMU=${QEMU:-qemu-system-aarch64}
EFI=${EFI:-/opt/homebrew/share/qemu/edk2-aarch64-code.fd}
FIRMWARE=${FIRMWARE:-$ROOT/BOOTAA64.EFI}
RUN_DIR=${RUN_DIR:-$ROOT/.demo/fw-test}
ESP_DIR=${ESP_DIR:-$RUN_DIR/esp}
MEMORY=${MEMORY:-8192}
SSH_HOST_PORT=${SSH_HOST_PORT:-2222}
METADATA_PORT=${METADATA_PORT:-8080}
METADATA_URL=${METADATA_URL:-http://10.0.2.2:$METADATA_PORT/}
DATASOURCE=${DATASOURCE:-ds=nocloud;s=$METADATA_URL}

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

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

need "$QEMU"
[ -f "$EFI" ] || die "UEFI firmware not found: $EFI"
[ -f "$FIRMWARE" ] || die "firmware image not found: $FIRMWARE; run 'make firmware'"

mkdir -p "$ESP_DIR/EFI/BOOT"
cp "$FIRMWARE" "$ESP_DIR/EFI/BOOT/BOOTAA64.EFI"

cat <<EOF
Firmware boot test: Kubernetes worker as a boot artifact

This is not installing an OS. QEMU is booting a UKI from a temporary EFI
system partition, with the initramfs acting as the runtime filesystem.

UKI:      $FIRMWARE
ESP:      $ESP_DIR
Machine:  $QEMU -machine virt
Console:  ttyAMA0 on this terminal
SSH:      ssh -F /dev/null -i .demo/id_ed25519 -p $SSH_HOST_PORT alpine@127.0.0.1
Metadata: $DATASOURCE
Exit:     Ctrl-A X

Expected signal:
- kernel cmdline includes console=ttyAMA0
- OpenRC starts from initramfs
- login prompt appears on /dev/ttyAMA0
- with metadata server: tiny-cloud sees NoCloud data from SMBIOS

EOF

run "$QEMU" \
	-accel hvf \
	-machine virt \
	-cpu host \
	-m "$MEMORY" \
	-bios "$EFI" \
	-smbios "type=1,serial=$DATASOURCE" \
	-nographic \
	-serial mon:stdio \
	-boot "menu=off,splash-time=0,reboot-timeout=0" \
	-netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$SSH_HOST_PORT-:22" \
	-device virtio-net-pci,netdev=net0 \
	-drive "if=virtio,format=raw,file=fat:rw:$ESP_DIR" \
	"$@"
