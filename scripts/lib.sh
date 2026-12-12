#!/usr/bin/env bash
# Shared helpers. Source from other scripts.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT
cd "$ROOT"
[ -f .env ] || cp .env.example .env
export COMPOSE_PROJECT_NAME=slo
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'   # keep container paths untouched under Git Bash
SERVICE_URL="${SERVICE_URL:-http://localhost:8000}"

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"; }
wait_http() { # url, tries (2 s apart)
  for _ in $(seq 1 "${2:-90}"); do curl -sf "$1" >/dev/null && return 0; sleep 2; done
  echo "timeout waiting for $1" >&2; return 1
}
# Windows path for docker bind mounts under Git Bash, unchanged on Linux.
winpath() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
# Cloud scripts replace this with a real redaction filter.
redact() { cat; }
