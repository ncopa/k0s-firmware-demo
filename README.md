# k0s-UKI

This project builds a Unified Kernel Image (UKI) for VM-based k0s workers.
The UKI contains the Linux kernel, an Alpine initramfs, k0s, tiny-cloud, and
an embedded kernel command line built with `ukify`.

The initramfs is the runtime root filesystem. The VM does not need a separate
installed operating system: it boots the UKI, starts OpenRC from tmpfs, reads
NoCloud metadata, optionally prepares persistent `/var` storage, and starts
k0s from the supplied cloud-init config.

## Boot Flow

On boot, the initramfs userspace:

1. Starts a minimal Alpine/OpenRC system from initramfs.
2. Lets tiny-cloud read NoCloud metadata.
3. Looks for an existing ext4 filesystem labeled `K0S_VAR`.
4. If none exists, finds one blank writable disk of at least 2 GiB and formats
   it directly as ext4 with label `K0S_VAR`.
5. Mounts that filesystem on `/var`; if no suitable disk exists, keeps `/var`
   on tmpfs.
6. Runs cloud-init commands from metadata, typically installing and starting
   the k0s worker service.

## Metadata

Two NoCloud delivery modes are intended to work:

- A config volume labeled `CIDATA`, such as a small ISO or vfat disk attached
  by the hypervisor.
- A metadata URL passed through SMBIOS serial, which is the path used by the
  demo scripts.

For the metadata-server path, `scripts/fw-run.sh` passes a datasource string
like `ds=nocloud;s=http://10.0.2.2:8080/<instance-id>/` to QEMU with
`-smbios type=1,serial=...`. `scripts/demo-worker.sh` writes the matching
`meta-data` and `user-data` files under `.demo/metadata/`.

## Build

Build the firmware image:

```sh
make firmware
```

This downloads the configured k0s binary if needed, builds the initramfs in
Docker, and writes `BOOTAA64.EFI`.

Useful build variables:

- `K0S_VERSION`, defaulting to the version in `Makefile`
- `K0S_ARCH`, defaulting to `arm64`
- `KERNEL_CMDLINE`, defaulting to `console=ttyAMA0 rdinit=/init panic=-1`

## Demo

Prepare the controller VM and kubeconfig:

```sh
make demo-up
```

Start the metadata server in a separate terminal:

```sh
make demo-metadata
```

Boot a worker from the UKI:

```sh
make demo-worker-1
```

Boot a second worker with a persistent `/var` disk:

```sh
make demo-worker-2
```

Check cluster status:

```sh
make status
```

Clean up the controller and demo state:

```sh
make demo-down
```

## Requirements

The demo scripts expect:

- Docker, for building the UKI
- QEMU for `aarch64`
- `minivm`, for the controller VM and socket_vmnet integration
- `k0sctl`, for controller provisioning
- `kubectl`, for status and workload commands
- `yq`, for displaying worker metadata during the demo
- `ssh`, `ssh-keygen`, and `ssh-keyscan`

`scripts/fw-run.sh` defaults to the Homebrew EDK2 firmware path
`/opt/homebrew/share/qemu/edk2-aarch64-code.fd`; override it with `EFI=...` if
your firmware is elsewhere.
