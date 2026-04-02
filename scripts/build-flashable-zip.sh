#!/usr/bin/env bash
set -euo pipefail

export COPYFILE_DISABLE=1
export COPY_EXTENDED_ATTRIBUTES_DISABLE=1

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BUILD_ROOT="${PROJECT_ROOT}/build/beyond0lte-flashzip"
CACHE_DIR="${BUILD_ROOT}/cache"
STAGE_DIR="${BUILD_ROOT}/stage"
ROOTFS_DIR="${BUILD_ROOT}/rootfs"
INITRAMFS_DIR="${BUILD_ROOT}/initramfs"
ZIP_STAGE="${BUILD_ROOT}/zip"
OUT_ZIP="${PROJECT_ROOT}/build/Andr0VPS-beyond0lte-recovery.zip"
OUT_BOOT="${BUILD_ROOT}/boot-linux-beyond0lte.img"
OUT_ROOTFS_TAR="${BUILD_ROOT}/rootfs-userdata.tar.gz"
ROOTFS_CACHE_KEY_FILE="${CACHE_DIR}/rootfs-cache-key.txt"

DEBIAN_SUITE="${DEBIAN_SUITE:-bookworm}"
DEBIAN_MIRROR="${DEBIAN_MIRROR:-https://deb.debian.org/debian}"
PACKAGE_MANIFEST="${PACKAGE_MANIFEST:-${PROJECT_ROOT}/rootfs/packages/debian-bookworm-packages.txt}"
FORCE_ROOTFS_REBUILD="${FORCE_ROOTFS_REBUILD:-0}"

DEBOOTSTRAP_REPO_URL="${DEBOOTSTRAP_REPO_URL:-https://salsa.debian.org/installer-team/debootstrap.git}"
DEBOOTSTRAP_SRC="${CACHE_DIR}/debootstrap-src"
DEBOOTSTRAP_WORK="${CACHE_DIR}/debootstrap-unpriv"
DEBOOTSTRAP_FAKEBIN="${CACHE_DIR}/debootstrap-fakebin"
BUSYBOX_EXTRACT_DIR="${STAGE_DIR}/busybox-static"
BUSYBOX_STATIC_BIN="${STAGE_DIR}/busybox-static/bin/busybox"
INIT_WRAPPER_SRC_DIR="${PROJECT_ROOT}/tools/init-wrapper"
INIT_WRAPPER_BIN="${STAGE_DIR}/andr0vps-init-wrapper"

TWRP_REPO_URL="${TWRP_REPO_URL:-https://github.com/ExtremeXT/android_device_samsung_exynos9820.git}"
TWRP_TREE_DIR="${CACHE_DIR}/android_device_samsung_exynos9820"
MKBOOTIMG_URL="${MKBOOTIMG_URL:-https://android.googlesource.com/platform/system/tools/mkbootimg/+/refs/tags/android-12.0.0_r1/mkbootimg.py?format=TEXT}"
VBMETA_URL="${VBMETA_URL:-https://downloads.corsicanu.ro/samsung/vbmeta-27.10.2020/vbmeta.img}"
VBMETA_CACHE="${CACHE_DIR}/vbmeta-corsicanu-20201027.img"
LINEAGE_ROM_ZIP="${LINEAGE_ROM_ZIP:-/Users/kefrulz/.Trash/lineage-23.2-20260328-nightly-beyond0lte-signed.zip}"
LINEAGE_PARTITIONS_ZIP="${LINEAGE_PARTITIONS_ZIP:-/Users/kefrulz/Downloads/other partitions.zip}"
LINEAGE_REF_DIR="${BUILD_ROOT}/lineage-ref"
LINEAGE_EXTRACT_DIR="${LINEAGE_REF_DIR}/extracted"
LINEAGE_RAMDISK_DIR="${STAGE_DIR}/lineage-ramdisk-root"
OUT_DTB="${BUILD_ROOT}/dtb-beyond0lte.img"
OUT_DTBO="${BUILD_ROOT}/dtbo-beyond0lte.img"
OUT_VBMETA="${BUILD_ROOT}/vbmeta-beyond0lte.img"
STOCK_BOOT_TAIL="${BUILD_ROOT}/stock-boot-tail.bin"

DEFAULT_PASSWORD="${DEFAULT_PASSWORD:-andr0vps}"
AUTHORIZED_KEYS_FILE="${AUTHORIZED_KEYS_FILE:-${PROJECT_ROOT}/packaging/flashing-assets/authorized_keys}"
WIFI_SSID="${WIFI_SSID:-}"
WIFI_PSK="${WIFI_PSK:-}"
HOSTNAME_VALUE="${HOSTNAME_VALUE:-andr0vps}"
BOOT_DEBUG="${BOOT_DEBUG:-0}"
PHONE_LOGS="${PHONE_LOGS:-1}"
BOOT_ONLY="${BOOT_ONLY:-0}"

SELECTED_KERNEL_IMAGE=""
SELECTED_RAMDISK_IMAGE=""
SELECTED_DTB_IMAGE=""
SELECTED_DTBO_IMAGE=""
SELECTED_BOOT_CMDLINE=""
SELECTED_BOOT_SOURCE=""

log() {
  printf '[build-flashable-zip] %s\n' "$*"
}

die() {
  printf '[build-flashable-zip] ERROR: %s\n' "$*" >&2
  exit 1
}

need_tool() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required tool: $1"
}

find_zig() {
  local candidate=""
  if command -v zig >/dev/null 2>&1; then
    command -v zig
    return 0
  fi

  for candidate in /opt/homebrew/bin/zig /usr/local/bin/zig; do
    if [[ -x "${candidate}" ]]; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done

  return 1
}

resolve_authorized_key_file() {
  if [[ -f "${AUTHORIZED_KEYS_FILE}" ]]; then
    printf '%s\n' "${AUTHORIZED_KEYS_FILE}"
    return 0
  fi

  find "${HOME}/.ssh" -maxdepth 1 -type f -name '*.pub' 2>/dev/null | head -n1 || true
}

write_auth_mode_marker_for_current_config() {
  local key_file
  key_file="$(resolve_authorized_key_file)"
  if [[ -n "${key_file}" && -f "${key_file}" ]]; then
    printf 'keys\n' >"${BUILD_ROOT}/auth-mode"
  else
    printf 'password\n' >"${BUILD_ROOT}/auth-mode"
  fi
}

