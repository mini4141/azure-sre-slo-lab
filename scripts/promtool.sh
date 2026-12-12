#!/usr/bin/env bash
# Run promtool from the Prometheus image: scripts/promtool.sh check rules <file> | test rules <file>
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
docker run --rm --entrypoint promtool -v "$(winpath "$ROOT"):/w" -w /w prom/prometheus:v3.1.0 "$@"
