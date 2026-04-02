#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="${PROJECT_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}"
checks=(
  verify-kernel.sh
  verify-storage.sh
  verify-network.sh
  verify-services.sh
  verify-containers.sh
)

failures=0

for check in "${checks[@]}"; do
  printf '[healthcheck] running %s\n' "$check"
  if "${PROJECT_ROOT}/checks/${check}"; then
    printf '[healthcheck] PASS %s\n' "$check"
  else
    printf '[healthcheck] FAIL %s\n' "$check" >&2
    failures=$((failures + 1))
  fi
done

if ((failures > 0)); then
  printf '[healthcheck] %d checks failed\n' "$failures" >&2
  exit 1
fi

printf '[healthcheck] all checks passed\n'

