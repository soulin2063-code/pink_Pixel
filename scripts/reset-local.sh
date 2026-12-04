#!/usr/bin/env bash
set -euo pipefail

echo "[reset-local.sh] resetting local Supabase database"
cd "$(dirname "$0")/.."
supabase db reset