compute_rootfs_cache_key() {
  local key_file
  key_file="$(resolve_authorized_key_file)"

  python3 - <<'PY' \
    "${PROJECT_ROOT}" \
    "${DEBIAN_SUITE}" \
    "${DEBIAN_MIRROR}" \
    "${PACKAGE_MANIFEST}" \
    "${HOSTNAME_VALUE}" \
    "${WIFI_SSID}" \
    "${WIFI_PSK}" \
    "${DEFAULT_PASSWORD}" \
    "${key_file}"
from pathlib import Path
import hashlib
import sys

project_root = Path(sys.argv[1])
suite = sys.argv[2]
mirror = sys.argv[3]
package_manifest = Path(sys.argv[4])
hostname = sys.argv[5]
wifi_ssid = sys.argv[6]
wifi_psk = sys.argv[7]
default_password = sys.argv[8]
key_file = sys.argv[9]

runtime_paths = [
    "rootfs",
    "scripts/build-flashable-zip.sh",
    "scripts/collect-logs.sh",
    "scripts/enable-ssh.sh",
    "scripts/firstboot.sh",
    "scripts/healthcheck.sh",
    "scripts/install-container-runtime.sh",
    "scripts/install-portainer-or-cockpit.sh",
    "tools/init-wrapper",
]

sha = hashlib.sha256()

def add_bytes(label: str, payload: bytes) -> None:
    sha.update(label.encode("utf-8", "replace"))
    sha.update(b"\0")
    sha.update(payload)
    sha.update(b"\0")

add_bytes("suite", suite.encode())
add_bytes("mirror", mirror.encode())
add_bytes("hostname", hostname.encode())
add_bytes("wifi_ssid", wifi_ssid.encode())
add_bytes("wifi_psk", wifi_psk.encode())
add_bytes("package_manifest", package_manifest.read_bytes())

if key_file:
    path = Path(key_file)
    if path.is_file():
      add_bytes("authorized_keys", path.read_bytes())
    else:
      add_bytes("default_password", default_password.encode())
else:
    add_bytes("default_password", default_password.encode())

for rel in runtime_paths:
    path = project_root / rel
    if not path.exists():
        continue
    if path.is_file():
        add_bytes(rel, path.read_bytes())
        continue
    for file_path in sorted(p for p in path.rglob("*") if p.is_file()):
        if "/build/" in file_path.as_posix():
            continue
        if file_path.name == ".DS_Store" or file_path.name.startswith("._"):
            continue
        add_bytes(str(file_path.relative_to(project_root)), file_path.read_bytes())

print(sha.hexdigest())
PY
}

rootfs_cache_is_valid() {
  local current_key cached_key
  [[ "${FORCE_ROOTFS_REBUILD}" != "1" ]] || return 1
  [[ -f "${OUT_ROOTFS_TAR}" ]] || return 1
  [[ -x "${BUSYBOX_STATIC_BIN}" ]] || return 1
  [[ -f "${ROOTFS_CACHE_KEY_FILE}" ]] || return 1

  current_key="$(compute_rootfs_cache_key)"
  cached_key="$(tr -d '\r\n' < "${ROOTFS_CACHE_KEY_FILE}")"
  [[ -n "${cached_key}" && "${cached_key}" == "${current_key}" ]]
}

download_if_missing() {
  local url="$1"
  local out="$2"
  mkdir -p "$(dirname "$out")"
  if [[ ! -f "$out" ]]; then
    log "Downloading $(basename "$out")"
    curl -L --fail --max-time 300 -o "$out" "$url"
  fi
}

download_base64_text_if_missing() {
  local url="$1"
  local out="$2"
  mkdir -p "$(dirname "$out")"
  if [[ ! -f "$out" ]]; then
    log "Downloading $(basename "$out")"
    curl -L --fail --max-time 300 "$url" | openssl base64 -A -d -out "$out"
    chmod 755 "$out"
  fi
}

download_repo_if_missing() {
  local url="$1"
  local out="$2"
  if [[ ! -d "$out/.git" ]]; then
    log "Cloning $(basename "$out")"
    git clone --depth 1 "$url" "$out"
  else
    log "Using cached repository $(basename "$out")"
  fi
}

extract_lineage_reference() {
  local src=""
  rm -rf "${LINEAGE_REF_DIR}"
  mkdir -p "${LINEAGE_REF_DIR}" "${LINEAGE_EXTRACT_DIR}"

  if [[ -f "${LINEAGE_PARTITIONS_ZIP}" ]]; then
    src="${LINEAGE_PARTITIONS_ZIP}"
  elif [[ -f "${LINEAGE_ROM_ZIP}" ]]; then
    src="${LINEAGE_ROM_ZIP}"
  else
    return 1
  fi

  log "Using Lineage reference images from ${src}"
  unzip -oj "$src" boot.img dtb.img dtbo.img vbmeta.img recovery.img -d "${LINEAGE_REF_DIR}" >/dev/null || true
  printf '%s\n' "$src" >"${LINEAGE_REF_DIR}/source.txt"
}

extract_android_boot_parts() {
  local boot_img="$1"
  local out_kernel="$2"
  local out_ramdisk="$3"
  local out_cmdline="$4"

  python3 - <<'PY' "$boot_img" "$out_kernel" "$out_ramdisk" "$out_cmdline"
import math
import struct
import sys

boot_img, out_kernel, out_ramdisk, out_cmdline = sys.argv[1:5]
with open(boot_img, 'rb') as f:
    header = f.read(2048)
    if header[:8] != b'ANDROID!':
        raise SystemExit(f'unsupported boot image header in {boot_img}')
    kernel_size = struct.unpack_from('<I', header, 8)[0]
    ramdisk_size = struct.unpack_from('<I', header, 16)[0]
    page_size = struct.unpack_from('<I', header, 36)[0]
    cmdline = (header[64:64 + 512] + header[1536:1536 + 1024]).split(b'\0', 1)[0].decode('ascii', 'ignore').strip()

    def align(value, size):
        return int(math.ceil(value / size) * size)

    offset = page_size
    f.seek(offset)
    kernel = f.read(kernel_size)
    offset += align(kernel_size, page_size)
    f.seek(offset)
    ramdisk = f.read(ramdisk_size)

with open(out_kernel, 'wb') as f:
    f.write(kernel)
with open(out_ramdisk, 'wb') as f:
    f.write(ramdisk)
with open(out_cmdline, 'w', encoding='utf-8') as f:
    f.write(cmdline)
PY
}

