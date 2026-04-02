#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BUILD_ROOT="${PROJECT_ROOT}/build/beyond0lte-flashzip"
ZIP_PATH="${PROJECT_ROOT}/build/Andr0VPS-beyond0lte-recovery.zip"
BOOT_IMG="${BUILD_ROOT}/boot-linux-beyond0lte.img"
ROOTFS_TAR="${BUILD_ROOT}/rootfs-userdata.tar.gz"
DTB_IMG="${BUILD_ROOT}/dtb-beyond0lte.img"
DTBO_IMG="${BUILD_ROOT}/dtbo-beyond0lte.img"
VBMETA_IMG="${BUILD_ROOT}/vbmeta-beyond0lte.img"
AUTH_MODE_FILE="${BUILD_ROOT}/auth-mode"

DEBIAN_SUITE="${DEBIAN_SUITE:-bookworm}"
BOOT_SOURCE="${BOOT_SOURCE:-lineage-first-stage-handoff}"
DEFAULT_PASSWORD="${DEFAULT_PASSWORD:-andr0vps}"

log() {
  printf '[repack-current-zip] %s\n' "$*"
}

die() {
  printf '[repack-current-zip] ERROR: %s\n' "$*" >&2
  exit 1
}

need_tool() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required tool: $1"
}

need_tool zip
need_tool unzip

[[ -f "${BOOT_IMG}" ]] || die "Missing ${BOOT_IMG}"
[[ -f "${ROOTFS_TAR}" ]] || die "Missing ${ROOTFS_TAR}"
[[ -f "${DTBO_IMG}" ]] || die "Missing ${DTBO_IMG}"
[[ -f "${VBMETA_IMG}" ]] || die "Missing ${VBMETA_IMG}"

auth_mode="password"
if [[ -f "${AUTH_MODE_FILE}" ]]; then
  auth_mode="$(tr -d '\r\n' < "${AUTH_MODE_FILE}")"
fi

stage_dir="$(mktemp -d "${TMPDIR:-/tmp}/andr0vps-repack.XXXXXX")"
trap 'rm -rf "${stage_dir}"' EXIT

mkdir -p "${stage_dir}/META-INF/com/google/android" "${stage_dir}/payload"
cp "${BOOT_IMG}" "${stage_dir}/payload/boot.img"
cp "${ROOTFS_TAR}" "${stage_dir}/payload/rootfs.tar.gz"
cp "${DTBO_IMG}" "${stage_dir}/payload/dtbo.img"
cp "${VBMETA_IMG}" "${stage_dir}/payload/vbmeta.img"
if [[ -f "${DTB_IMG}" ]]; then
  cp "${DTB_IMG}" "${stage_dir}/payload/dtb.img"
fi

cat > "${stage_dir}/META-INF/com/google/android/updater-script" <<'EOF'
ui_print("Andr0VPS uses a custom installer");
EOF

cat > "${stage_dir}/META-INF/com/google/android/update-binary" <<EOF
#!/sbin/sh
set -eu

OUTFD="\$2"
ZIPFILE="\$3"
TMPDIR="/tmp/andr0vps-installer"

ui_print() {
  echo "ui_print \$1" > /proc/self/fd/\$OUTFD
  echo "ui_print" > /proc/self/fd/\$OUTFD
}

abort_install() {
  ui_print "ERROR: \$1"
  exit 1
}

find_block_device() {
  name="\$1"
  for candidate in \
    "/dev/block/platform/13d60000.ufs/by-name/\$name" \
    "/dev/block/bootdevice/by-name/\$name" \
    "/dev/block/by-name/\$name"
  do
    if [ -e "\$candidate" ]; then
      echo "\$candidate"
      return 0
    fi
  done
  return 1
}

