# Storage

## Goal

The Linux root filesystem must survive reboot and live on internal flash.

## Recommended Layout

For early success, prefer:

- internal `userdata` partition reformatted for Linux use
- `ext4` rootfs
- persistent `/var/log/journal`
- persistent `/var/lib/docker`

## Why ext4 First

`ext4` is the safest first target for:

- Linux rootfs recovery work
- predictable mounting
- Docker `overlay2`
- fsck behavior

`f2fs` is possible on Samsung flash hardware, but it is not the right default for a server-first bring-up unless you specifically validate container storage on it.

## Rootfs Persistence Rules

- do not mount rootfs from a ramdisk after early testing
- ensure `fstab` uses stable identifiers such as `PARTUUID=` or `UUID=`
- keep `/etc/fstab` conservative until the device has completed multiple clean boots

## Container Storage

Tier 1 Docker expectation:

- data root: `/var/lib/docker`
- storage driver: `overlay2`

Fallbacks:

- `fuse-overlayfs` or `vfs` only if overlay problems appear
- dedicated ext4 data partition if rootfs choice becomes inconvenient

## UFS Wear And Service Posture

This is phone flash, not datacenter SSD media.

Recommended habits:

- persistent journaling with rate limits
- avoid chatty logs
- avoid heavy image churn
- keep container images small
- use restart policies intentionally

## Mounting Checklist

- root is read-write after boot
- `findmnt /` points to internal flash, not tmpfs
- `/var/lib/docker` exists and is writable
- `/boot` or equivalent boot assets are not accidentally mounted read-only in a way that blocks updates

