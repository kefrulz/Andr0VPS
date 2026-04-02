# Boot Flow

## Actual Boot Chain

This project does not replace Samsung's immutable low-level boot stages.

The realistic boot flow is:

1. Samsung boot ROM
2. Samsung bootloader chain
3. verified boot / `vbmeta` decision point
4. flashed Linux boot image
5. initramfs
6. persistent Linux rootfs on internal flash
7. `systemd`
8. `sshd`, networking, container runtime, application services

## What "Complete Replacement" Means Here

It means:

- no Android userspace in normal operation
- Linux kernel and Linux rootfs are primary
- persistent services run under Linux

It does not mean:

- replacing Samsung boot ROM
- replacing Samsung Download Mode
- removing the need for recovery and rollback tooling

## AVB / vbmeta

Official TWRP documentation for `beyond0lte` explicitly warns that verified boot must be handled correctly or the device will fail to boot.

Practical implication:

- the boot chain must either use a disabled-verification `vbmeta` path or another known-good recovery/kernel strategy compatible with the selected images

## Initramfs Responsibilities

The initramfs should be responsible for:

- locating the persistent rootfs
- mounting the rootfs read-write
- handling early firmware and module loading where needed
- dropping to emergency shell on mount failure

## Server Boot Target

The first reliable server milestone is:

- automatic boot to multi-user target
- predictable network
- reachable SSH
- persistent journal
- no interactive local UI dependency

## Failure Modes To Expect

- AVB or `vbmeta` mismatch
- kernel boots but cannot mount rootfs
- missing firmware for Wi-Fi
- boot loops caused by bad `fstab`
- initramfs shell with no clear display output

