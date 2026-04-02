# Kernel

## Kernel Direction

The practical kernel base for this project is a downstream Samsung Exynos 9820 kernel, not mainline.

Why:

- nearby packaged S10-family postmarketOS ports already use that approach
- it is the only realistic way to get storage, display, Wi-Fi, and phone-specific glue up early
- the goal is a working Linux server first, not immediate upstream purity

## Family Reference Point

Upstream `pmaports` currently contains a packaged `linux-samsung-beyond1lte` kernel using:

- version family: `4.14.x`
- source lineage: Samsung Exynos 9820 downstream kernel

This repo treats that as the nearest public reference point for `beyond0lte`.

## What Depends On Kernel Support

- mounting the persistent rootfs
- Wi-Fi and firmware loading
- USB-C Ethernet adapter support
- container namespaces and cgroups
- overlayfs for Docker
- bridge / veth networking
- thermal throttling behavior
- power stability under sustained load

## Container-Relevant Status From The Nearby Family Config

The `beyond1lte` family config shows encouraging basics:

- `CONFIG_NAMESPACES=y`
- `CONFIG_USER_NS=y`
- `CONFIG_PID_NS=y`
- `CONFIG_NET_NS=y`
- `CONFIG_CGROUPS=y`
- `CONFIG_MEMCG=y`
- `CONFIG_CGROUP_PIDS=y`
- `CONFIG_CGROUP_DEVICE=y`
- `CONFIG_SECCOMP=y`
- `CONFIG_BRIDGE=y`
- `CONFIG_BRIDGE_NETFILTER=y`
- `CONFIG_VETH=y`
- `CONFIG_OVERLAY_FS=y`
- `CONFIG_EXT4_FS=y`
- `CONFIG_F2FS_FS=y`

It also shows a few notable weaknesses:

- `CONFIG_BLK_CGROUP` is not enabled
- `CONFIG_BINFMT_MISC` is not enabled
- `CONFIG_NF_TABLES` is not enabled

Those are not automatic deal-breakers, but they do push this repo toward a conservative Docker-first Tier 1 plan.

## Kernel Work Items

1. clone the nearest working family config
2. rename and adapt it for `beyond0lte`
3. boot to shell
4. verify storage, Wi-Fi, USB networking, and thermal behavior
5. add container-centric config improvements where safe
6. only then chase optional UI and mobile features

## Thermal Reality

Phone hardware is not a server board.

Expect:

- thermal throttling under sustained compile or container workloads
- reduced battery life if operated off-battery
- heat concentration around SoC and charging path

Use low-power service defaults and avoid pretending this is a fanless mini-PC with unlimited cooling.

