#!/usr/bin/env bash
set -euo pipefail

fail=0

pass() {
  printf '[verify-network] PASS: %s\n' "$*"
}

fail_msg() {
  printf '[verify-network] FAIL: %s\n' "$*" >&2
  fail=1
}

if systemctl is-active --quiet systemd-networkd.service; then
  pass "systemd-networkd is active"
else
  fail_msg "systemd-networkd is not active"
fi

if systemctl is-active --quiet systemd-resolved.service; then
  pass "systemd-resolved is active"
else
  fail_msg "systemd-resolved is not active"
fi

if ip route show default | grep -q '^default'; then
  pass "default route present"
else
  fail_msg "no default route present"
fi

if ip -brief addr show up | awk '$1 != "lo" && $3 != "" {found=1} END {exit found?0:1}'; then
  pass "at least one non-loopback interface is up with an address"
else
  fail_msg "no configured non-loopback interface found"
fi

if ss -lnt | awk 'NR > 1 {print $4}' | grep -Eq '(^|:)22$'; then
  pass "SSH is listening on port 22"
else
  fail_msg "SSH is not listening on port 22"
fi

exit "$fail"

