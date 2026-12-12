#!/usr/bin/env bash
# Screenshots from the official Playwright image (nothing installed on the PC).
#   scripts/playwright.sh <docker network> <out dir> '<json list for shots.js>'
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
network="$1"; out="$2"; items="$3"
mkdir -p "$out"
docker run --rm --network "$network" --add-host host.docker.internal:host-gateway \
  -v "$(winpath "$ROOT/scripts"):/work:ro" -v "$(winpath "$out"):/out" mcr.microsoft.com/playwright:v1.49.1-noble \
  sh -c 'mkdir -p /tmp/pw && cd /tmp/pw && npm init -y >/dev/null && npm i --silent playwright@1.49.1 && NODE_PATH=/tmp/pw/node_modules node /work/shots.js "$0"' "$items"
