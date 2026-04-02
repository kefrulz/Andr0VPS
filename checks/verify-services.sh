#!/usr/bin/env bash
set -euo pipefail

fail=0

pass() {
  printf '[verify-services] PASS: %s\n' "$*"
}

fail_msg() {
  printf '[verify-services] FAIL: %s\n' "$*" >&2
  fail=1
}

check_unit() {
  local unit="$1"
  local active_required="${2:-1}"
  local enabled_required="${3:-1}"

  if [[ "$enabled_required" == "1" ]]; then
    if systemctl is-enabled --quiet "$unit"; then
      pass "$unit is enabled"
    else
      fail_msg "$unit is not enabled"
    fi
  fi

  if [[ "$active_required" == "1" ]]; then
    if systemctl is-active --quiet "$unit"; then
      pass "$unit is active"
    else
      fail_msg "$unit is not active"
    fi
  fi
}

if systemctl list-unit-files ssh.service >/dev/null 2>&1; then
  check_unit ssh.service
else
  check_unit sshd.service
fi
check_unit systemd-networkd.service
check_unit systemd-resolved.service
check_unit andr0vps-healthcheck.timer

if [[ -f /etc/wpa_supplicant/wpa_supplicant-wlan0.conf ]]; then
  check_unit wpa_supplicant@wlan0.service 0 1
fi

if command -v docker >/dev/null 2>&1; then
  check_unit docker.service
elif command -v podman >/dev/null 2>&1; then
  check_unit podman.socket 0 1
fi

exit "$fail"
