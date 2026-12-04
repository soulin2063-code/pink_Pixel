#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
ENV_FILE="${1:-.env.local}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Missing $ENV_FILE (copy .env.example to .env.local and fill public keys)" >&2
  exit 1
fi

get_var() {
  local key="$1"
  grep -E "^${key}=" "$ENV_FILE" | head -n1 | cut -d'=' -f2- | tr -d '\r'
}

SUPABASE_URL="$(get_var SUPABASE_URL)"
SUPABASE_ANON_KEY="$(get_var SUPABASE_ANON_KEY)"
PUBLIC_BASE_URL="$(get_var PUBLIC_BASE_URL)"

cat > web-public/config.js <<EOF
// Generated from ${ENV_FILE} by scripts/gen-web-config.sh (git-ignored).
window.R6 = {
  url: ${SUPABASE_URL@Q},
  anonKey: ${SUPABASE_ANON_KEY@Q},
  baseUrl: ${PUBLIC_BASE_URL@Q}
};
EOF

echo "Wrote web-public/config.js"
