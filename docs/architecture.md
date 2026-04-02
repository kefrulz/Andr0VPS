# Architecture

Update `2026-04-01`: the chosen userspace is now `Debian bookworm`, not `postmarketOS`. The repo still uses the Samsung/Lineage downstream kernel path because that is the only realistic hardware base for `beyond0lte` today.

## Design Goal

After a successful install, the device should behave like a small ARM64 Linux server:

- boots straight into Linux userspace
- starts `systemd`
- enables SSH automatically
- mounts persistent internal storage
- brings up networking without a local UI requirement
- starts a container runtime and core services on boot

## Chosen Stack

- base OS: `postmarketOS`
- init system: `systemd` from `postmarketos:systemd`
- kernel strategy: Samsung downstream Exynos 9820 kernel, initially derived from the upstream `beyond1lte` family package references
- persistence target: internal UFS storage, preferably `userdata` formatted as `ext4`
- remote admin: `OpenSSH`
- network manager: `systemd-networkd` plus `wpa_supplicant`
- name resolution: `systemd-resolved`
- Tier 1 containers: `Docker`
- optional UI: only after headless bring-up is stable

## Why postmarketOS + systemd

This combination gives the project the best mix of:

- closest upstream device-family knowledge
- real phone flashing workflows
- `aarch64` Linux userspace
- normal server-style service management

It is stronger for this target than using a Debian-derived mobile stack that still assumes Android compatibility layers as the primary path.

## Host / Build / Target Split

### Host

Your `MacBook Air M2` is used for:

- ADB and Heimdall tooling
- recovery image download and flashing
- rootfs overlay preparation
- packaging notes and log collection

### Build Artifacts

This repo prepares:

- rootfs config overlays
- systemd unit templates
- container definitions
- kernel config targets and checklists
- validation and log-collection scripts

### Target

The phone becomes:

- a Linux boot target
- a persistent rootfs host
- an SSH endpoint
- a container host

## Filesystem Strategy

Preferred layout:

- `/` on internal UFS
- `/boot` provided by the flashed boot image / initramfs path
- `/var/lib/docker` on the same persistent rootfs or a dedicated ext4 volume
- `/var/log/journal` persistent

Recommended filesystem:

- `ext4` for rootfs and container storage

Why:

- best-understood Docker `overlay2` behavior
- simplest recovery behavior
- fewer surprises than `f2fs` for a server-first deployment

## Service Model

At steady state:

- `sshd.service` enabled
- `systemd-networkd.service` enabled
- `systemd-resolved.service` enabled
- `wpa_supplicant@wlan0.service` enabled when Wi-Fi is used
- `docker.service` enabled for Tier 1
- healthcheck timer enabled

## Local UI Position

Local graphical UI is optional and not the priority.

For this device, the honest order is:

1. boot reliably
2. mount persistent storage
3. bring up network
4. enable SSH
5. validate containers
6. only then experiment with a lightweight UI
