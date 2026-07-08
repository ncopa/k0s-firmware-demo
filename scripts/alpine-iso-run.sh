#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

QEMU=${QEMU:-qemu-system-aarch64}
EFI=${EFI:-/opt/homebrew/share/qemu/edk2-aarch64-code.fd}
ALPINE_ISO=${ALPINE_ISO:-$HOME/Downloads/alpine-virt-3.24.1-aarch64.iso}
MEMORY=${MEMORY:-4096}
SSH_HOST_PORT=${SSH_HOST_PORT:-2223}
METADATA_PORT=${METADATA_PORT:-8080}
METADATA_URL=${METADATA_URL:-http://10.0.2.2:$METADATA_PORT/}
DATASOURCE=${DATASOURCE:-ds=nocloud;s=$METADATA_URL}

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

need "$QEMU"
[ -f "$EFI" ] || die "UEFI firmware not found: $EFI"
[ -f "$ALPINE_ISO" ] || die "Alpine ISO not found: $ALPINE_ISO; set ALPINE_ISO=/path/to/alpine.iso"

cat <<EOF
Alpine ISO boot test with NoCloud metadata over HTTP

ISO:       $ALPINE_ISO
Machine:   $QEMU -machine virt
Console:   ttyAMA0 on this terminal
Metadata:  $METADATA_URL
SMBIOS:    $DATASOURCE
SSH:       ssh -F /dev/null -i .demo/id_ed25519 -p $SSH_HOST_PORT alpine@127.0.0.1
Exit:      Ctrl-A X

Start metadata in another terminal first:
  cd $ROOT
  make metadata-token
  make metadata-serve

EOF

exec "$QEMU" \
	-accel hvf \
	-machine virt \
	-cpu host \
	-m "$MEMORY" \
	-bios "$EFI" \
	-nographic \
	-serial mon:stdio \
	-boot "d,menu=off,splash-time=0,reboot-timeout=0" \
	-smbios "type=1,serial=$DATASOURCE" \
	-netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$SSH_HOST_PORT-:22" \
	-device virtio-net-pci,netdev=net0 \
	-device virtio-scsi-pci,id=scsi0 \
	-drive "if=none,media=cdrom,id=alpineiso,readonly=on,file=$ALPINE_ISO" \
	-device scsi-cd,drive=alpineiso,bootindex=1 \
	"$@"
