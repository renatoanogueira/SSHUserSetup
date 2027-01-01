#!/usr/bin/env bash
# Roda tests/cases.sh em containers descartáveis.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
status=0
# OpenSSH: 7.6, 7.9, 8.2, 8.4, 9.2 e 9.6. IMAGES="..." roda só algumas.
IMAGES="${IMAGES:-ubuntu:18.04 debian:10-slim ubuntu:20.04 debian:11-slim debian:12-slim ubuntu:24.04}"
for image in $IMAGES; do
    echo "=================== $image"
    docker run --rm -v "$ROOT":/s:ro "$image" bash /s/tests/cases.sh || status=1
done
exit "$status"