extract_boot_tail_if_present() {
  local boot_img="$1"
  local out_tail="$2"

  python3 - <<'PY' "$boot_img" "$out_tail"
import math
import struct
import sys
from pathlib import Path

boot_img, out_tail = map(Path, sys.argv[1:3])
with boot_img.open('rb') as f:
    header = f.read(4096)
    if header[:8] != b'ANDROID!':
        raise SystemExit(f'unsupported boot image header in {boot_img}')
    kernel_size = struct.unpack_from('<I', header, 8)[0]
    ramdisk_size = struct.unpack_from('<I', header, 16)[0]
    second_size = struct.unpack_from('<I', header, 24)[0]
    page_size = struct.unpack_from('<I', header, 36)[0]
    header_version = struct.unpack_from('<I', header, 40)[0]
    header_size = struct.unpack_from('<I', header, 1644)[0] if header_version >= 1 else page_size

def align(value, size):
    return int(math.ceil(value / size) * size)

offset = align(header_size, page_size) + align(kernel_size, page_size) + align(ramdisk_size, page_size) + align(second_size, page_size)
data = boot_img.read_bytes()
tail = data[offset:]
out_tail.write_bytes(tail)
PY
}

select_boot_reference() {
  local stock_cmdline=""
  local extra_cmdline="androidboot.selinux=permissive enforcing=0"
  extract_lineage_reference || die "Lineage reference images are required for the current beyond0lte boot flow"
  [[ -f "${LINEAGE_REF_DIR}/boot.img" ]] || die "Missing Lineage boot.img in ${LINEAGE_REF_DIR}"

  extract_android_boot_parts \
    "${LINEAGE_REF_DIR}/boot.img" \
    "${LINEAGE_EXTRACT_DIR}/kernel" \
    "${LINEAGE_EXTRACT_DIR}/ramdisk" \
    "${LINEAGE_EXTRACT_DIR}/cmdline.txt"

  SELECTED_KERNEL_IMAGE="${LINEAGE_EXTRACT_DIR}/kernel"
  SELECTED_RAMDISK_IMAGE="${LINEAGE_EXTRACT_DIR}/ramdisk"
  SELECTED_DTB_IMAGE="${LINEAGE_REF_DIR}/dtb.img"
  SELECTED_DTBO_IMAGE="${LINEAGE_REF_DIR}/dtbo.img"
  stock_cmdline="$(tr -d '\r' < "${LINEAGE_EXTRACT_DIR}/cmdline.txt" | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//')"
  if [[ -z "${stock_cmdline}" ]]; then
    stock_cmdline="androidboot.super_partition=system"
  fi
  if [[ "${PHONE_LOGS}" == "1" ]]; then
    extra_cmdline="${extra_cmdline} androidboot.first_stage_console=1 printk.devkmsg=on ignore_loglevel loglevel=7"
  fi
  if [[ "${BOOT_DEBUG}" == "1" ]]; then
    extra_cmdline="${extra_cmdline} printk.time=1 no_console_suspend"
    SELECTED_BOOT_SOURCE="lineage-kernel-stock-cmdline+first-stage-handoff+debug"
  else
    SELECTED_BOOT_SOURCE="lineage-kernel-stock-cmdline+first-stage-handoff"
  fi
  SELECTED_BOOT_CMDLINE="${stock_cmdline} ${extra_cmdline}"

  [[ -f "${SELECTED_KERNEL_IMAGE}" ]] || die "Selected kernel image is missing: ${SELECTED_KERNEL_IMAGE}"
  [[ -f "${SELECTED_RAMDISK_IMAGE}" ]] || die "Selected ramdisk image is missing: ${SELECTED_RAMDISK_IMAGE}"
  [[ -f "${SELECTED_DTBO_IMAGE}" ]] || die "Selected dtbo image is missing: ${SELECTED_DTBO_IMAGE}"
  extract_boot_tail_if_present "${LINEAGE_REF_DIR}/boot.img" "${STOCK_BOOT_TAIL}"
  cp "${SELECTED_DTBO_IMAGE}" "${OUT_DTBO}"
  cp "${VBMETA_CACHE}" "${OUT_VBMETA}"
  if [[ -n "${SELECTED_DTB_IMAGE}" ]]; then
    [[ -f "${SELECTED_DTB_IMAGE}" ]] || die "Selected dtb image is missing: ${SELECTED_DTB_IMAGE}"
    cp "${SELECTED_DTB_IMAGE}" "${OUT_DTB}"
  else
    rm -f "${OUT_DTB}"
  fi
}

prepare_debootstrap_runner() {
  log "Preparing unprivileged debootstrap helper"
  rm -rf "${DEBOOTSTRAP_WORK}" "${DEBOOTSTRAP_FAKEBIN}"
  cp -R "${DEBOOTSTRAP_SRC}" "${DEBOOTSTRAP_WORK}"
  mkdir -p "${DEBOOTSTRAP_FAKEBIN}"

  python3 - <<'PY' "${DEBOOTSTRAP_WORK}/debootstrap" "${DEBOOTSTRAP_WORK}/functions"
from pathlib import Path
import sys

debootstrap_path = Path(sys.argv[1])
functions_path = Path(sys.argv[2])

boot = debootstrap_path.read_text()
old = """if am_doing_phase first_stage second_stage; then
\tif in_path id && [ "$(id -u)" -ne 0 ]; then
\t\terror 1 NEEDROOT "debootstrap can only run as root"
\tfi
"""
new = """if am_doing_phase first_stage second_stage; then
\tif in_path id && [ "$(id -u)" -ne 0 ] && [ "${DEBOOTSTRAP_UNPRIVILEGED-}" != "1" ]; then
\t\terror 1 NEEDROOT "debootstrap can only run as root"
\tfi
"""
if old not in boot:
    raise SystemExit("debootstrap root-check patch pattern not found")
debootstrap_path.write_text(boot.replace(old, new, 1))

functions = functions_path.read_text()
old2 = """if [ ! -e "$device" ]; then
\t\tmknod -m "$mode" "$device" "$type" "$major" "$minor"
\tfi
"""
new2 = """if [ ! -e "$device" ]; then
\t\tmknod -m "$mode" "$device" "$type" "$major" "$minor" 2>/dev/null || : > "$device"
\tfi
"""
if old2 not in functions:
    raise SystemExit("debootstrap mknod patch pattern not found")
functions_path.write_text(functions.replace(old2, new2, 1))
PY

  cat >"${DEBOOTSTRAP_FAKEBIN}/chown" <<'EOF'
#!/bin/sh
/usr/sbin/chown "$@" 2>/dev/null || /usr/bin/chown "$@" 2>/dev/null || true
EOF
  chmod 755 "${DEBOOTSTRAP_FAKEBIN}/chown"
}

