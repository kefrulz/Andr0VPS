#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="${PROJECT_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}"
runtime="docker"

while (($#)); do
  case "$1" in
    --runtime)
      runtime="${2:?missing runtime}"
      shift 2
      ;;
    *)
      printf '[install-runtime] ERROR: unknown argument %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

log() {
  printf '[install-runtime] %s\n' "$*"
}

die() {
  printf '[install-runtime] ERROR: %s\n' "$*" >&2
  exit 1
}

[[ "$(id -u)" -eq 0 ]] || die "Run as root."

apk_install() {
  apk add --no-progress --update-cache "$@" >/dev/null
}

apt_install() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y >/dev/null
  apt-get install -y "$@" >/dev/null
}

install_pkgs() {
  if command -v apk >/dev/null 2>&1; then
    apk_install "$@"
  elif command -v apt-get >/dev/null 2>&1; then
    apt_install "$@"
  else
    die "No supported package manager found."
  fi
}

case "$runtime" in
  none)
    log "Skipping container runtime installation by request"
    exit 0
    ;;
  docker)
    log "Installing Docker runtime"
    if ! command -v docker >/dev/null 2>&1; then
      if command -v apk >/dev/null 2>&1; then
        install_pkgs docker docker-cli-compose iptables
      else
        install_pkgs docker.io containerd runc iptables nftables
      fi
    else
      log "Docker is already installed; only refreshing configuration"
    fi

    mkdir -p /etc/docker /etc/systemd/system/docker.service.d
    if [[ ! -f /etc/docker/daemon.json ]]; then
      cat >/etc/docker/daemon.json <<'EOF'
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
      log "Wrote /etc/docker/daemon.json"
    else
      log "Keeping existing /etc/docker/daemon.json"
    fi

    if [[ -f "${PROJECT_ROOT}/rootfs/systemd/docker.service.d/override.conf" ]]; then
      cp "${PROJECT_ROOT}/rootfs/systemd/docker.service.d/override.conf" /etc/systemd/system/docker.service.d/override.conf
    fi

    systemctl daemon-reload
    systemctl enable docker.service >/dev/null
    systemctl restart docker.service || true
    if docker info >/dev/null 2>&1; then
      log "Docker is active."
    else
      die "docker.service did not become ready. On the stock Lineage kernel, bridge networking is intentionally disabled; check journalctl -u docker.service."
    fi
    ;;
  podman)
    log "Installing Podman runtime"
    install_pkgs podman podman-compose slirp4netns fuse-overlayfs crun
    mkdir -p /etc/containers/containers.conf.d
    cat >/etc/containers/containers.conf.d/10-andr0vps.conf <<'EOF'
[engine]
cgroup_manager = "cgroupfs"
events_logger = "file"
EOF
    systemctl daemon-reload
    systemctl enable podman.socket >/dev/null || true
    systemctl restart podman.socket || true
    podman info >/dev/null
    log "Podman is installed. Treat it as Tier 2 until bridge networking is validated."
    ;;
  *)
    die "Unsupported runtime '$runtime'. Use docker or podman."
    ;;
esac
