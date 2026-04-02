# Andr0VPS

Turn a Samsung Galaxy S10e Exynos (`beyond0lte`) into a Linux-first ARM64 server by treating the device as a real bring-up target, not as an Android customization project.

This repository is intentionally opinionated:

- Target device: `Samsung Galaxy S10e Exynos` only
- Explicitly unsupported: Snapdragon S10e variants, locked-bootloader variants, Android-first workarounds
- Base userspace: `Debian bookworm arm64` with `systemd`
- Hardware base: LineageOS `beyond0lte` kernel, `dtb`, `dtbo`, and recovery chain
- Runtime choice: `Docker` for Tier 1, with host-network defaults on the stock Lineage kernel
- Install model: persistent Linux root filesystem on internal `userdata`, flashed through the real Samsung boot chain

## Feasibility Summary

As of `2026-04-01`, this is realistic as a serious Lineage-kernel Linux bring-up, not as a turnkey mainline-phone port.

- The clean-boot baseline is now a real `beyond0lte` Lineage install, so the project uses that boot chain as the hardware truth.
- Android userspace is no longer the target runtime; it is only the recovery and reference environment.
- The Linux distro itself is a real Debian `arm64` rootfs on `userdata`, finished on-device via `debootstrap --second-stage` in the initramfs.
- The stock Lineage kernel is good enough for `systemd`, SSH, storage, and Docker itself, but it is missing `CONFIG_USER_NS`, `CONFIG_BRIDGE`, `CONFIG_BRIDGE_NETFILTER`, and `CONFIG_NF_TABLES`. That means rootless Podman and default bridged container networking are not honest defaults yet.

## Chosen Architecture

The repo now assumes:

- Samsung boot ROM / bootloader chain remains in place
- LineageOS provides the proven kernel, recovery, `dtb`, and `dtbo`
- Linux initramfs and Debian rootfs become the primary runtime
- Rootfs lives on internal UFS storage and survives reboot
- `systemd` manages `sshd`, networking, Docker, and health checks

That still is not "mainline Linux on a phone" in the purest sense. It is a downstream-kernel bring-up based on Samsung's Exynos 9820 platform, which is the practical path for this device.

## Runtime Tiers

### Tier 1

Native Linux rootfs on internal flash with:

- Debian `bookworm`
- `systemd`
- `openssh-server`
- Wi-Fi or USB/Ethernet headless access
- `Docker` with `overlay2`
- boot-time startup of core services
- `Portainer` in host-network mode as an optional management UI

### Tier 2

Limited Linux server mode when container networking or storage features are incomplete:

- rootful `Podman` or `Docker`
- host networking instead of bridged networking
- `vfs` or conservative storage settings if `overlay2` is unstable
- native systemd services for core workloads

### Tier 3

Fallback bring-up mode when the kernel or flashing state is still unstable:

- SSH-only device
- persistent rootfs
- no default container promise
- focus on logs, recovery, and kernel iteration

## Repo Layout

- [`README.md`](/Users/kefrulz/Desktop/Andr0VPS/README.md)
- [`docs/feasibility.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/feasibility.md)
- [`docs/supported-variants.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/supported-variants.md)
- [`docs/architecture.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/architecture.md)
- [`docs/flashing.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/flashing.md)
- [`docs/boot-flow.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/boot-flow.md)
- [`docs/kernel.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/kernel.md)
- [`docs/storage.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/storage.md)
- [`docs/networking.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/networking.md)
- [`docs/containers.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/containers.md)
- [`docs/recovery.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/recovery.md)
- [`docs/validation.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/validation.md)
- [`scripts/prepare-host-macos.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/prepare-host-macos.sh)
- [`scripts/bootstrap-rootfs.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/bootstrap-rootfs.sh)
- [`scripts/firstboot.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/firstboot.sh)
- [`rootfs/`](/Users/kefrulz/Desktop/Andr0VPS/rootfs)
- [`kernel/`](/Users/kefrulz/Desktop/Andr0VPS/kernel)
- [`packaging/`](/Users/kefrulz/Desktop/Andr0VPS/packaging)
- [`containers/`](/Users/kefrulz/Desktop/Andr0VPS/containers)
- [`checks/`](/Users/kefrulz/Desktop/Andr0VPS/checks)

## Quick Start

1. Read [`docs/supported-variants.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/supported-variants.md) and confirm your phone is `SM-G970F` or another Exynos `beyond0lte` variant with an unlockable bootloader.
2. Run [`scripts/prepare-host-macos.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/prepare-host-macos.sh) on the MacBook.
3. Read [`docs/flashing.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/flashing.md) and [`scripts/unlock-flash-notes.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/unlock-flash-notes.sh) before touching the device.
4. Build the real Debian rootfs and Lineage-based boot image with [`scripts/build-flashable-zip.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/build-flashable-zip.sh).
5. Install through recovery with [`scripts/install-direct-recovery.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/install-direct-recovery.sh), or use the generated payloads manually from Lineage recovery.
6. Validate with the scripts in [`checks/`](/Users/kefrulz/Desktop/Andr0VPS/checks).

## Source Anchors

- postmarketOS `Category:Not Packaged`: `Samsung Galaxy S10e (samsung-beyond0lte)` is listed there, which means it has been tested but is not selectable in upstream `pmbootstrap`: [wiki.postmarketos.org/wiki/Category:Not_Packaged](https://wiki.postmarketos.org/wiki/Category%3ANot_Packaged)
- postmarketOS S10-family support exists nearby; the S10+ page shows an active downstream package set, recovery-zip installation path, working Wi-Fi, and working USB networking: [wiki.postmarketos.org/wiki/Samsung_Galaxy_S10%2B_(samsung-beyond2lte)](https://wiki.postmarketos.org/wiki/Samsung_Galaxy_S10%2B_%28samsung-beyond2lte%29)
- upstream `pmaports` currently contains `device-samsung-beyond1lte` and `linux-samsung-beyond1lte`, which this repo treats as the closest family reference point: [gitlab.com/postmarketOS/pmaports](https://gitlab.com/postmarketOS/pmaports)
- Droidian states that its porting model is based on Halium/libhybris and Android vendor support: [github.com/droidian/porting-guide](https://github.com/droidian/porting-guide)
- official TWRP support exists for `beyond0lte`, including current recovery images and AVB/vbmeta warnings: [twrp.me/samsung/samsunggalaxys10e.html](https://twrp.me/samsung/samsunggalaxys10e.html)
- postmarketOS ships a `postmarketos:systemd` repository, making a `systemd` userspace on pmOS realistic: [pkgs.postmarketos.org/package/master/postmarketos%3Asystemd/aarch64/systemd](https://pkgs.postmarketos.org/package/master/postmarketos%3Asystemd/aarch64/systemd)
