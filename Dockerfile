FROM alpine:3.24.1 AS build

RUN apk add --no-cache \
	curl linux-virt pigz ukify systemd-efistub openrc zstd

RUN apk add --root /initramfs \
	--initdb \
	--keys-dir /etc/apk/keys \
	--repositories-file /etc/apk/repositories \
	\
	alpine-base \
	openrc \
	tiny-cloud

RUN cp -ra /lib/modules /initramfs/lib/

RUN sed -i -e 's/^#ttyS0/ttyS0/' /initramfs/etc/inittab
RUN cp /etc/apk/repositories /initramfs/etc/apk/

RUN curl https://get.k0s.sh | sh
RUN cp /usr/local/bin/k0s /initramfs/usr/local/bin/

RUN chroot /initramfs /sbin/rc-update add devfs sysinit \
	&& chroot /initramfs /sbin/rc-update add dmesg sysinit \
	&& chroot /initramfs /sbin/rc-update add mdev sysinit \
	&& chroot /initramfs /sbin/rc-update add hwdrivers sysinit \
	&& chroot /initramfs /sbin/rc-update add cgroups sysinit \
	\
	&& chroot /initramfs /sbin/rc-update add seedrng boot \
	&& chroot /initramfs /sbin/rc-update add syslog boot \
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
	--cmdline="console=ttyS0 rdinit=/sbin/init panic=-1" \
	--output=/k0s-fw.efi

FROM scratch AS artifacts
COPY --from=build /k0s-fw.efi /
