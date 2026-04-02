#!/usr/bin/env bash
set -euo pipefail

fail=0
allow_no_ui="${ALLOW_NO_UI:-0}"

pass() {
  printf '[verify-containers] PASS: %s\n' "$*"
}

fail_msg() {
  printf '[verify-containers] FAIL: %s\n' "$*" >&2
  fail=1
}

if command -v docker >/dev/null 2>&1 && systemctl is-active --quiet docker.service; then
  docker info >/dev/null 2>&1 && pass "docker info succeeded" || fail_msg "docker info failed"
  docker run --rm hello-world >/tmp/andr0vps-hello-world.log 2>&1 && pass "docker hello-world ran" || fail_msg "docker hello-world failed"

  if docker ps --format '{{.Names}}' | grep -qx 'portainer'; then
    if curl -kfsS https://127.0.0.1:9443/api/status >/dev/null 2>&1 || curl -fsS http://127.0.0.1:9000/api/status >/dev/null 2>&1; then
      pass "Portainer is reachable"
    else
      fail_msg "Portainer container exists but is not reachable"
    fi
  elif [[ "$allow_no_ui" == "1" ]]; then
    pass "management UI skipped by ALLOW_NO_UI=1"
  else
    fail_msg "Portainer is not installed"
  fi

elif command -v podman >/dev/null 2>&1; then
  podman info >/dev/null 2>&1 && pass "podman info succeeded" || fail_msg "podman info failed"
  podman run --rm docker.io/library/hello-world >/tmp/andr0vps-podman-hello-world.log 2>&1 && pass "podman hello-world ran" || fail_msg "podman hello-world failed"

  if systemctl is-active --quiet cockpit.socket; then
    if curl -kfsS https://127.0.0.1:9090 >/dev/null 2>&1; then
      pass "Cockpit is reachable"
    else
      fail_msg "Cockpit socket is active but the UI is not reachable"
    fi
  elif [[ "$allow_no_ui" == "1" ]]; then
    pass "management UI skipped by ALLOW_NO_UI=1"
  else
    fail_msg "Cockpit is not installed"
  fi
else
  fail_msg "No supported container runtime is active"
fi

exit "$fail"

