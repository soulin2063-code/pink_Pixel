#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p .agent-logs

echo "==> Starting local Supabase..."
supabase start > .agent-logs/supabase-start.log 2>&1

echo "==> Generating web-public/config.js..."
bash scripts/gen-web-config.sh

echo "==> Local stack ready. Start Edge Functions / Flutter / web-public:"
echo "  supabase functions serve --env-file supabase/.env"
echo "  (cd app && flutter run -d web-server --web-port 8080 --dart-define-from-file=../.env.local)"
echo "  npx serve web-public -l 8081"