mkdir -p "\$TMPDIR"
rm -rf "\$TMPDIR"/*

ui_print "Andr0VPS: extracting payload"
unzip -o "\$ZIPFILE" 'payload/*' -d "\$TMPDIR" >/dev/null 2>&1 || abort_install "failed to extract payload"

device="\$(getprop ro.product.device 2>/dev/null || true)"
build_product="\$(getprop ro.build.product 2>/dev/null || true)"
if [ "\$device" != "beyond0lte" ] && [ "\$build_product" != "beyond0lte" ]; then
  ui_print "Detected ro.product.device=\$device ro.build.product=\$build_product"
  abort_install "this zip is only for Samsung Galaxy S10e Exynos beyond0lte"
fi

USERDATA_DEV="\$(find_block_device userdata || true)"
[ -n "\$USERDATA_DEV" ] || abort_install "failed to resolve userdata partition block device"

ui_print "Andr0VPS: formatting userdata for Linux rootfs"
umount /sdcard 2>/dev/null || true
umount /data 2>/dev/null || true
mkdir -p /tmp/andr0vps-root
umount /tmp/andr0vps-root 2>/dev/null || true
rm -rf /tmp/andr0vps-root/*
/sbin/mke2fs -F -t ext4 -b 4096 -m 0 -L andr0vps-root "\$USERDATA_DEV" >/dev/null 2>&1 || abort_install "failed to format userdata as ext4"
/sbin/e2fsck -fy "\$USERDATA_DEV" >/dev/null 2>&1 || true
mount -t ext4 "\$USERDATA_DEV" /tmp/andr0vps-root || abort_install "failed to mount formatted userdata"

ui_print "Andr0VPS: extracting Linux rootfs to userdata"
tar -xzf "\$TMPDIR/payload/rootfs.tar.gz" -C /tmp/andr0vps-root || abort_install "failed to extract rootfs to userdata"

ui_print "Andr0VPS: cleaning extracted metadata"
find /tmp/andr0vps-root -name '._*' -type f -delete

ui_print "Andr0VPS: normalizing ownership"
find /tmp/andr0vps-root -xdev -type d -exec chown 0:0 {} +
find /tmp/andr0vps-root -xdev -type f -exec chown 0:0 {} +
chmod 700 /tmp/andr0vps-root/root || true
chmod 700 /tmp/andr0vps-root/root/.ssh 2>/dev/null || true
chmod 600 /tmp/andr0vps-root/root/.ssh/authorized_keys 2>/dev/null || true

[ -x /tmp/andr0vps-root/debootstrap/debootstrap ] || abort_install "rootfs verification failed: /debootstrap/debootstrap missing"
[ -f /tmp/andr0vps-root/opt/andr0vps/scripts/firstboot.sh ] || abort_install "rootfs verification failed: Andr0VPS overlay missing"

ui_print "Andr0VPS: preparing chroot mounts"
mkdir -p /tmp/andr0vps-root/proc /tmp/andr0vps-root/sys /tmp/andr0vps-root/dev /tmp/andr0vps-root/run /tmp/andr0vps-root/usr/sbin /tmp/andr0vps-root/var/log /tmp/andr0vps-root/var/lib/andr0vps
grep -qs " /tmp/andr0vps-root/proc " /proc/mounts || mount -t proc proc /tmp/andr0vps-root/proc
grep -qs " /tmp/andr0vps-root/sys " /proc/mounts || mount -t sysfs sysfs /tmp/andr0vps-root/sys
grep -qs " /tmp/andr0vps-root/dev " /proc/mounts || mount --bind /dev /tmp/andr0vps-root/dev
grep -qs " /tmp/andr0vps-root/run " /proc/mounts || mount -t tmpfs tmpfs /tmp/andr0vps-root/run
printf '#!/bin/sh\nexit 101\n' >/tmp/andr0vps-root/usr/sbin/policy-rc.d
chmod 755 /tmp/andr0vps-root/usr/sbin/policy-rc.d

ui_print "Andr0VPS: offline Debian package install"
if ! chroot /tmp/andr0vps-root /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
  /bin/sh -c 'dpkg -i /var/cache/apt/archives/*.deb && dpkg --configure -a'
then
  ui_print "Andr0VPS: bulk dpkg pass needed dependency repair"
fi

ui_print "Andr0VPS: repairing systemd install order"
chroot /tmp/andr0vps-root /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
  /bin/sh -c '
    dpkg -i \
      /var/cache/apt/archives/systemd_*_arm64.deb \
      /var/cache/apt/archives/systemd-resolved_*_arm64.deb \
      /var/cache/apt/archives/systemd-timesyncd_*_arm64.deb || true
    dpkg --configure -a || true
    dpkg -i /var/cache/apt/archives/systemd-sysv_*_arm64.deb
    dpkg --configure -a
  ' || abort_install "failed to repair systemd package ordering"

ui_print "Andr0VPS: configuring SSH and core services"
BOOTSTRAP_PASS="\$(cat /tmp/andr0vps-root/var/lib/andr0vps/bootstrap-root-password 2>/dev/null || echo andr0vps)"
sed -i 's|^Subsystem sftp .*|Subsystem sftp /usr/lib/openssh/sftp-server|' /tmp/andr0vps-root/etc/ssh/sshd_config || true
grep -q '^PasswordAuthentication yes$' /tmp/andr0vps-root/etc/ssh/sshd_config || sed -i 's/^PasswordAuthentication no$/PasswordAuthentication yes/' /tmp/andr0vps-root/etc/ssh/sshd_config
grep -q '^PermitRootLogin yes$' /tmp/andr0vps-root/etc/ssh/sshd_config || sed -i 's/^PermitRootLogin prohibit-password$/PermitRootLogin yes/' /tmp/andr0vps-root/etc/ssh/sshd_config
chroot /tmp/andr0vps-root /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin BOOTSTRAP_PASS="\$BOOTSTRAP_PASS" /bin/sh -euxc '
  printf "root:%s\n" "\$BOOTSTRAP_PASS" | chpasswd
  ssh-keygen -A
  install -d -m 700 /root/.ssh
  install -d /var/log/journal /var/lib/andr0vps
  ln -snf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
  systemctl set-default multi-user.target
  systemctl enable ssh.service systemd-networkd.service systemd-resolved.service systemd-timesyncd.service
  systemctl enable andr0vps-firstboot.service || true
  touch /var/lib/andr0vps/debootstrap.second-stage.done
' || abort_install "failed to configure SSH or core services"
rm -f /tmp/andr0vps-root/usr/sbin/policy-rc.d
sync

DTBO_DEV="\$(find_block_device dtbo || true)"
[ -n "\$DTBO_DEV" ] || abort_install "failed to resolve dtbo partition"
DTB_DEV="\$(find_block_device dtb || true)"
if [ -n "\$DTB_DEV" ] && [ -f "\$TMPDIR/payload/dtb.img" ]; then
  ui_print "Andr0VPS: flashing dtb"
  dd if="\$TMPDIR/payload/dtb.img" of="\$DTB_DEV" bs=4M conv=fsync || abort_install "failed to flash dtb"
fi
ui_print "Andr0VPS: flashing dtbo"
dd if="\$TMPDIR/payload/dtbo.img" of="\$DTBO_DEV" bs=4M conv=fsync || abort_install "failed to flash dtbo"

VBMETA_DEV="\$(find_block_device vbmeta || true)"
[ -n "\$VBMETA_DEV" ] || abort_install "failed to resolve vbmeta partition"
ui_print "Andr0VPS: flashing vbmeta"
dd if="\$TMPDIR/payload/vbmeta.img" of="\$VBMETA_DEV" bs=1M conv=fsync || abort_install "failed to flash vbmeta"

BOOT_DEV="\$(find_block_device boot || true)"
[ -n "\$BOOT_DEV" ] || abort_install "failed to resolve boot partition"
ui_print "Andr0VPS: flashing boot image"
dd if="\$TMPDIR/payload/boot.img" of="\$BOOT_DEV" bs=4M conv=fsync || abort_install "failed to flash boot"

ui_print "Andr0VPS: unmounting userdata"
sync
umount /tmp/andr0vps-root/run 2>/dev/null || true
umount /tmp/andr0vps-root/dev 2>/dev/null || true
umount /tmp/andr0vps-root/sys 2>/dev/null || true
umount /tmp/andr0vps-root/proc 2>/dev/null || true
umount /tmp/andr0vps-root || abort_install "failed to unmount userdata"
sync

ui_print "Install complete"
ui_print "Rootfs: Debian ${DEBIAN_SUITE} on userdata"
ui_print "Boot base: ${BOOT_SOURCE}"
ui_print "SSH auth mode: ${auth_mode}"
ui_print "Default password: ${DEFAULT_PASSWORD}"
exit 0
EOF
chmod 755 "${stage_dir}/META-INF/com/google/android/update-binary"

rm -f "${ZIP_PATH}"
(
  cd "${stage_dir}"
  zip -qr "${ZIP_PATH}" .
)

log "Built ${ZIP_PATH}"
