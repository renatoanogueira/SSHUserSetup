#!/usr/bin/env bash
# Roda tests/cases.sh em containers descartáveis.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
status=0
for image in debian:12-slim ubuntu:24.04; do
    echo "=================== $image"
    docker run --rm -v "$ROOT":/s:ro "$image" bash /s/tests/cases.sh || status=1
done
exit "$status"
