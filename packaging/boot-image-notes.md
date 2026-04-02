# Boot Image Notes

## Device Reality

The S10e Exynos uses Samsung's boot chain and a `system-as-root` layout. Official TWRP notes for `beyond0lte` also warn that:

- verified boot matters
- `vbmeta` mismatch can prevent boot
- recovery/kernel selection on this family is not as forgiving as a generic fastboot phone

## Practical Implications

- keep a known-good TWRP image ready
- treat `vbmeta` handling as boot-critical
- do not assume a `fastboot flash boot` style workflow exists

## Early Bring-up Recommendation

First stabilize:

1. recovery path
2. custom kernel boot
3. initramfs mount logic
4. persistent rootfs on `userdata`

Only after that should you consider a more aggressive direct partition flashing model.

## Nearby Family Reference

The public `device-samsung-beyond1lte` package metadata points at Samsung partitions such as:

- `VBMETA`
- `BOOT`
- `SYSTEM`

For `beyond0lte`, this repo intentionally does not hard-code those into an automated flasher until the S10e-specific device package is validated.

