ALPINE_CONTROLLER_IMAGE_URL ?= https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/cloud/aws_alpine-3.24.1-aarch64-uefi-tiny-r0.vhd
ALPINE_CONTROLLER_IMAGE ?= cache/alpine-controller.vhd
K0S_VERSION ?= v1.36.2+k0s.0
K0S_ARCH ?= arm64
K0S_URL ?= https://github.com/k0sproject/k0s/releases/download/$(K0S_VERSION)/k0s-$(K0S_VERSION)-$(K0S_ARCH)
K0S_BIN ?= cache/k0s
KERNEL_CMDLINE ?= console=ttyAMA0 rdinit=/init panic=-1

.DELETE_ON_ERROR:
.PHONY: firmware cache cache-alpine cache-k0s metadata-token metadata-serve fw-run alpine-iso-run demo-metadata demo-worker-1 demo-worker-2 demo-workload demo-up demo-down status clean clean-all

firmware: BOOTAA64.EFI

cache: cache-alpine cache-k0s

cache-alpine: $(ALPINE_CONTROLLER_IMAGE)

$(ALPINE_CONTROLLER_IMAGE):
	mkdir -p "$$(dirname "$@")"
	curl -L -f -o "$@.tmp" "$(ALPINE_CONTROLLER_IMAGE_URL)"
	mv "$@.tmp" "$@"

cache-k0s: $(K0S_BIN)

$(K0S_BIN):
	mkdir -p "$$(dirname "$@")"
	curl -L -f -o "$@.tmp" "$(K0S_URL)"
	chmod +x "$@.tmp"
	mv "$@.tmp" "$@"

BOOTAA64.EFI: Dockerfile Makefile $(K0S_BIN) init prepare-var.initd
	docker build --build-arg K0S_BIN="$(K0S_BIN)" --build-arg KERNEL_CMDLINE="$(KERNEL_CMDLINE)" -t k0s-uki:build .
	id=$$(docker create k0s-uki:build /bin/sh); docker cp $$id:/$@ $@; docker rm $$id

metadata-serve:
	./scripts/metadata-serve.sh

metadata-token:
	./scripts/metadata-token.sh

fw-run: firmware
	./scripts/fw-run.sh

alpine-iso-run:
	./scripts/alpine-iso-run.sh

demo-metadata: metadata-serve

demo-worker-1 demo-worker-2: BOOTAA64.EFI
	./scripts/demo-worker.sh $(@:demo-worker-%=%)

demo-workload:
	./scripts/demo-workload.sh

demo-up: firmware cache-alpine cache-k0s
	./scripts/demo-up.sh

demo-down:
	minivm kill k0s-controller || true
	minivm delete k0s-controller || true
	rm -rf .demo

status:
	./scripts/status.sh

clean:
	rm -f BOOTAA64.EFI

clean-all: clean demo-down
	rm -rf cache
