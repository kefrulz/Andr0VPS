#!/usr/bin/env bash
set -euo pipefail

fail=0

pass() {
  printf '[verify-storage] PASS: %s\n' "$*"
}

fail_msg() {
  printf '[verify-storage] FAIL: %s\n' "$*" >&2
  fail=1
}

root_source="$(findmnt -n -o SOURCE / || true)"
root_fstype="$(findmnt -n -o FSTYPE / || true)"
root_opts="$(findmnt -n -o OPTIONS / || true)"

if [[ -n "$root_source" && "$root_source" != tmpfs && "$root_source" != overlay ]]; then
  pass "root source is ${root_source}"
else
  fail_msg "root appears non-persistent (${root_source:-unknown})"
fi

case "$root_fstype" in
  ext4|f2fs)
    pass "root filesystem type is ${root_fstype}"
    ;;
  *)
    fail_msg "unexpected root filesystem type ${root_fstype:-unknown}"
    ;;
esac

if [[ "$root_opts" == *rw* ]]; then
  pass "root is mounted read-write"
else
  fail_msg "root is not mounted read-write"
fi

if [[ -d /var/log/journal ]]; then
  pass "persistent journal directory exists"
else
  fail_msg "/var/log/journal is missing"
fi

if command -v docker >/dev/null 2>&1; then
  mkdir -p /var/lib/docker
  if [[ -w /var/lib/docker ]]; then
    pass "/var/lib/docker is writable"
  else
    fail_msg "/var/lib/docker is not writable"
  fi
fi

exit "$fail"

