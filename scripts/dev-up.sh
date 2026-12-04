#!/usr/bin/env bash
set -euo pipefail

echo "[dev-up.sh] stub - full local startup added in Stage 0/T0.7"
cd "$(dirname "$0")/.."
supabase status || true
