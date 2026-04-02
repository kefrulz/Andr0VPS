#!/usr/bin/env bash
set -euo pipefail

fail=0

pass() {
  printf '[verify-kernel] PASS: %s\n' "$*"
}

warn() {
  printf '[verify-kernel] WARN: %s\n' "$*"
}

fail_msg() {
  printf '[verify-kernel] FAIL: %s\n' "$*" >&2
  fail=1
}

config_source() {
  if [[ -r /proc/config.gz ]]; then
    zcat /proc/config.gz
  elif [[ -r "/boot/config-$(uname -r)" ]]; then
    cat "/boot/config-$(uname -r)"
  else
    return 1
  fi
}

check_opt() {
  local opt="$1"
  local expected="$2"
  if config_source | grep -q "^${opt}=${expected}\$"; then
    pass "${opt}=${expected}"
  else
    fail_msg "missing ${opt}=${expected}"
  fi
}

if [[ "$(uname -m)" == "aarch64" ]]; then
  pass "architecture is aarch64"
else
  fail_msg "architecture is $(uname -m), expected aarch64"
fi

if [[ -r /proc/device-tree/model ]]; then
  model="$(tr -d '\0' </proc/device-tree/model)"
  if [[ "$model" == *Samsung* ]]; then
    pass "device-tree model is ${model}"
  else
    warn "device-tree model did not clearly identify Samsung: ${model}"
  fi
else
  warn "/proc/device-tree/model is unavailable"
fi

if ! config_source >/dev/null 2>&1; then
  fail_msg "kernel config is unavailable via /proc/config.gz or /boot/config-*"
else
  check_opt CONFIG_CGROUPS y
  check_opt CONFIG_MEMCG y
  check_opt CONFIG_NAMESPACES y
  check_opt CONFIG_PID_NS y
  check_opt CONFIG_NET_NS y
  check_opt CONFIG_SECCOMP y
  check_opt CONFIG_VETH y
  check_opt CONFIG_OVERLAY_FS y
  check_opt CONFIG_EXT4_FS y
  check_opt CONFIG_IP_NF_IPTABLES y
  check_opt CONFIG_IP6_NF_IPTABLES y

  if config_source | grep -q '^CONFIG_USER_NS=y$'; then
    pass "CONFIG_USER_NS=y"
  else
    warn "CONFIG_USER_NS is missing; rootless Podman is not realistic on the stock Lineage kernel"
  fi

  if config_source | grep -q '^CONFIG_BRIDGE=y$'; then
    pass "CONFIG_BRIDGE=y"
  else
    warn "CONFIG_BRIDGE is missing; Docker should stay in host-network mode unless the kernel is rebuilt"
  fi

  if config_source | grep -q '^CONFIG_BRIDGE_NETFILTER=y$'; then
    pass "CONFIG_BRIDGE_NETFILTER=y"
  else
    warn "CONFIG_BRIDGE_NETFILTER is missing; bridged container filtering is unavailable"
  fi

  if config_source | grep -q '^CONFIG_NF_TABLES=y$'; then
    pass "CONFIG_NF_TABLES=y"
  else
    warn "CONFIG_NF_TABLES is missing; nftables-native container networking will be weaker than classic host-network Docker mode"
  fi
fi

exit "$fail"
