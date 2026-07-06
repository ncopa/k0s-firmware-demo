
k0s-fw.efi: Dockerfile
	docker build -t k0s-uki:build .
	id=$$(docker create k0s-uki:build /bin/sh); docker cp $$id:/$@ $@
