# Flashing

Update `2026-04-01`: the preferred install path is a clean `Lineage recovery` baseline plus the repo's direct recovery installer or payload flashing workflow. `TWRP` remains a fallback tool, not the primary route.

## Reality Check

There is no honest "one command" flashing path for `beyond0lte` yet.

This repo assumes a staged approach:

1. unlock the Samsung bootloader
2. get a trusted recovery path on the device
3. prepare a Linux rootfs overlay and packaging assets
4. boot or flash a Linux kernel + initramfs
5. place the persistent rootfs on internal flash

## Required Host Tools

Use [`scripts/prepare-host-macos.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/prepare-host-macos.sh) to prepare:

- `adb`
- `heimdall`
- `git`
- `curl`
- `xz`
- supporting GNU userland tools

## Preferred Install Path

For this device family, the most practical early bring-up path is:

- Samsung Download Mode for recovery / partition flashing
- `TWRP` as recovery anchor
- recovery-side sideload or internal-flash deployment of Linux assets

Why this path:

- official TWRP exists for `beyond0lte`
- official TWRP explicitly documents this device as `system-as-root` and warns about `vbmeta` / AVB behavior
- nearby postmarketOS S10-family devices are installed through recovery zip workflows

## High-Level Sequence

1. Back up everything and download exact stock Samsung firmware for your region.
2. Enable OEM unlock in Android developer options if the stock firmware still boots.
3. Unlock the bootloader and accept that user data will be wiped.
4. Flash or boot TWRP for `beyond0lte`.
5. Disable or replace AVB/vbmeta verification as required by the recovery/kernel path.
6. Format the target Linux rootfs partitioning layout.
7. Install the Linux boot assets and rootfs.
8. Reboot into Linux and run first-boot provisioning.

## Partition Strategy

Two realistic approaches exist:

### Preferred early bring-up

Use `userdata` as the Linux rootfs target.

Pros:

- easiest place to get a large persistent rootfs
- avoids pretending the Android system partition layout is already polished for this port
- matches the general style of recovery-zip-based postmarketOS bring-up

Cons:

- still depends on a custom boot path and recovery install logic

### More aggressive direct-flash path

Flash boot assets and rootfs into Samsung partitions directly with Heimdall.

Pros:

- closer to a true single-purpose Linux install

Cons:

- higher brick risk
- harder rollback
- not the right first milestone for `beyond0lte`

## Host Notes For macOS

Samsung's official Windows-first Odin workflow is not the best fit on a Mac. Use:

- `Heimdall` for Download Mode flashing where possible
- `adb` for recovery and Linux-side communication

## Hard Warnings

- Never flash assets built for `beyond1lte` or `beyond2lte` onto `beyond0lte` without adapting them first.
- Do not proceed unless you have the exact stock firmware package available for rollback.
- Do not assume the display is reliable enough to save you during a failed boot.
- Do not erase `userdata` until you have copied anything you still need off the device.

## Files To Read With This

- [`docs/boot-flow.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/boot-flow.md)
- [`docs/recovery.md`](/Users/kefrulz/Desktop/Andr0VPS/docs/recovery.md)
- [`scripts/unlock-flash-notes.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/unlock-flash-notes.sh)
