.PHONY: firmware demo-up demo-down clean

firmware: k0s-fw.efi

k0s-fw.efi: Dockerfile
	docker build -t k0s-uki:build .
	id=$$(docker create k0s-uki:build /bin/sh); docker cp $$id:/$@ $@; docker rm $$id

demo-up: firmware
	./scripts/demo-up.sh

demo-down:
	./scripts/demo-down.sh

clean:
	rm -f k0s-fw.efi
