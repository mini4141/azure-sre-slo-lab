#!/usr/bin/env bash
# Stop the stack and remove its containers, volumes and network. Add --images to drop the images this project built or pulled.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
docker compose --profile ci down -v --remove-orphans
[ "${1:-}" = "--images" ] && docker compose --profile ci down -v --rmi all --remove-orphans || true
