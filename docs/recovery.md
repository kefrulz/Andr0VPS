# Recovery

Update `2026-04-01`: treat `Lineage recovery` as the main recovery anchor once a clean Lineage boot is confirmed. Keep `TWRP` only as a secondary escape hatch.

## Recovery Philosophy

Assume you will need rollback more than once.

Before the first flash:

- download exact stock Samsung firmware for your device/region
- verify you can enter Download Mode
- verify you can enter Recovery Mode
- keep a known-good TWRP image locally

## Fast Recovery Paths

### Best case

- device still reaches Linux
- collect logs with SSH
- fix configuration

### Common case

- device reaches TWRP
- mount partitions
- pull logs over `adb`
- reflash known-good boot or rootfs assets

### Worst case

- device only reaches Download Mode
- reflash recovery or stock firmware

## What To Collect After A Failed Boot

- `/sys/fs/pstore/*`
- `journalctl -b -1` if the system booted far enough previously
- initramfs logs if available
- kernel command line
- `dmesg`
- TWRP `recovery.log`

## Early Boot Logging Reality

Phones rarely give you the luxury of an exposed serial console. That means:

- `pstore` matters
- persistent journal matters
- conservative `fstab` and service ordering matter

## Recovery Tools In This Repo

- [`scripts/collect-logs.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/collect-logs.sh)
- [`scripts/detect-device.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/detect-device.sh)
- [`checks/verify-storage.sh`](/Users/kefrulz/Desktop/Andr0VPS/checks/verify-storage.sh)

## Non-Negotiable Advice

- keep stock firmware ready before every kernel iteration
- change one boot-critical variable at a time
- do not combine kernel, initramfs, `fstab`, and container changes in a single untested flash