read_package_manifest_csv() {
  [[ -f "${PACKAGE_MANIFEST}" ]] || die "Missing package manifest ${PACKAGE_MANIFEST}"
  awk '
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    {
      gsub(/[[:space:]]+$/, "", $0)
      if (seen) {
        printf ","
      }
      printf "%s", $0
      seen=1
    }
    END {
      if (!seen) {
        exit 1
      }
    }
  ' "${PACKAGE_MANIFEST}"
}

bootstrap_debian_rootfs() {
  local include_csv
  include_csv="$(read_package_manifest_csv)"

  log "Bootstrapping Debian ${DEBIAN_SUITE} arm64 rootfs"
  rm -rf "${ROOTFS_DIR}"
  mkdir -p "${ROOTFS_DIR}"

  PATH="${DEBOOTSTRAP_FAKEBIN}:$PATH" \
    DEBOOTSTRAP_UNPRIVILEGED=1 \
    DEBOOTSTRAP_DIR="${DEBOOTSTRAP_WORK}" \
    "${DEBOOTSTRAP_WORK}/debootstrap" \
      --foreign \
      --no-check-sig \
      --arch=arm64 \
      --variant=minbase \
      --merged-usr \
      --components=main \
      --include="${include_csv}" \
      "${DEBIAN_SUITE}" \
      "${ROOTFS_DIR}" \
      "${DEBIAN_MIRROR}"
}

extract_deb_payload() {
  local deb_file="$1"
  local dest_dir="$2"
  local tmp_dir

  tmp_dir="$(mktemp -d)"
  bsdtar -xf "${deb_file}" -C "${tmp_dir}"
  local data_archive
  data_archive="$(find "${tmp_dir}" -maxdepth 1 -type f -name 'data.tar.*' | head -n1)"
  [[ -n "${data_archive}" ]] || die "Unable to locate data archive inside ${deb_file}"
  mkdir -p "${dest_dir}"
  bsdtar -xf "${data_archive}" -C "${dest_dir}"
  rm -rf "${tmp_dir}"
}

extract_busybox_static() {
  local deb_file=""

  deb_file="$(find "${ROOTFS_DIR}/var/cache/apt/archives" -type f -name 'busybox-static_*_arm64.deb' 2>/dev/null | head -n1 || true)"
  if [[ -z "${deb_file}" ]]; then
    deb_file="$(find "${ROOTFS_DIR}/var/cache/apt/archives/partial" -type f -name 'busybox-static_*_arm64.deb' 2>/dev/null | head -n1 || true)"
  fi
  [[ -n "${deb_file}" ]] || die "Unable to find downloaded busybox-static package in Debian cache"

  rm -rf "${BUSYBOX_EXTRACT_DIR}"
  mkdir -p "${BUSYBOX_EXTRACT_DIR}"
  extract_deb_payload "${deb_file}" "${BUSYBOX_EXTRACT_DIR}"
  [[ -x "${BUSYBOX_STATIC_BIN}" ]] || die "busybox-static did not extract a usable binary"
}

build_init_wrapper_binary() {
  local zig_bin=""
  [[ -d "${INIT_WRAPPER_SRC_DIR}" ]] || die "Missing init wrapper sources in ${INIT_WRAPPER_SRC_DIR}"
  log "Building static Linux arm64 init wrapper"
  if [[ -f "${INIT_WRAPPER_SRC_DIR}/main.c" ]]; then
    zig_bin="$(find_zig || true)"
    [[ -n "${zig_bin}" ]] || die "Missing required tool: zig (needed to build ${INIT_WRAPPER_SRC_DIR}/main.c)"
    (
      cd "${INIT_WRAPPER_SRC_DIR}"
      "${zig_bin}" cc -target aarch64-linux-musl -static -Oz -s \
        -std=c11 -D_GNU_SOURCE \
        -ffunction-sections -fdata-sections \
        -fno-asynchronous-unwind-tables -fno-stack-protector -fno-unwind-tables -fomit-frame-pointer \
        -Wl,--build-id=none -Wl,--gc-sections \
        -o "${INIT_WRAPPER_BIN}" main.c
    )
  elif [[ -f "${INIT_WRAPPER_SRC_DIR}/main.go" ]]; then
    mkdir -p "${CACHE_DIR}/go-build"
    (
      cd "${INIT_WRAPPER_SRC_DIR}"
      GO111MODULE=off GOCACHE="${CACHE_DIR}/go-build" CGO_ENABLED=0 GOOS=linux GOARCH=arm64 \
        go build -trimpath -ldflags='-s -w' -o "${INIT_WRAPPER_BIN}" .
    )
  else
    die "Missing init wrapper sources in ${INIT_WRAPPER_SRC_DIR} (expected main.c or main.go)"
  fi
  [[ -x "${INIT_WRAPPER_BIN}" ]] || die "Failed to build init wrapper binary"
}

embed_authorized_keys_or_password() {
  local rootfs="$1"
  local key_file=""
  mkdir -p "${rootfs}/root/.ssh"
  chmod 700 "${rootfs}/root/.ssh"

  key_file="$(resolve_authorized_key_file)"

  if [[ -n "${key_file}" && -f "${key_file}" ]]; then
    install -m 600 "${key_file}" "${rootfs}/root/.ssh/authorized_keys"
    log "Embedded SSH public key from ${key_file}"
  else
    printf '%s\n' "${DEFAULT_PASSWORD}" >"${rootfs}/var/lib/andr0vps/bootstrap-root-password"
    log "No SSH public key found; using default root password '${DEFAULT_PASSWORD}'"
  fi
  write_auth_mode_marker_for_current_config
}

install_repo_overlay() {
  log "Installing Andr0VPS overlay into Debian rootfs"
  "${PROJECT_ROOT}/scripts/bootstrap-rootfs.sh" --emit-tar >/dev/null
  tar -xzf "${PROJECT_ROOT}/build/rootfs-overlay.tar.gz" -C "${ROOTFS_DIR}"
}

