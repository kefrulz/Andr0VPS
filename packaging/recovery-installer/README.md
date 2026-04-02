# TWRP Installer

This repository now includes a build path for an experimental `beyond0lte` TWRP-flashable Linux installer zip.

Build it with:

```bash
./scripts/build-flashable-zip.sh
```

The generated artifacts land in:

- `/Users/kefrulz/Desktop/Andr0VPS/build/Andr0VPS-beyond0lte-twrp.zip`
- `/Users/kefrulz/Desktop/Andr0VPS/build/beyond0lte-flashzip/boot-linux-beyond0lte.img`

Install model:

- flash `boot.img` to the `boot` partition
- flash `dtbo.img` to the `dtbo` partition
- replace the `system` partition contents with a small Linux rootfs
- keep TWRP in the recovery partition

Important caveat:

- this is an honest bring-up artifact, not a guaranteed polished distro port
- it reuses a public `beyond0lte` TWRP kernel path because a finished upstream postmarketOS `beyond0lte` package still is not available
- Docker provisioning is best-effort on first boot and depends on what the included kernel actually exposes at runtime

