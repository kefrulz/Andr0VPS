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
      printf '[install-ui] ERROR: unknown argument %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

log() {
  printf '[install-ui] %s\n' "$*"
}

die() {
  printf '[install-ui] ERROR: %s\n' "$*" >&2
  exit 1
}

[[ "$(id -u)" -eq 0 ]] || die "Run as root."

case "$runtime" in
  docker)
    systemctl is-active --quiet docker.service || die "docker.service is not active."
    command -v docker >/dev/null 2>&1 || die "docker CLI not found."

    mkdir -p /opt/andr0vps/compose
    cp "${PROJECT_ROOT}/containers/compose/portainer.compose.yml" /opt/andr0vps/compose/portainer.compose.yml
    docker compose -f /opt/andr0vps/compose/portainer.compose.yml up -d
    log "Portainer started in host-network mode. Check https://DEVICE_IP:9443 or http://DEVICE_IP:9000"
    ;;
  podman)
    if command -v apk >/dev/null 2>&1; then
      if apk search -x cockpit >/dev/null 2>&1; then
        apk add --no-progress --update-cache cockpit cockpit-podman >/dev/null
      else
        die "Cockpit packages are not available from the current apk repositories."
      fi
    elif command -v apt-get >/dev/null 2>&1; then
      export DEBIAN_FRONTEND=noninteractive
      apt-get update -y >/dev/null
      apt-get install -y cockpit cockpit-podman >/dev/null
    else
      die "No supported package manager found."
    fi

    systemctl enable cockpit.socket >/dev/null
    systemctl restart cockpit.socket
    log "Cockpit started. Check https://DEVICE_IP:9090"
    ;;
  *)
    die "Unsupported runtime '$runtime'."
    ;;
esac
