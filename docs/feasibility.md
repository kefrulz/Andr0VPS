# Feasibility

Update `2026-04-01`: the active implementation path in this repo is `Debian bookworm arm64` on `userdata`, booted by a custom initramfs on top of the proven `Lineage beyond0lte` kernel, `dtb`, `dtbo`, and recovery chain. Older `postmarketOS` and `TWRP` references below are legacy bring-up context, not the primary plan.

## Exact Summary

For a `Samsung Galaxy S10e Exynos (beyond0lte)`, replacing Android with a Linux-first ARM64 server is `partially realistic`, but it is not a finished distro install today.

- `Realistic`: Samsung bootloader unlock, TWRP-based recovery path, internal-flash Linux rootfs, SSH-first administration, persistent storage, kernel bring-up, basic services, and a plausible Tier 1 Docker host.
- `Risky`: exact `beyond0lte` device packaging, screen/touch polish, modem features, power management under sustained server load, and container behavior on the vendor 4.14 kernel without extra kernel work.
- `Not honest to promise today`: a polished turnkey installer, fully verified desktop UI, or guaranteed Podman parity with a modern SBC/server distro.

## Why This Is A Bring-up Project

The key upstream fact is that `samsung-beyond0lte` is known to postmarketOS but still sits in `Category:Not Packaged`. In plain terms:

- the device is not imaginary
- Linux boot attempts on this hardware family are not hypothetical
- upstream still does not ship a ready-made `device-samsung-beyond0lte` package

That means the right framing is:

- not "install Linux like a Raspberry Pi image"
- not "flash Android plus tricks"
- but "finish a family-based downstream Linux port and operate it as a server"

## Family Evidence

The strongest concrete signal is the adjacent Exynos S10 family support already published upstream.

On the packaged `beyond2lte` S10+ postmarketOS page, upstream currently reports:

- flashing: works
- USB networking: works
- Wi-Fi: works
- screen: broken

That does not prove the S10e is solved, but it strongly supports the repo's priorities:

- headless first
- network first
- local UI later
- downstream kernel bring-up instead of pretending the whole phone stack is polished

## Most Realistic Base

`postmarketOS` is the best base for this phone.

Why:

- the Exynos S10 family already has nearby packaged targets in upstream `pmaports`
- postmarketOS has a practical Samsung flashing story through `pmbootstrap`, recovery zips, and Samsung-specific device packages
- pmOS now has a `systemd` repository, which matches server-style boot and service management much better than older OpenRC-only assumptions

Why not Droidian:

- Droidian is valid for Linux-on-phone work, but its own porting guide is explicit that the model is Debian on Android phones via `libhybris` and `Halium`
- that is more Android-vendor-dependent and less aligned with the goal of a Linux-first server on internal flash
- there is no stronger official `beyond0lte` support signal than what nearby postmarketOS family support already offers

## What Is Likely Working First

- boot chain through Samsung download/recovery flow
- internal UFS-backed Linux rootfs
- `aarch64` userspace
- `systemd`
- `sshd`
- Wi-Fi once the matching firmware and userspace configuration are present
- USB-C Ethernet dongles if the kernel enumerates them cleanly
- Docker in a conservative rootful configuration

## What Is Likely Broken Or Unclear Early

- fully upstreamed `beyond0lte` packaging
- panel bring-up details specific to the S10e
- touch and local UI polish
- modem, calls, SMS, and mobile data
- long-run thermals under container load
- deep sleep and power draw
- Podman bridge networking if netfilter behavior differs from a standard server kernel

## Must-Have Hardware For Server Mode

- bootloader unlock
- recovery / flashing access
- kernel boot
- internal flash mount
- Wi-Fi or wired Ethernet
- stable power and thermal behavior

## Hardware That Is Nice But Not Required

- touchscreen
- audio
- camera
- Bluetooth
- modem telephony
- fingerprint reader
- local mobile UI

## Bottom Line

The S10e Exynos can be a useful Linux server target, but only if you accept the actual shape of the work:

- downstream kernel
- Samsung recovery/download constraints
- local packaging work for `beyond0lte`
- validation-driven bring-up

If you want an honest label, call this:

`portable ARM64 server bring-up on Galaxy S10e Exynos, not a finished turnkey distro port`
