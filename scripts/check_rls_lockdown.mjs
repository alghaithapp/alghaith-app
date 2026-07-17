/**
 * يفشل إن وُجد CREATE TABLE في supabase/ بدون ذكر الجدول في harden_production_rls*.sql
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const supabaseDir = path.join(root, 'supabase');

const hardenFiles = ['harden_production_rls.sql', 'harden_production_rls_v2.sql']
  .map((name) => path.join(supabaseDir, name))
  .filter((p) => fs.existsSync(p));

const harden = hardenFiles.map((p) => fs.readFileSync(p, 'utf8')).join('\n').toLowerCase();

const createTableRe = /create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z0-9_]+)/gi;
const missing = [];
const seen = new Set();

for (const file of fs.readdirSync(supabaseDir).filter((f) => f.endsWith('.sql'))) {
  if (file.startsWith('harden_production_rls')) continue;
  const body = fs.readFileSync(path.join(supabaseDir, file), 'utf8');
  let match;
  while ((match = createTableRe.exec(body)) !== null) {
    const table = match[1].toLowerCase();
    const key = `${file}:${table}`;
    if (seen.has(key)) continue;
    seen.add(key);
    const lockedInHarden =
      harden.includes(`'${table}'`) || harden.includes(`public.${table}`);
    const lockedInFile =
      /enable\s+row\s+level\s+security/i.test(body) &&
      body.toLowerCase().includes(table);
    if (!lockedInHarden && !lockedInFile) {
      missing.push(`${file}: ${table}`);
    }
  }
}

if (missing.length) {
  console.error('Tables missing RLS lockdown mention:');
  for (const row of missing) console.error(`  - ${row}`);
  console.error('Add them to supabase/harden_production_rls_v2.sql');
  process.exit(1);
}

console.log('RLS lockdown check OK');
