#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
ENV_FILE="${1:-.env.local}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Missing $ENV_FILE" >&2
  exit 1
fi

get_var() {
  grep -E "^${1}=" "$ENV_FILE" | head -n1 | cut -d'=' -f2- | tr -d '\r'
}

SUPABASE_URL="$(get_var SUPABASE_URL)"
ANON_KEY="$(get_var SUPABASE_ANON_KEY)"
BASE="${SUPABASE_URL%/}"

echo "==> Signing in as reviewer2@demo.r6.test"
TOKEN="$(curl -fsS "${BASE}/auth/v1/token?grant_type=password" \
  -H "apikey: ${ANON_KEY}" \
  -H "Content-Type: application/json" \
  -d '{"email":"reviewer2@demo.r6.test","password":"DemoR6!2026"}' \
  | node -e "const d = JSON.parse(require('fs').readFileSync(0,'utf8')); process.stdout.write(d.access_token || '');")"

if [[ -z "${TOKEN}" ]]; then
  echo "ERROR: Could not obtain reviewer JWT" >&2
  exit 1
fi

TMP_JSON="$(mktemp)"
trap 'rm -f "$TMP_JSON"' EXIT

echo "==> Probing REST endpoints as reviewer"
ENDPOINTS=(
  "/rest/v1/submissions?select=*"
  "/rest/v1/submissions?select=*,submission_authors(*)"
  "/rest/v1/submission_authors?select=*"
  "/rest/v1/submission_files?select=*"
  "/rest/v1/persons?select=*"
  "/rest/v1/events?select=*,submissions(*)"
  "/rest/v1/rpc/rpc_reviewer_submissions"
  "/storage/v1/object/list/submissions"
)

for ep in "${ENDPOINTS[@]}"; do
  METHOD="GET"
  BODY=""
  if [[ "$ep" == *"/rpc/"* || "$ep" == *"/storage/v1/object/list/"* ]]; then
    METHOD="POST"
    BODY="{}"
  fi
  echo "--- $METHOD $ep ---" >> "$TMP_JSON"
  if [[ -n "$BODY" ]]; then
    curl -sS -X "$METHOD" "${BASE}${ep}" \
      -H "apikey: ${ANON_KEY}" \
      -H "Authorization: Bearer ${TOKEN}" \
      -H "Content-Type: application/json" \
      -d "$BODY" >> "$TMP_JSON" || true
  else
    curl -sS -X "$METHOD" "${BASE}${ep}" \
      -H "apikey: ${ANON_KEY}" \
      -H "Authorization: Bearer ${TOKEN}" >> "$TMP_JSON" || true
  fi
  echo "" >> "$TMP_JSON"
done

LEAK_PATTERNS=("Tariq" "Belkacem" "Meriem" "Saidi" "Walid" "Brahimi" "auteur.ext" "auteur1" "auteur2" "Université Externe D" "Laboratoire RIIMA")
for pat in "${LEAK_PATTERNS[@]}"; do
  if grep -qiF "$pat" "$TMP_JSON"; then
    echo "FAIL: Double-blind leak detected for pattern '$pat'!" >&2
    grep -inF "$pat" "$TMP_JSON" >&2
    exit 1
  fi
done

echo "PASS: Zero author identity leaks found across REST & Storage reviewer probes."
