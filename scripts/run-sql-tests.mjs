#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const projectRef = process.env.SUPABASE_PROJECT_REF || 'hmpckzqovluegqlbkkfv';
const testDir = path.resolve('supabase/tests/database');
const tmpDir = path.resolve('.agent-logs/sql-tests');
fs.mkdirSync(tmpDir, { recursive: true });

function transformTestSql(rawSql) {
  let sql = rawSql.replace(/\r\n/g, '\n');

  // Convert `<select ...> \gset` statements into transaction-local GUC assignments
  // Match from the start of a top-level SELECT statement up to `\gset`
  const lines = sql.split('\n');
  const outLines = [];
  let collecting = false;
  let buf = [];

  for (const line of lines) {
    const trimmed = line.trim();
    if (!collecting && /^select\b/i.test(trimmed) && !trimmed.endsWith(';')) {
      // Might be multiline; wait until either `;` or `\gset`
      collecting = true;
      buf = [line];
      if (/\\gset\s*$/i.test(trimmed)) {
        outLines.push(emitGsetBlock(buf.join('\n')));
        collecting = false;
        buf = [];
      }
      continue;
    }

    if (collecting) {
      buf.push(line);
      if (/\\gset\s*$/i.test(trimmed)) {
        outLines.push(emitGsetBlock(buf.join('\n')));
        collecting = false;
        buf = [];
      } else if (trimmed.endsWith(';') && !trimmed.includes('$$')) {
        // Wait: could be inside $$...$$; only flush if balanced $$
        const joined = buf.join('\n');
        const ddCount = (joined.match(/\$\$/g) || []).length;
        if (ddCount % 2 === 0) {
          outLines.push(joined);
          collecting = false;
          buf = [];
        }
      }
      continue;
    }

    if (/\\gset\s*$/i.test(trimmed)) {
      outLines.push(emitGsetBlock(line));
    } else {
      outLines.push(line);
    }
  }
  if (buf.length > 0) {
    outLines.push(buf.join('\n'));
  }

  sql = outLines.join('\n');

  // Replace psql variable interpolations `:'var_name'`
  // Keep text when explicitly cast or compared with `->>` text operator; otherwise cast known UUID vars to ::uuid.
  const uuidVars = new Set([
    'ev_id', 'ev_x', 'ev_y', 'sub_id', 'sub1', 'sub_org',
    'ra2', 'ra3', 'ra_m2', 'ra_m3', 'deadline_event_id',
  ]);
  sql = sql.replace(/(payload->>'[^']+'\s*=\s*)?:'([A-Za-z_][A-Za-z0-9_]*)'(::[A-Za-z0-9_]+)?/g, (m, lhs, name, cast) => {
    const expr = `current_setting('r6_test.${name}', true)`;
    if (lhs) {
      return `${lhs}${expr}`;
    }
    if (cast) {
      return `${expr}${cast}`;
    }
    if (uuidVars.has(name)) {
      return `${expr}::uuid`;
    }
    return expr;
  });

  // Replace `select * from finish();` with summary JSON before rollback
  sql = sql.replace(
    /select\s+\*\s+from\s+finish\(\)\s*;/gi,
    `select jsonb_build_object(
  'failed', extensions.num_failed(),
  'diag', (select coalesce(jsonb_agg(f), '[]'::jsonb) from extensions.finish() f)
) as tap_summary;`
  );

  return `set search_path to public, extensions;\n${sql}\n`;
}

function emitGsetBlock(stmt) {
  const clean = stmt.replace(/\\gset\s*$/i, '').trim().replace(/;$/, '');
  return `do $$ declare _j jsonb; _k text; _v text; begin
  select to_jsonb(_t) into _j from (
    ${clean}
  ) _t limit 1;
  if _j is not null then
    for _k, _v in select key, value from jsonb_each_text(_j) loop
      perform set_config('r6_test.' || _k, coalesce(_v, ''), true);
    end loop;
  end if;
end $$;`;
}

function extractSummary(stdout) {
  const idx = stdout.indexOf('{');
  if (idx === -1) return null;
  // Find last JSON object in output
  const lastIdx = stdout.lastIndexOf('{\n  "boundary"');
  const slice = lastIdx >= 0 ? stdout.slice(lastIdx) : stdout.slice(idx);
  try {
    return JSON.parse(slice);
  } catch {
    return null;
  }
}

const files = fs.readdirSync(testDir).filter((f) => f.endsWith('.test.sql')).sort();
if (files.length === 0) {
  console.error('No .test.sql files found in', testDir);
  process.exit(1);
}

let failures = 0;
for (const file of files) {
  const raw = fs.readFileSync(path.join(testDir, file), 'utf8');
  const transformed = transformTestSql(raw);
  const tmpFile = path.join(tmpDir, file);
  fs.writeFileSync(tmpFile, transformed, 'utf8');

  const res = spawnSync(
    'supabase',
    ['db', 'query', `--remote=${projectRef}`, '--yes', '-f', tmpFile],
    { encoding: 'utf8', shell: true }
  );

  if (res.status !== 0) {
    console.error(`FAIL ${file}: command exited ${res.status}`);
    console.error(res.stdout);
    console.error(res.stderr);
    failures++;
    continue;
  }

  const parsed = extractSummary(res.stdout);
  const row = parsed?.rows?.[0]?.tap_summary;
  if (!row || typeof row.failed !== 'number') {
    console.error(`FAIL ${file}: unexpected output:\n${res.stdout}`);
    failures++;
    continue;
  }

  if (row.failed > 0) {
    console.error(`FAIL ${file}: ${row.failed} assertion(s) failed`, row.diag);
    failures++;
  } else {
    console.log(`PASS ${file}`);
  }
}

if (failures > 0) {
  console.error(`\n${failures} SQL test file(s) failed.`);
  process.exit(1);
}
console.log(`\nAll ${files.length} SQL test files passed!`);
