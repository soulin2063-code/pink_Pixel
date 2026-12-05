#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

ENV_FILE="${1:-}"
if [[ -z "$ENV_FILE" && -z "${VERCEL:-}" && -f .env.local ]]; then
  ENV_FILE=".env.local"
fi

get_var() {
  local key="$1"
  local line
  line="$(grep -m1 -E "^${key}=" "$ENV_FILE" || true)"
  printf '%s' "${line#*=}" | tr -d '\r'
}

if [[ -n "$ENV_FILE" ]]; then
  if [[ ! -f "$ENV_FILE" ]]; then
    echo "ERROR: ${ENV_FILE} not found." >&2
    exit 1
  fi
  SUPABASE_URL="$(get_var SUPABASE_URL)"
  SUPABASE_ANON_KEY="$(get_var SUPABASE_ANON_KEY)"
  PUBLIC_BASE_URL="$(get_var PUBLIC_BASE_URL)"
  DEMO="$(get_var DEMO)"
fi

SUPABASE_URL="${SUPABASE_URL:-}"
SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-}"
PUBLIC_BASE_URL="${PUBLIC_BASE_URL:-}"
DEMO="${DEMO:-false}"

if [[ -z "$SUPABASE_URL" || -z "$SUPABASE_ANON_KEY" ]]; then
  echo "ERROR: Set SUPABASE_URL and SUPABASE_ANON_KEY in Vercel Project Settings > Environment Variables, or provide an env file." >&2
  exit 1
fi

if [[ -z "$PUBLIC_BASE_URL" ]]; then
  if [[ "${VERCEL_ENV:-}" == "production" && -n "${VERCEL_PROJECT_PRODUCTION_URL:-}" ]]; then
    PUBLIC_BASE_URL="https://${VERCEL_PROJECT_PRODUCTION_URL}"
  elif [[ -n "${VERCEL_URL:-}" ]]; then
    PUBLIC_BASE_URL="https://${VERCEL_URL}"
  else
    PUBLIC_BASE_URL="http://127.0.0.1:8080"
  fi
fi

export SUPABASE_URL SUPABASE_ANON_KEY PUBLIC_BASE_URL DEMO

echo "==> Generating web-public/config.js"
bash scripts/gen-web-config.sh "${ENV_FILE}"

echo "==> Building Flutter Web (--release)"
(cd app && flutter build web --release --no-pub --no-wasm-dry-run \
  --dart-define="SUPABASE_URL=${SUPABASE_URL}" \
  --dart-define="SUPABASE_ANON_KEY=${SUPABASE_ANON_KEY}" \
  --dart-define="PUBLIC_BASE_URL=${PUBLIC_BASE_URL}" \
  --dart-define="DEMO=${DEMO}")

echo "==> Assembling Vercel static bundle in dist/"
if [[ -d dist/.vercel ]]; then
  rm -rf .agent-logs/tmp-vercel-link
  mkdir -p .agent-logs/tmp-vercel-link
  cp -R dist/.vercel .agent-logs/tmp-vercel-link/
fi
rm -rf dist
mkdir -p dist/web-public
if [[ -d .agent-logs/tmp-vercel-link/.vercel ]]; then
  cp -R .agent-logs/tmp-vercel-link/.vercel dist/
  rm -rf .agent-logs/tmp-vercel-link
fi
cp -R app/build/web/* dist/
cp -R web-public/* dist/web-public/
cat > dist/serve.json <<'EOF'
{
  "cleanUrls": false
}
EOF
cat > dist/vercel.json <<'EOF'
{
  "cleanUrls": false,
  "headers": [
    {
      "source": "/web-public/event.html",
      "headers": [
        {
          "key": "Cache-Control",
          "value": "public, max-age=60, stale-while-revalidate=300"
        }
      ]
    },
    {
      "source": "/web-public/(verify|pay|register)\\.html",
      "headers": [
        {
          "key": "Cache-Control",
          "value": "no-store"
        }
      ]
    }
  ]
}
EOF

echo "==> Secret leakage check on dist/"
if grep -rnF "service_role" dist/ >/dev/null 2>&1; then
  echo "ERROR: service_role found inside dist/" >&2
  exit 1
fi

echo "Web bundle ready in dist/ (Flutter app at / and static pages at /web-public/*.html)"