write_rootfs_files() {
  local rootfs="$1"

  mkdir -p \
    "${rootfs}/etc/docker" \
    "${rootfs}/etc/wpa_supplicant" \
    "${rootfs}/etc/systemd/network" \
    "${rootfs}/opt/andr0vps" \
    "${rootfs}/var/lib/andr0vps" \
    "${rootfs}/var/log/journal"

  cat >"${rootfs}/etc/fstab" <<'EOF'
LABEL=andr0vps-root / ext4 defaults,noatime,errors=remount-ro 0 1
tmpfs /tmp tmpfs nosuid,nodev,size=256M 0 0
tmpfs /var/tmp tmpfs nosuid,nodev,size=128M 0 0
EOF

  cat >"${rootfs}/etc/hosts" <<EOF
127.0.0.1 localhost
127.0.1.1 ${HOSTNAME_VALUE}
::1 localhost ip6-localhost ip6-loopback
EOF

  cat >"${rootfs}/etc/resolv.conf" <<'EOF'
nameserver 1.1.1.1
nameserver 8.8.8.8
EOF

  cat >"${rootfs}/etc/docker/daemon.json" <<'EOF'
{
  "storage-driver": "overlay2",
  "iptables": false,
  "ip6tables": false,
  "ip-forward": false,
  "bridge": "none",
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  },
  "exec-opts": [
    "native.cgroupdriver=systemd"
  ]
}
EOF

  cat >"${rootfs}/etc/motd" <<EOF
Andr0VPS on Samsung Galaxy S10e beyond0lte

Base userspace:
- Debian ${DEBIAN_SUITE} arm64
- systemd
- Lineage-derived kernel/dtb/dtbo

Container mode on stock Lineage kernel:
- Docker is preseeded
- bridge mode is disabled by default
- use host networking until a custom kernel adds CONFIG_BRIDGE and related options

Boot chain:
- Linux rootfs lives on the userdata partition
- boot, dtb, dtbo, and vbmeta stay in Samsung's normal partitions
- Lineage recovery remains the preferred recovery/install path
EOF

  printf '%s\n' "${HOSTNAME_VALUE}" >"${rootfs}/etc/hostname"
  printf 'debian-%s-arm64\n' "${DEBIAN_SUITE}" >"${rootfs}/etc/andr0vps-release"
  printf 'lineage-kernel\n' >"${rootfs}/etc/andr0vps-boot-base"

  if [[ -n "${WIFI_SSID}" && -n "${WIFI_PSK}" ]]; then
    cat >"${rootfs}/etc/wpa_supplicant/wpa_supplicant-wlan0.conf" <<EOF
ctrl_interface=/run/wpa_supplicant
update_config=0

network={
    ssid="${WIFI_SSID}"
    psk="${WIFI_PSK}"
    key_mgmt=WPA-PSK
}
EOF
  fi
}

write_linux_handoff_files() {
  local rootfs="$1"
  local busybox_bin="$2"
  local init_wrapper_bin="$3"

  mkdir -p "${rootfs}/usr/bin" "${rootfs}/usr/sbin"
  install -m 755 "${busybox_bin}" "${rootfs}/usr/bin/busybox"
  ln -snf /lib/systemd/systemd "${rootfs}/usr/sbin/init"
  install -m 755 "${init_wrapper_bin}" "${rootfs}/usr/bin/init"
}

prepare_lineage_first_stage_handoff_ramdisk() {
  local out_ramdisk_gz="$1"
  local base_ramdisk_gz="$2"
  local _busybox_bin="$3"
  local init_wrapper_bin="$4"

  log "Preparing Lineage first-stage handoff ramdisk"
  rm -rf "${LINEAGE_RAMDISK_DIR}"
  mkdir -p "${LINEAGE_RAMDISK_DIR}" "${LINEAGE_RAMDISK_DIR}/bin" "${LINEAGE_RAMDISK_DIR}/system/etc"

  python3 - <<'PY' "${base_ramdisk_gz}" "${LINEAGE_RAMDISK_DIR}/base-ramdisk.cpio"
import gzip
import sys
from pathlib import Path

source = Path(sys.argv[1])
dest = Path(sys.argv[2])
dest.write_bytes(gzip.decompress(source.read_bytes()))
PY

  (
    cd "${LINEAGE_RAMDISK_DIR}"
    cpio -idmu --quiet < "${LINEAGE_RAMDISK_DIR}/base-ramdisk.cpio" 2>/dev/null || true
  )
  rm -f "${LINEAGE_RAMDISK_DIR}/base-ramdisk.cpio"

  [[ -x "${LINEAGE_RAMDISK_DIR}/init" ]] || die "Failed to extract Android init from the Lineage boot ramdisk"
  [[ -f "${LINEAGE_RAMDISK_DIR}/system/etc/fstab.exynos9820" ]] || die "Missing Lineage fstab.exynos9820 in extracted boot ramdisk"

  mv "${LINEAGE_RAMDISK_DIR}/init" "${LINEAGE_RAMDISK_DIR}/init.real"
  install -m 755 "${init_wrapper_bin}" "${LINEAGE_RAMDISK_DIR}/init"

  cat >"${LINEAGE_RAMDISK_DIR}/system/etc/fstab.exynos9820" <<'EOF'
/dev/block/sda31                                        /system                 ext4    rw,noatime,errors=remount-ro  wait,first_stage_mount,check
system_ext                                              /system_ext             ext4    ro,barrier=1            wait,logical,first_stage_mount
system_ext                                              /system_ext             erofs   ro                      wait,logical,first_stage_mount
vendor                                                  /vendor                 ext4    ro,barrier=1            wait,logical,first_stage_mount
vendor                                                  /vendor                 erofs   ro                      wait,logical,first_stage_mount
product                                                 /product                ext4    ro,errors=panic         wait,logical,first_stage_mount
product                                                 /product                erofs   ro                      wait,logical,first_stage_mount
odm                                                     /odm                    ext4    ro,errors=panic         wait,logical,first_stage_mount
odm                                                     /odm                    erofs   ro                      wait,logical,first_stage_mount

/dev/block/sda29                                        /metadata               ext4    noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic      wait,first_stage_mount,formattable,check,fsverity

/dev/block/sda14                                        /boot                   emmc    defaults                                                                                     recoveryonly
/dev/block/sda15                                        /recovery               emmc    defaults                                                                                     recoveryonly
/dev/block/sda23                                        /vbmeta                 emmc    defaults                                                                                     first_stage_mount
/dev/block/sda28                                        /cache                  ext4    noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic      wait,check
/dev/block/sda3                                         /mnt/vendor/efs         ext4    noatime,nosuid,nodev,noauto_da_alloc,discard,journal_checksum,data=ordered,errors=panic      wait,check
/dev/block/sda19                                        /misc                   emmc    defaults                                                                                     defaults

/devices/platform/13d00000.dwmmc2/mmc_host*             auto                    auto    defaults        voldmanaged=sdcard:auto,encryptable=userdata
/devices/platform/10c00000.usb*                         auto                    auto    defaults        voldmanaged=usb:auto

/dev/block/zram0                                        none                    swap    defaults        zramsize=2684354560
EOF

  (
    cd "${LINEAGE_RAMDISK_DIR}"
    find . | LC_ALL=C sort | cpio -o -H newc 2>/dev/null | gzip -n -9 > "${out_ramdisk_gz}"
  )
}

