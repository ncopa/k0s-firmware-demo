# k0s-UKI (VM-first, initramfs-root) — boots, provisions disks, runs k0s

This project builds and ships a **Unified Kernel Image (UKI)** intended for **virtual machines**.  
The UKI contains:

- Linux kernel
- initramfs (also acts as the **root filesystem**; no separate root disk required)
- embedded kernel command line (via `systemd-stub` / `ukify`)

On boot, the initramfs userspace:

1. Brings up a minimal system from initramfs (tmpfs root)
2. Finds and mounts a config volume labeled **`CIDATA`**
3. Prepares any **empty disks** it discovers (partition + format)
4. Mounts the prepared disk(s) as **`/var`**
5. Starts **k0s** using config read from `CIDATA`

The intent is a “cloud-image-like” VM appliance that boots fast, needs no pre-installed OS, and can self-provision storage.

---

## What it does on boot

### 1) Runs from initramfs
The initramfs is the root filesystem. This makes it suitable for:
- immutable nodes
- diskless boots
- predictable / minimal OS surface

### 2) Loads config from `CIDATA`
The boot logic scans block devices for a filesystem **labeled `CIDATA`** (commonly a small ISO/vfat disk attached by the hypervisor).


