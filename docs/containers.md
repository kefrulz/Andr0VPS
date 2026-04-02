# Containers

Update `2026-04-01`: live kernel inspection on the clean Lineage boot shows `CONFIG_USER_NS`, `CONFIG_BRIDGE`, `CONFIG_BRIDGE_NETFILTER`, and `CONFIG_NF_TABLES` are missing from the stock kernel. This repo therefore defaults Docker to `host-network` mode and does not claim honest bridged networking or rootless Podman by default.

## Default Choice

Tier 1 uses `Docker`, not `Podman`.

## Why Docker Wins Here

For this specific phone and kernel family, Docker is the more realistic first target because the neighboring S10-family kernel config already shows the classic ingredients Docker wants:

- namespaces
- cgroups
- seccomp
- bridge networking
- veth
- overlayfs
- `iptables`-style netfilter support

By contrast, a modern Podman stack is still plausible, but it is a less conservative first bet on a Samsung downstream 4.14 kernel that is missing a few newer conveniences.

## Tier 1

Expected configuration:

- rootful Docker daemon
- `overlay2` storage driver
- bridge networking
- `Portainer` container for optional local or remote management

## Tier 2

When Docker bridge mode or overlay2 is unstable:

- run rootful Docker or Podman with `--network=host`
- use simpler service containers
- defer multi-container NAT/bridge complexity
- prefer native systemd services for critical workloads

## Tier 3

If containers are blocked by kernel or userspace:

- keep the device as a Linux server
- ship workloads as native packages or systemd services
- continue kernel and runtime debugging without reverting to Android

## Kernel Feature Checklist

Container operation depends on:

- cgroups
- namespaces
- overlayfs
- bridge networking
- veth
- seccomp
- conntrack / NAT path
- writable persistent storage

## Storage Driver Considerations

Preferred:

- `overlay2` on `ext4`

Fallback:

- `vfs` for debugging only
- `fuse-overlayfs` where supported

## Management UI

Because Tier 1 chooses Docker, the repo ships:

- Portainer compose file

If you later validate Podman cleanly enough to prefer it, there is also a sample quadlet for a more Podman-native service flow.