prepare_linux_initramfs() {
  local out_ramdisk_gz="$1"
  local busybox_bin="$2"

  rm -rf "${INITRAMFS_DIR}"
  mkdir -p "${INITRAMFS_DIR}/bin" "${INITRAMFS_DIR}/dev" "${INITRAMFS_DIR}/proc" "${INITRAMFS_DIR}/sys" "${INITRAMFS_DIR}/newroot"
  install -m 755 "${busybox_bin}" "${INITRAMFS_DIR}/bin/busybox"
  (
    cd "${INITRAMFS_DIR}/bin"
    for applet in sh cat date dmesg head ip ln ls mkdir mknod mount sed sleep switch_root sync telnetd; do
      ln -sf busybox "${applet}"
    done
  )

  cat >"${INITRAMFS_DIR}/init" <<'EOF'
#!/bin/busybox sh
set -eu

PATH=/bin
ROOTDEV="/dev/block/platform/13d60000.ufs/by-name/userdata"
ROOT_MNT="/newroot"
LOG_FILE="/initramfs.log"
USB_GADGET_DIR="/config/usb_gadget/andr0vps"
USB_HOST_ADDR="02:00:00:00:53:01"
USB_DEV_ADDR="02:00:00:00:53:02"
USB_IPV4_CIDR="192.168.53.2/24"
USB_IPV4_ADDR="192.168.53.2"
USB_NET_IFACE=""

log() {
  msg="[andr0vps-initramfs] $*"
  echo "$msg" > /dev/kmsg 2>/dev/null || true
  echo "$msg" > /dev/console 2>/dev/null || true
  echo "$msg" >> "${LOG_FILE}" 2>/dev/null || true
}

persist_log() {
  if [ -d "${ROOT_MNT}" ]; then
    /bin/busybox mkdir -p "${ROOT_MNT}/var/lib/andr0vps/early-boot" "${ROOT_MNT}/var/log" 2>/dev/null || true
    /bin/busybox cat "${LOG_FILE}" >> "${ROOT_MNT}/var/lib/andr0vps/early-boot/initramfs.log" 2>/dev/null || true
    /bin/busybox cat "${LOG_FILE}" >> "${ROOT_MNT}/var/log/early-boot.log" 2>/dev/null || true
    /bin/busybox sync || true
  fi
}

persist_marker() {
  local marker_name="$1"
  local marker_dir="${ROOT_MNT}/var/lib/andr0vps/boot-markers"
  [ -d "${ROOT_MNT}" ] || return 0
  /bin/busybox mkdir -p "${marker_dir}" 2>/dev/null || true
  {
    echo "timestamp=$(/bin/busybox date +%s 2>/dev/null || echo unknown)"
    echo "marker=${marker_name}"
    echo "cmdline=$(/bin/busybox cat /proc/cmdline 2>/dev/null || echo unavailable)"
  } > "${marker_dir}/${marker_name}" 2>/dev/null || true
  /bin/busybox sync || true
}

rescue() {
  log "BOOT FAILED: $*"
  persist_log
  log "staying in initramfs for recovery inspection"
  while true; do
    /bin/busybox sleep 300
  done
}

wait_for_rootdev() {
  local tries=0
  while [ "${tries}" -lt 30 ]; do
    [ -b "${ROOTDEV}" ] && return 0
    tries=$((tries + 1))
    log "waiting for root block device ${ROOTDEV} (${tries}/30)"
    /bin/busybox sleep 1
  done
  return 1
}

setup_usb_debug() {
  local udc iface serialno
  /bin/busybox mkdir -p /config /sys/kernel/config /var/run 2>/dev/null || true
  /bin/busybox mount -t configfs configfs /config 2>/dev/null || true
  [ -d /config/usb_gadget ] || return 1

  if [ ! -d "${USB_GADGET_DIR}" ]; then
    /bin/busybox mkdir -p "${USB_GADGET_DIR}" \
      "${USB_GADGET_DIR}/strings/0x409" \
      "${USB_GADGET_DIR}/configs/c.1/strings/0x409" \
      "${USB_GADGET_DIR}/functions/ncm.usb0" || return 1
    echo 0x18d1 > "${USB_GADGET_DIR}/idVendor" || return 1
    echo 0x4ee2 > "${USB_GADGET_DIR}/idProduct" || return 1
    echo 0x0200 > "${USB_GADGET_DIR}/bcdUSB" || true
    echo 0x0100 > "${USB_GADGET_DIR}/bcdDevice" || true
    serialno="$(/bin/busybox sed -n 's/.*androidboot.serialno=\([^ ]*\).*/\1/p' /proc/cmdline | /bin/busybox head -n1)"
    [ -n "${serialno}" ] || serialno="andr0vps"
    echo "${serialno}" > "${USB_GADGET_DIR}/strings/0x409/serialnumber" || true
    echo "Andr0VPS" > "${USB_GADGET_DIR}/strings/0x409/manufacturer" || true
    echo "Andr0VPS USB Debug" > "${USB_GADGET_DIR}/strings/0x409/product" || true
    echo "USB debug network" > "${USB_GADGET_DIR}/configs/c.1/strings/0x409/configuration" || true
    echo 250 > "${USB_GADGET_DIR}/configs/c.1/MaxPower" || true
    echo "${USB_HOST_ADDR}" > "${USB_GADGET_DIR}/functions/ncm.usb0/host_addr" || true
    echo "${USB_DEV_ADDR}" > "${USB_GADGET_DIR}/functions/ncm.usb0/dev_addr" || true
    /bin/busybox ln -sf "${USB_GADGET_DIR}/functions/ncm.usb0" "${USB_GADGET_DIR}/configs/c.1/f1" || true
  fi

  udc="$(/bin/busybox ls /sys/class/udc 2>/dev/null | /bin/busybox head -n1)"
  [ -n "${udc}" ] || return 1
  echo "${udc}" > "${USB_GADGET_DIR}/UDC" 2>/dev/null || true

  iface=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    for candidate in usb0 ncm0; do
      if /bin/busybox ip link show "${candidate}" >/dev/null 2>&1; then
        iface="${candidate}"
        break
      fi
    done
    [ -n "${iface}" ] && break
    /bin/busybox sleep 1
  done

  [ -n "${iface}" ] || return 1
  USB_NET_IFACE="${iface}"
  /bin/busybox ip addr flush dev "${USB_NET_IFACE}" >/dev/null 2>&1 || true
  /bin/busybox ip link set "${USB_NET_IFACE}" up || true
  /bin/busybox ip addr add "${USB_IPV4_CIDR}" dev "${USB_NET_IFACE}" || true
  /bin/busybox telnetd -b "${USB_IPV4_ADDR}" -p 2323 -l /bin/sh >/dev/null 2>&1 || true
  log "USB debug network active on ${USB_NET_IFACE} at ${USB_IPV4_ADDR}:2323"
  return 0
}

/bin/busybox mkdir -p /dev /proc /sys "${ROOT_MNT}"
/bin/busybox mount -t devtmpfs devtmpfs /dev 2>/dev/null || /bin/busybox mount -t tmpfs -o mode=0755 tmpfs /dev || true
[ -c /dev/console ] || /bin/busybox mknod -m 600 /dev/console c 5 1 || true
[ -c /dev/null ] || /bin/busybox mknod -m 666 /dev/null c 1 3 || true
[ -c /dev/kmsg ] || /bin/busybox mknod -m 600 /dev/kmsg c 1 11 || true
/bin/busybox mount -t proc proc /proc || rescue "cannot mount /proc"
/bin/busybox mount -t sysfs sysfs /sys || rescue "cannot mount /sys"

echo 0 >/proc/sys/kernel/panic 2>/dev/null || true
echo 0 >/proc/sys/kernel/panic_on_oops 2>/dev/null || true
echo 0 >/proc/sys/kernel/hung_task_panic 2>/dev/null || true

log "Linux initramfs entered as PID 1"
log "cmdline: $(/bin/busybox cat /proc/cmdline 2>/dev/null || echo unavailable)"
setup_usb_debug || log "USB debug network not available yet"

wait_for_rootdev || rescue "missing root block device ${ROOTDEV}"
log "mounting ${ROOTDEV} on ${ROOT_MNT}"
/bin/busybox mount -t ext4 -o rw,noatime,errors=remount-ro "${ROOTDEV}" "${ROOT_MNT}" || rescue "failed to mount Linux rootfs"

/bin/busybox mkdir -p "${ROOT_MNT}/dev" "${ROOT_MNT}/proc" "${ROOT_MNT}/sys" "${ROOT_MNT}/run" "${ROOT_MNT}/var/log"
[ -x "${ROOT_MNT}/sbin/init" ] || rescue "missing ${ROOT_MNT}/sbin/init"

persist_marker "00-mounted-userdata"
persist_log
log "switch_root to Debian /sbin/init"
persist_marker "10-before-switch-root"
/bin/busybox mount -o move /dev "${ROOT_MNT}/dev" || rescue "failed to move /dev"
/bin/busybox mount -o move /proc "${ROOT_MNT}/proc" || rescue "failed to move /proc"
/bin/busybox mount -o move /sys "${ROOT_MNT}/sys" || rescue "failed to move /sys"

exec /bin/busybox switch_root "${ROOT_MNT}" /sbin/init
EOF
  chmod 755 "${INITRAMFS_DIR}/init"

  (
    cd "${INITRAMFS_DIR}"
    find . | LC_ALL=C sort | cpio -o -H newc 2>/dev/null | gzip -n -9 > "${out_ramdisk_gz}"
  )
}

