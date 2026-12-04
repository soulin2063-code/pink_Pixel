#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

ENV_FILE="${1:-.env.local}"
if [[ ! -f "${ENV_FILE}" ]]; then
  echo "ERROR: ${ENV_FILE} not found. Copy .env.example or set SUPABASE_URL / SUPABASE_ANON_KEY." >&2
  exit 1
fi

echo "==> Generating web-public/config.js from ${ENV_FILE}"
./scripts/gen-web-config.sh "${ENV_FILE}"

echo "==> Building Flutter Web (--release)"
(cd app && flutter build web --release --no-pub --no-wasm-dry-run --dart-define-from-file="../${ENV_FILE}")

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
