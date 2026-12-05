#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
ENV_FILE="${1:-}"
if [[ -z "$ENV_FILE" && -z "${VERCEL:-}" && -f .env.local ]]; then
  ENV_FILE=".env.local"
fi

if [[ -n "$ENV_FILE" ]]; then
  if [[ ! -f "$ENV_FILE" ]]; then
    echo "Missing $ENV_FILE" >&2
    exit 1
  fi
  get_var() {
    local key="$1"
    local line
    line="$(grep -m1 -E "^${key}=" "$ENV_FILE" || true)"
    printf '%s' "${line#*=}" | tr -d '\r'
  }
  file_supabase_url="$(get_var SUPABASE_URL)"
  file_supabase_anon_key="$(get_var SUPABASE_ANON_KEY)"
  file_public_base_url="$(get_var PUBLIC_BASE_URL)"
  SUPABASE_URL="${file_supabase_url:-${SUPABASE_URL:-}}"
  SUPABASE_ANON_KEY="${file_supabase_anon_key:-${SUPABASE_ANON_KEY:-}}"
  PUBLIC_BASE_URL="${file_public_base_url:-${PUBLIC_BASE_URL:-}}"
else
  SUPABASE_URL="${SUPABASE_URL:-}"
  SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-}"
  PUBLIC_BASE_URL="${PUBLIC_BASE_URL:-}"
fi

if [[ -z "$SUPABASE_URL" || -z "$SUPABASE_ANON_KEY" ]]; then
  echo "Set SUPABASE_URL and SUPABASE_ANON_KEY in the environment or provide an env file." >&2
  exit 1
fi

CONFIG_SOURCE="${ENV_FILE:-environment variables}"

cat > web-public/config.js <<EOF
// Generated from ${CONFIG_SOURCE} by scripts/gen-web-config.sh (git-ignored).
window.R6 = {
  url: ${SUPABASE_URL@Q},
  anonKey: ${SUPABASE_ANON_KEY@Q},
  baseUrl: ${PUBLIC_BASE_URL@Q}
};
EOF

echo "Wrote web-public/config.js"
