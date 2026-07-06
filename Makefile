ALPINE_CONTROLLER_IMAGE_URL ?= https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/cloud/aws_alpine-3.24.1-aarch64-uefi-tiny-r0.vhd
ALPINE_CONTROLLER_IMAGE ?= cache/alpine-controller.vhd

.DELETE_ON_ERROR:
.PHONY: firmware cache cache-alpine demo-up demo-down clean clean-all

firmware: k0s-fw.efi

cache: cache-alpine

cache-alpine: $(ALPINE_CONTROLLER_IMAGE)

$(ALPINE_CONTROLLER_IMAGE):
	mkdir -p "$$(dirname "$@")"
	curl -L -f -o "$@.tmp" "$(ALPINE_CONTROLLER_IMAGE_URL)"
	mv "$@.tmp" "$@"

k0s-fw.efi: Dockerfile
	docker build -t k0s-uki:build .
	id=$$(docker create k0s-uki:build /bin/sh); docker cp $$id:/$@ $@; docker rm $$id

demo-up: firmware cache-alpine
	./scripts/demo-up.sh

demo-down:
	./scripts/demo-down.sh

clean:
	rm -f k0s-fw.efi

clean-all: clean
	rm -rf cache .demo