build_boot_image() {
  local kernel_image="$1"
  local ramdisk_img="$2"
  local boot_cmdline="$3"
  local out_img="$4"

  python3 "${CACHE_DIR}/mkbootimg.py" \
    --kernel "${kernel_image}" \
    --ramdisk "${ramdisk_img}" \
    --cmdline "${boot_cmdline}" \
    --base 0x10000000 \
    --kernel_offset 0x00008000 \
    --ramdisk_offset 0x01000000 \
    --tags_offset 0x00000100 \
    --pagesize 2048 \
    --header_version 1 \
    --os_version 14.0.0 \
    --os_patch_level 2025-12-31 \
    --output "${out_img}"

  if [[ -f "${STOCK_BOOT_TAIL}" && -s "${STOCK_BOOT_TAIL}" ]]; then
    python3 - <<'PY' "${out_img}" "${STOCK_BOOT_TAIL}" "${LINEAGE_REF_DIR}/boot.img"
from pathlib import Path
import struct
import sys

out_img = Path(sys.argv[1])
stock_tail = Path(sys.argv[2])
stock_boot = Path(sys.argv[3])

tail = stock_tail.read_bytes()
footer = tail[-64:]
if footer[:4] != b'AVBf':
    raise SystemExit('stock boot tail does not end with AVB footer magic')

def read_weird_u64(blob: bytes, offset: int) -> int:
    # Samsung's footer stores the 32-bit value in the high half of an 8-byte slot.
    return struct.unpack('>I', blob[offset:offset + 4])[0]

original_image_size = read_weird_u64(footer, 16)
vbmeta_offset = read_weird_u64(footer, 24)
vbmeta_size = read_weird_u64(footer, 32)
gap_before_vbmeta = vbmeta_offset - original_image_size
vbmeta_blob_offset_in_tail = vbmeta_offset - original_image_size
vbmeta_blob = tail[vbmeta_blob_offset_in_tail:vbmeta_blob_offset_in_tail + vbmeta_size]
partition_size = stock_boot.stat().st_size
base = out_img.read_bytes()
new_original_image_size = len(base)
new_vbmeta_offset = new_original_image_size + gap_before_vbmeta
footer_size = 64

if new_vbmeta_offset + len(vbmeta_blob) + footer_size > partition_size:
    raise SystemExit(
        f'custom boot image still too large for partition: base={new_original_image_size} '
        f'vbmeta_offset={new_vbmeta_offset} vbmeta_size={len(vbmeta_blob)} partition={partition_size}'
    )

padding_after_vbmeta = partition_size - footer_size - (new_vbmeta_offset + len(vbmeta_blob))

payload = bytearray(base)
payload.extend(b'\x00' * gap_before_vbmeta)
payload.extend(vbmeta_blob)
payload.extend(b'\x00' * padding_after_vbmeta)

new_footer = bytearray(64)
new_footer[0:4] = b'AVBf'
new_footer[4:8] = struct.pack('>I', 1)
new_footer[8:12] = struct.pack('>I', 0)
new_footer[16:20] = struct.pack('>I', new_original_image_size)
new_footer[24:28] = struct.pack('>I', new_vbmeta_offset)
new_footer[32:36] = struct.pack('>I', len(vbmeta_blob))
payload.extend(new_footer)

if len(payload) != partition_size:
    raise SystemExit(f'constructed boot image size mismatch: {len(payload)} != {partition_size}')

out_img.write_bytes(payload)
PY
  fi
}

