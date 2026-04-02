# Initramfs Notes

The initramfs is the critical bridge between a flashed boot image and a persistent Linux server rootfs.

It should be responsible for:

- finding the intended root partition
- mounting it read-write
- loading device-critical modules and firmware early where needed
- exposing an emergency shell when root mounting fails
- preserving useful boot failure state in `pstore` where possible

For this target, an initramfs failure is more likely than a normal Linux server because:

- bootloader constraints are Samsung-specific
- display feedback may be weak or absent
- partition naming and `PARTUUID` discovery need real-device validation

