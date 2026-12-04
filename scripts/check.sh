#!/usr/bin/env bash
set -euo pipefail

echo "[check.sh] stub - full gates added in T0.7"
cd "$(dirname "$0")/.."
cd app && flutter analyze
