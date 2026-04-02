#!/usr/bin/env bash
set -euo pipefail

cat <<'EOF'
[unlock-flash] This script is informational on purpose.
[unlock-flash] It does not unlock or flash the phone automatically.

[unlock-flash] Pre-flight checklist:
[unlock-flash] 1. Confirm the device is Samsung Galaxy S10e Exynos (beyond0lte).
[unlock-flash] 2. Download the exact stock firmware package for your region.
[unlock-flash] 3. Enable Developer Options and OEM Unlock if Android still boots.
[unlock-flash] 4. Expect a full data wipe when unlocking the bootloader.
[unlock-flash] 5. Keep battery above 60 percent and use a reliable USB-C cable.

[unlock-flash] Flash-chain notes:
[unlock-flash] - Official TWRP exists for beyond0lte.
[unlock-flash] - The device is system-as-root and AVB/vbmeta matters.
[unlock-flash] - A bad vbmeta or recovery/kernel mismatch can cause an immediate boot failure.
[unlock-flash] - On macOS, prefer Heimdall and adb instead of relying on Odin.

[unlock-flash] Safe sequence:
[unlock-flash] 1. Validate model/codename with scripts/detect-device.sh
[unlock-flash] 2. Unlock bootloader
[unlock-flash] 3. Boot or flash TWRP
[unlock-flash] 4. Verify you can reach recovery before changing rootfs assets
[unlock-flash] 5. Only then flash Linux boot assets and rootfs payloads

[unlock-flash] Do not proceed if:
[unlock-flash] - the phone is a Snapdragon variant
[unlock-flash] - the bootloader cannot be unlocked
[unlock-flash] - you do not have stock firmware ready for recovery
EOF

