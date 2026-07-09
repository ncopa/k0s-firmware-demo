FROM alpine:3.24.1 AS build
ARG K0S_BIN=cache/k0s
ARG KERNEL_CMDLINE="console=ttyAMA0 rdinit=/sbin/init panic=-1"

RUN apk add --no-cache \
	linux-virt pigz ukify systemd-efistub openrc zstd

RUN apk add --root /initramfs \
	--initdb \
	--keys-dir /etc/apk/keys \
	--repositories-file /etc/apk/repositories \
	\
	alpine-base \
	doas \
	e2fsprogs \
	openrc \
	tiny-cloud


RUN cp -ra /lib/modules /initramfs/lib/

COPY --chmod=0755 init /initramfs/init
COPY --chmod=0755 prepare-var.initd /initramfs/etc/init.d/prepare-var

RUN if grep -q '^#ttyAMA0' /initramfs/etc/inittab; then \
		sed -i -e 's/^#ttyAMA0/ttyAMA0/' /initramfs/etc/inittab; \
	else \
		printf '%s\n' 'ttyAMA0::respawn:/sbin/getty -L ttyAMA0 115200 vt100' >> /initramfs/etc/inittab; \
	fi
RUN cp /etc/apk/repositories /initramfs/etc/apk/

COPY ${K0S_BIN} /k0s
RUN install -D -m 0755 /k0s /initramfs/usr/local/bin/k0s

RUN chroot /initramfs /sbin/rc-update add devfs sysinit \
	&& chroot /initramfs /sbin/rc-update add sysfs sysinit \
	&& chroot /initramfs /sbin/rc-update add dmesg sysinit \
	&& chroot /initramfs /sbin/rc-update add mdev sysinit \
	&& chroot /initramfs /sbin/rc-update add hwdrivers sysinit \
	&& chroot /initramfs /sbin/rc-update add cgroups sysinit \
	\
	&& chroot /initramfs /sbin/rc-update add seedrng boot \
	&& chroot /initramfs /sbin/rc-update add syslog boot \
	&& chroot /initramfs /sbin/rc-update add prepare-var boot \
	&& chroot /initramfs /sbin/rc-update add tiny-cloud-boot boot \
	\
	&& chroot /initramfs /sbin/rc-update add tiny-cloud-early default \
	&& chroot /initramfs /sbin/rc-update add tiny-cloud-main default \
	&& chroot /initramfs /sbin/rc-update add tiny-cloud-final default

RUN cd /initramfs && find . -print0 \
	| cpio --null -o -H newc 2>/dev/null \
	| zstd -9 > ../initramfs.cpio.zstd

RUN ukify build \
	--linux=/boot/vmlinuz-virt \
	--initrd=/initramfs.cpio.zstd \
	--cmdline="$KERNEL_CMDLINE" \
	--output=/BOOTAA64.EFI

FROM scratch AS artifacts
COPY --from=build /BOOTAA64.EFI /
