#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
SKIP_REBOOT="${SKIP_REBOOT:-0}"
ROOTFS_TAR="${ROOTFS_TAR:-${PROJECT_ROOT}/build/beyond0lte-flashzip/rootfs-userdata.tar.gz}"
BOOT_IMG="${BOOT_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/boot-linux-beyond0lte.img}"
DTB_IMG="${DTB_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/dtb-beyond0lte.img}"
DTBO_IMG="${DTBO_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/dtbo-beyond0lte.img}"
VBMETA_IMG="${VBMETA_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/vbmeta-beyond0lte.img}"
REMOTE_ROOTFS="/tmp/rootfs-userdata.tar.gz"
REMOTE_BOOT="/tmp/boot-linux-beyond0lte.img"
REMOTE_DTB="/tmp/dtb.img"
REMOTE_DTBO="/tmp/dtbo.img"
REMOTE_VBMETA="/tmp/vbmeta.img"
REMOTE_SCRIPT="/tmp/andr0vps-direct-install.sh"

log() {
  printf '[install-direct-recovery] %s\n' "$*"
}

die() {
  printf '[install-direct-recovery] ERROR: %s\n' "$*" >&2
  exit 1
}

need_tool() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required tool: $1"
}

wait_for_recovery() {
  local state=""
  for _ in $(seq 1 180); do
    state="$(adb get-state 2>/dev/null || true)"
    if [[ "$state" == "recovery" || "$state" == "device" ]]; then
      printf '%s' "$state"
      return 0
    fi
    sleep 2
  done
  return 1
}

need_tool adb
[[ -f "$ROOTFS_TAR" ]] || die "Missing ${ROOTFS_TAR}"
[[ -f "$BOOT_IMG" ]] || die "Missing ${BOOT_IMG}"
[[ -f "$DTB_IMG" ]] || die "Missing ${DTB_IMG}"
[[ -f "$DTBO_IMG" ]] || die "Missing ${DTBO_IMG}"
[[ -f "$VBMETA_IMG" ]] || die "Missing ${VBMETA_IMG}"

log "Waiting for recovery over adb"
state="$(wait_for_recovery)" || die "Timed out waiting for recovery over adb"
log "adb state: ${state}"
adb devices -l | sed 's/^/[install-direct-recovery] /'

device="$(adb shell getprop ro.product.device 2>/dev/null | tr -d '\r' || true)"
build_product="$(adb shell getprop ro.build.product 2>/dev/null | tr -d '\r' || true)"
if [[ -n "$device" && "$device" != "beyond0lte" && "$build_product" != "beyond0lte" ]]; then
  die "Connected device reports ro.product.device=${device} ro.build.product=${build_product}"
fi

log "Pushing recovery payloads to /tmp"
adb push "$ROOTFS_TAR" "$REMOTE_ROOTFS"
adb push "$BOOT_IMG" "$REMOTE_BOOT"
adb push "$DTB_IMG" "$REMOTE_DTB"
adb push "$DTBO_IMG" "$REMOTE_DTBO"
adb push "$VBMETA_IMG" "$REMOTE_VBMETA"

installer_tmp="$(mktemp)"
cat >"$installer_tmp" <<'EOF'
#!/sbin/sh
set -eu

USERDATA_DEV="/dev/block/platform/13d60000.ufs/by-name/userdata"
DTB_DEV="/dev/block/platform/13d60000.ufs/by-name/dtb"
DTBO_DEV="/dev/block/platform/13d60000.ufs/by-name/dtbo"
VBMETA_DEV="/dev/block/platform/13d60000.ufs/by-name/vbmeta"
BOOT_DEV="/dev/block/platform/13d60000.ufs/by-name/boot"
ROOTFS_TAR="/tmp/rootfs-userdata.tar.gz"
BOOT_IMG="/tmp/boot-linux-beyond0lte.img"
DTB_IMG="/tmp/dtb.img"
DTBO_IMG="/tmp/dtbo.img"
VBMETA_IMG="/tmp/vbmeta.img"

phase() {
  echo "[andr0vps-direct] $*"
}