prepare_zip_installer() {
  local zipdir="$1"
  local auth_mode="$2"
  mkdir -p "${zipdir}/META-INF/com/google/android" "${zipdir}/payload"

  cat >"${zipdir}/META-INF/com/google/android/updater-script" <<'EOF'
ui_print("Andr0VPS uses a custom installer");
EOF

  cat >"${zipdir}/META-INF/com/google/android/update-binary" <<EOF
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
ui_print "Boot base: ${SELECTED_BOOT_SOURCE}"
ui_print "SSH auth mode: ${auth_mode}"
ui_print "Default password: ${DEFAULT_PASSWORD}"
exit 0
EOF
  chmod 755 "${zipdir}/META-INF/com/google/android/update-binary"
}

main() {
  local rootfs_cache_key=""
  local auth_mode=""

  need_tool curl
  need_tool git
  need_tool bsdtar
  need_tool python3
  need_tool unzip
  need_tool zip
  need_tool gzip
  need_tool openssl
  need_tool cpio
  if [[ -f "${INIT_WRAPPER_SRC_DIR}/main.c" ]]; then
    find_zig >/dev/null 2>&1 || die "Missing required tool: zig (needed to build ${INIT_WRAPPER_SRC_DIR}/main.c)"
  else
    need_tool go
  fi

  mkdir -p "${CACHE_DIR}" "${STAGE_DIR}"
  rm -rf "${ROOTFS_DIR}" "${INITRAMFS_DIR}" "${ZIP_STAGE}" "${LINEAGE_REF_DIR}" "${LINEAGE_RAMDISK_DIR}"
  mkdir -p "${ROOTFS_DIR}" "${INITRAMFS_DIR}" "${ZIP_STAGE}/payload"

  download_repo_if_missing "${DEBOOTSTRAP_REPO_URL}" "${DEBOOTSTRAP_SRC}"
  download_base64_text_if_missing "${MKBOOTIMG_URL}" "${CACHE_DIR}/mkbootimg.py"
  download_if_missing "${VBMETA_URL}" "${VBMETA_CACHE}"
  select_boot_reference
  if [[ "${BOOT_ONLY}" == "1" ]]; then
    [[ -f "${OUT_ROOTFS_TAR}" ]] || die "BOOT_ONLY=1 requires an existing ${OUT_ROOTFS_TAR}"
    [[ -x "${BUSYBOX_STATIC_BIN}" ]] || die "BOOT_ONLY=1 requires cached BusyBox at ${BUSYBOX_STATIC_BIN}"
    log "BOOT_ONLY=1, reusing existing rootfs tarball and cached BusyBox"
    write_auth_mode_marker_for_current_config
  elif rootfs_cache_is_valid; then
    log "Reusing cached rootfs tarball and extracted BusyBox"
    write_auth_mode_marker_for_current_config
  else
    rootfs_cache_key="$(compute_rootfs_cache_key)"
    prepare_debootstrap_runner
    bootstrap_debian_rootfs
    extract_busybox_static
    build_init_wrapper_binary
    install_repo_overlay
    write_rootfs_files "${ROOTFS_DIR}"
    write_linux_handoff_files "${ROOTFS_DIR}" "${BUSYBOX_STATIC_BIN}" "${INIT_WRAPPER_BIN}"
    embed_authorized_keys_or_password "${ROOTFS_DIR}"

    log "Packing rootfs tarball"
    tar -C "${ROOTFS_DIR}" -czf "${OUT_ROOTFS_TAR}" .
    printf '%s\n' "${rootfs_cache_key}" > "${ROOTFS_CACHE_KEY_FILE}"
  fi

  [[ -x "${INIT_WRAPPER_BIN}" ]] || build_init_wrapper_binary
  log "Preparing Android first-stage handoff ramdisk"
  prepare_lineage_first_stage_handoff_ramdisk \
    "${BUILD_ROOT}/initramfs.cpio.gz" \
    "${SELECTED_RAMDISK_IMAGE}" \
    "${BUSYBOX_STATIC_BIN}" \
    "${INIT_WRAPPER_BIN}"

  log "Building boot image"
  build_boot_image \
    "${SELECTED_KERNEL_IMAGE}" \
    "${BUILD_ROOT}/initramfs.cpio.gz" \
    "${SELECTED_BOOT_CMDLINE}" \
    "${OUT_BOOT}"

  log "Preparing recovery zip"
  cp "${OUT_BOOT}" "${ZIP_STAGE}/payload/boot.img"
  cp "${OUT_DTBO}" "${ZIP_STAGE}/payload/dtbo.img"
  cp "${OUT_ROOTFS_TAR}" "${ZIP_STAGE}/payload/rootfs.tar.gz"
  cp "${OUT_VBMETA}" "${ZIP_STAGE}/payload/vbmeta.img"
  if [[ -f "${OUT_DTB}" ]]; then
    cp "${OUT_DTB}" "${ZIP_STAGE}/payload/dtb.img"
  fi
  auth_mode="$(cat "${BUILD_ROOT}/auth-mode")"
  cat > "${ZIP_STAGE}/payload/install-info.txt" <<EOF
device=beyond0lte
rootfs=debian-${DEBIAN_SUITE}-arm64-foreign-bootstrap
rootfs_target=userdata
auth_mode=${auth_mode}
default_password=${DEFAULT_PASSWORD}
boot_source=${SELECTED_BOOT_SOURCE}
vbmeta_source=${VBMETA_URL}
build_date=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF
  prepare_zip_installer "${ZIP_STAGE}" "${auth_mode}"

  rm -f "${OUT_ZIP}"
  (
    cd "${ZIP_STAGE}"
    zip -qr "${OUT_ZIP}" .
  )

  log "Built ${OUT_ZIP}"
  log "Boot image: ${OUT_BOOT}"
  log "Rootfs tarball: ${OUT_ROOTFS_TAR}"
}

main "$@"
