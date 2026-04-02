# Validation

## Success Definition

The device is only "installed" when all of the following are true:

- it boots repeatedly without a local rescue step
- rootfs is persistent on internal flash
- SSH is reachable after boot
- networking comes up automatically
- the chosen container runtime starts automatically
- a test container runs successfully
- the management UI is reachable when enabled
- services survive reboot

## Validation Order

1. device and architecture
2. boot and storage
3. network
4. SSH
5. container runtime
6. management UI
7. reboot persistence

## Scripts

Use:

- [`checks/verify-kernel.sh`](/Users/kefrulz/Desktop/Andr0VPS/checks/verify-kernel.sh)
- [`checks/verify-storage.sh`](/Users/kefrulz/Desktop/Andr0VPS/checks/verify-storage.sh)
- [`checks/verify-network.sh`](/Users/kefrulz/Desktop/Andr0VPS/checks/verify-network.sh)
- [`checks/verify-containers.sh`](/Users/kefrulz/Desktop/Andr0VPS/checks/verify-containers.sh)
- [`checks/verify-services.sh`](/Users/kefrulz/Desktop/Andr0VPS/checks/verify-services.sh)
- [`scripts/healthcheck.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/healthcheck.sh)

## Minimum Acceptance Bar

- `uname -m` returns `aarch64`
- root mount is persistent and writable
- `systemctl is-enabled sshd` returns `enabled`
- a default route exists
- `docker info` succeeds for Tier 1
- `docker run --rm hello-world` succeeds for Tier 1
- Portainer answers on `9443` or `9000` when enabled
- all required services come back after reboot