for path in "$USERDATA_DEV" "$DTB_DEV" "$DTBO_DEV" "$VBMETA_DEV" "$BOOT_DEV" "$ROOTFS_TAR" "$BOOT_IMG" "$DTB_IMG" "$DTBO_IMG" "$VBMETA_IMG"; do
  [ -e "$path" ] || {
    phase "missing required path: $path"
    exit 1
  }
done

phase "unmounting userdata mounts"
umount /sdcard 2>/dev/null || true
umount /data/run 2>/dev/null || true
umount /data/dev 2>/dev/null || true
umount /data 2>/dev/null || true

phase "resetting userdata"
mkdir -p /data
if /sbin/mke2fs -F -F -t ext4 -b 4096 -m 0 -L andr0vps-root "$USERDATA_DEV"; then
  /sbin/e2fsck -fy "$USERDATA_DEV" || true
  mount -t ext4 "$USERDATA_DEV" /data
else
  phase "mke2fs reported userdata busy; reusing ext4 filesystem and wiping contents instead"
  mount -t ext4 "$USERDATA_DEV" /data 2>/dev/null || true
  grep -qs " /data " /proc/mounts || {
    phase "failed to mount userdata after mke2fs fallback"
    exit 1
  }
  find /data -mindepth 1 -maxdepth 1 ! -name lost+found -exec rm -rf {} +
  sync
fi

phase "extracting rootfs"
tar -xzf "$ROOTFS_TAR" -C /data

phase "cleaning macOS metadata"
find /data -name '._*' -type f -delete

phase "normalizing ownership"
find /data -xdev -type d -exec chown 0:0 {} +
find /data -xdev -type f -exec chown 0:0 {} +
chmod 700 /data/root || true
chmod 700 /data/root/.ssh 2>/dev/null || true
chmod 600 /data/root/.ssh/authorized_keys 2>/dev/null || true

[ -x /data/debootstrap/debootstrap ] || {
  phase "rootfs verification failed: /data/debootstrap/debootstrap missing"
  exit 1
}
[ -f /data/opt/andr0vps/scripts/firstboot.sh ] || {
  phase "rootfs verification failed: Andr0VPS overlay missing"
  exit 1
}

phase "preparing chroot mounts"
mkdir -p /data/proc /data/sys /data/dev /data/run /data/usr/sbin /data/var/log /data/var/lib/andr0vps
grep -qs " /data/proc " /proc/mounts || mount -t proc proc /data/proc
grep -qs " /data/sys " /proc/mounts || mount -t sysfs sysfs /data/sys
grep -qs " /data/dev " /proc/mounts || mount --bind /dev /data/dev
grep -qs " /data/run " /proc/mounts || mount -t tmpfs tmpfs /data/run
printf '#!/bin/sh\nexit 101\n' >/data/usr/sbin/policy-rc.d
chmod 755 /data/usr/sbin/policy-rc.d

phase "running Debian second stage"
if ! chroot /data /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
  /debootstrap/debootstrap --second-stage
then
  phase "debootstrap second stage exited non-zero; continuing with explicit package checks"
fi

phase "completing Debian package configuration"
[ -d /data/usr/local ] || mkdir -p /data/usr/local
if [ ! -f /data/etc/shells ]; then
  cat >/data/etc/shells <<'SHELLS'
