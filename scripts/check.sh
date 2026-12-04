#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p .agent-logs

echo "==> 1/5 Flutter analyze"
(cd app && flutter analyze --no-pub)

echo "==> 2/5 Flutter tests"
(cd app && flutter test --no-pub)

echo "==> 3/5 Supabase pgTAP tests"
supabase test db

echo "==> 4/5 Secret leakage check on app/build/web and web-public"
FORBIDDEN_PATTERNS=("service_role" "sb_secret_" "SERVICE_ROLE_KEY")
if [[ -f supabase/.env ]]; then
  HMAC_VAL="$(grep -E '^GATEWAY_HMAC_SECRET=' supabase/.env | head -n1 | cut -d'=' -f2- | tr -d '\r' || true)"
  if [[ -n "${HMAC_VAL}" ]]; then
    FORBIDDEN_PATTERNS+=("${HMAC_VAL}")
  fi
  SR_VAL="$(grep -E '^SERVICE_ROLE_KEY=' supabase/.env | head -n1 | cut -d'=' -f2- | tr -d '\r' || true)"
  if [[ -n "${SR_VAL}" ]]; then
    FORBIDDEN_PATTERNS+=("${SR_VAL}")
  fi
fi

SCAN_DIRS=()
[[ -d app/build/web ]] && SCAN_DIRS+=("app/build/web")
[[ -d web-public ]] && SCAN_DIRS+=("web-public")

if [[ ${#SCAN_DIRS[@]} -gt 0 ]]; then
  for pat in "${FORBIDDEN_PATTERNS[@]}"; do
    if grep -rnF -- "${pat}" "${SCAN_DIRS[@]}" >/dev/null 2>&1; then
      echo "ERROR: Forbidden secret pattern '${pat}' found in built web/public assets!" >&2
      grep -rnF -- "${pat}" "${SCAN_DIRS[@]}" >&2 || true
      exit 1
    fi
  done
fi

echo "==> 5/5 Public schema privileges report -> .agent-logs/privileges.txt"
DB_CONTAINER="supabase_db_Manifestations_scientifiques"
docker exec "${DB_CONTAINER}" psql -U postgres -d postgres -X -A -t -c "
SELECT '--- VIEWS IN PUBLIC ---'
UNION ALL
SELECT table_schema || '.' || table_name || ' | ' || grantee || ' | ' || privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name IN (SELECT table_name FROM information_schema.views WHERE table_schema = 'public')
  AND grantee IN ('PUBLIC', 'anon', 'authenticated', 'service_role')
UNION ALL
SELECT '--- TABLES IN PUBLIC ---'
UNION ALL
SELECT table_schema || '.' || table_name || ' | ' || grantee || ' | ' || string_agg(privilege_type, ',' ORDER BY privilege_type)
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name NOT IN (SELECT table_name FROM information_schema.views WHERE table_schema = 'public')
  AND grantee IN ('PUBLIC', 'anon', 'authenticated', 'service_role')
GROUP BY table_schema, table_name, grantee
UNION ALL
SELECT '--- FUNCTIONS IN PUBLIC ---'
UNION ALL
SELECT p.pronamespace::regnamespace::text || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ') | ' || r.rolname || ' | EXECUTE'
FROM pg_proc p
CROSS JOIN (SELECT rolname FROM pg_roles WHERE rolname IN ('anon', 'authenticated', 'service_role') UNION ALL SELECT 'PUBLIC') r
WHERE p.pronamespace = 'public'::regnamespace
  AND (
    (r.rolname = 'PUBLIC' AND has_function_privilege('public', p.oid, 'EXECUTE'))
    OR (r.rolname <> 'PUBLIC' AND has_function_privilege(r.rolname, p.oid, 'EXECUTE'))
  )
ORDER BY 1;
" > .agent-logs/privileges.txt

echo "All gates passed. Privileges report written to .agent-logs/privileges.txt"