/bin/sh
/bin/bash
/usr/bin/bash
SHELLS
fi
chroot /data /usr/bin/env -i HOME=/root TERM=linux PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
  /bin/sh -euxc '
    dpkg --configure -a || true
    PKG_DEBS="$(find /var/cache/apt/archives -maxdepth 1 -type f -name "*.deb" ! -name "dpkg_*" | sort | tr "\n" " ")"
    if [ -n "$PKG_DEBS" ]; then
      dpkg -i $PKG_DEBS || true
    fi
    SYSTEMD_BASE_DEBS="$(find /var/cache/apt/archives -maxdepth 1 -type f \( -name "systemd_[0-9]*_arm64.deb" -o -name "systemd-resolved_*_arm64.deb" -o -name "systemd-timesyncd_*_arm64.deb" \) | sort | tr "\n" " ")"
    if [ -n "$SYSTEMD_BASE_DEBS" ]; then
      dpkg -i $SYSTEMD_BASE_DEBS || true
    fi
    SYSTEMD_SYSV_DEB="$(find /var/cache/apt/archives -maxdepth 1 -type f -name "systemd-sysv_*_arm64.deb" | head -n1 || true)"
    if [ -n "$SYSTEMD_SYSV_DEB" ]; then
      dpkg -i "$SYSTEMD_SYSV_DEB" || true
    fi
    if command -v apt-get >/dev/null 2>&1; then
      apt-get -o Dpkg::Use-Pty=0 -o APT::Immediate-Configure=0 -y --no-download -f install || true
    fi
    dpkg --configure -a || true
    test -x /lib/systemd/systemd
    test -x /usr/sbin/sshd
    ln -sf /lib/systemd/systemd /sbin/init
  '

[ -x /data/usr/bin/systemctl ] || {
  phase "systemctl missing after Debian second stage"
  exit 1
}
[ -x /data/usr/sbin/sshd ] || {
  phase "sshd missing after Debian second stage"
  exit 1
}
phase "configuring SSH and core services"
BOOTSTRAP_PASS="$(cat /data/var/lib/andr0vps/bootstrap-root-password 2>/dev/null || echo andr0vps)"
sed -i 's|^Subsystem sftp .*|Subsystem sftp /usr/lib/openssh/sftp-server|' /data/etc/ssh/sshd_config || true
grep -q '^PasswordAuthentication yes$' /data/etc/ssh/sshd_config || sed -i 's/^PasswordAuthentication no$/PasswordAuthentication yes/' /data/etc/ssh/sshd_config
grep -q '^PermitRootLogin yes$' /data/etc/ssh/sshd_config || sed -i 's/^PermitRootLogin prohibit-password$/PermitRootLogin yes/' /data/etc/ssh/sshd_config
chroot /data /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin BOOTSTRAP_PASS="$BOOTSTRAP_PASS" /bin/sh -euxc '
  printf "root:%s\n" "$BOOTSTRAP_PASS" | chpasswd
  ssh-keygen -A
  install -d -m 700 /root/.ssh
  install -d /var/log/journal /var/lib/andr0vps
  ln -snf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
  systemctl set-default multi-user.target
  systemctl enable ssh.service systemd-networkd.service || true
  systemctl enable systemd-resolved.service || true
  systemctl enable systemd-timesyncd.service || true
  systemctl enable andr0vps-firstboot.service || true
  touch /var/lib/andr0vps/debootstrap.second-stage.done
'
rm -f /data/usr/sbin/policy-rc.d

if [ -x /data/usr/bin/docker ]; then
  phase "docker binary present in initial rootfs"
else
  phase "docker not present in initial rootfs; container install deferred until after first boot"
fi

phase "flashing dtb"
dd if="$DTB_IMG" of="$DTB_DEV" bs=4M conv=fsync

phase "flashing dtbo"
dd if="$DTBO_IMG" of="$DTBO_DEV" bs=4M conv=fsync

phase "flashing vbmeta"
dd if="$VBMETA_IMG" of="$VBMETA_DEV" bs=1M conv=fsync

phase "flashing boot"
dd if="$BOOT_IMG" of="$BOOT_DEV" bs=4M conv=fsync

phase "syncing and unmounting userdata"
sync
umount /data/run 2>/dev/null || true
umount /data/dev 2>/dev/null || true
umount /data/sys 2>/dev/null || true
umount /data/proc 2>/dev/null || true
umount /data || true
sync

phase "direct recovery install complete"
EOF
chmod 755 "$installer_tmp"

log "Uploading recovery installer script"
adb push "$installer_tmp" "$REMOTE_SCRIPT" >/dev/null
rm -f "$installer_tmp"

log "Executing direct install in recovery"
adb shell sh "$REMOTE_SCRIPT"

if [[ "${SKIP_REBOOT}" == "1" ]]; then
  log "SKIP_REBOOT=1 set; leaving device in recovery for verification"
else
  log "Rebooting into system"
  adb reboot
fi
