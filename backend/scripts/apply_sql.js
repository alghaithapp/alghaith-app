#!/usr/bin/env node
/**
 * يطبّق مخطط SQL على قاعدة Supabase.
 *
 * الاستخدام:
 *   node scripts/apply_sql.js 20260927_dedup_notifications
 *
 * المطلوب في backend/.env:
 *   SUPABASE_DB_PASSWORD=...   (أو DATABASE_URL كاملاً)
 *   أو أن يمرر مسار المخطط كوسيط ثانٍ:
 *   node scripts/apply_sql.js 20260927_dedup_notifications ./supabase/custom.sql
 *
 * ملاحظة: هذا السكربت للأمان فقط (DDL). يعرض/packages الشغّالة (backend/) هي
 * التي تحتاج إعادة نشر لالتقاط تغييرات JS.
 */
const fs = require('fs');
const path = require('path');

require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
// Fallback: this worktree has no backend/.env, but the main checkout does.
if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
  require('dotenv').config({ path: 'C:/New folder/alghaith-app/backend/.env' });
}

function normalizeSupabaseUrl(url) {
  let normalized = String(url || '').trim();
  if (normalized.endsWith('/rest/v1/')) normalized = normalized.slice(0, -'/rest/v1/'.length);
  else if (normalized.endsWith('/rest/v1')) normalized = normalized.slice(0, -'/rest/v1'.length);
  while (normalized.endsWith('/')) normalized = normalized.slice(0, -1);
  return normalized;
}

function projectRefFromUrl(url) {
  const host = new URL(normalizeSupabaseUrl(url)).hostname;
  return host.split('.')[0];
}

function buildConnectionString() {
  if (process.env.DATABASE_URL) return process.env.DATABASE_URL;

  const password = process.env.SUPABASE_DB_PASSWORD;
  const supabaseUrl = normalizeSupabaseUrl(process.env.SUPABASE_URL);
  if (!password || !supabaseUrl) {
    throw new Error(
      'أضف SUPABASE_DB_PASSWORD أو DATABASE_URL إلى backend/.env (من Supabase → Settings → Database).',
    );
  }

  const ref = projectRefFromUrl(supabaseUrl);
  const encoded = encodeURIComponent(password);
  return `postgresql://postgres:${encoded}@db.${ref}.supabase.co:5432/postgres`;
}

async function main() {
  const name = String(process.argv[2] || '').trim();
  if (!name) {
    throw new Error('Usage: node scripts/apply_sql.js <migration-file-name-without-.sql>');
  }
  const sqlPath = path.join(__dirname, '..', '..', 'supabase', `${name}.sql`);
  if (!fs.existsSync(sqlPath)) {
    throw new Error(`SQL file not found: ${sqlPath}`);
  }
  const sql = fs.readFileSync(sqlPath, 'utf8');
  const supabaseUrl = normalizeSupabaseUrl(process.env.SUPABASE_URL);
  const serviceKey = String(process.env.SUPABASE_SERVICE_ROLE_KEY || '').trim();
  if (!supabaseUrl || !serviceKey) {
    throw new Error('SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required.');
  }

  const { createClient } = require('@supabase/supabase-js');
  const client = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  console.log(`Migration: supabase/${name}.sql`);
  console.log(`Statements: ${sql.split(';').length - 1}\n`);
  console.log('Current production state:');
  const before = await inspectState(client);
  console.log(JSON.stringify(before, null, 2));

  const needsPassword = !process.env.DATABASE_URL && !process.env.SUPABASE_DB_PASSWORD;
  if (needsPassword) {
    console.log(
      '\nThis migration needs DDL (DELETE / CREATE UNIQUE INDEX), which the Supabase\n' +
        'REST API cannot execute. To apply it, do ONE of:\n' +
        '  1) Supabase Dashboard -> SQL Editor -> paste the file -> Run\n' +
        '  2) Add SUPABASE_DB_PASSWORD to backend/.env, then re-run this script\n' +
        '  3) psql "$DATABASE_URL" -f supabase/' + name + '.sql',
    );
    return;
  }

  const { Client } = require('pg');
  const db = new Client({
    connectionString: buildConnectionString(),
    ssl: { rejectUnauthorized: false },
  });
  console.log('\nApplying via direct connection ...');
  await db.connect();
  try {
    await db.query(sql);
    const { rows } = await db.query(`
      select indexname from pg_indexes
      where schemaname = 'public'
        and indexname in (
          'uq_user_notifications_phone_event_key',
          'uq_admin_notifications_taxi_request'
        )
      order by indexname
    `);
    console.log('Applied. Unique indexes present:', rows.map((r) => r.indexname));
  } finally {
    await db.end();
  }
}

async function inspectState(client) {
  const out = {};
  try {
    const { count } = await client
      .from('user_notifications')
      .select('*', { count: 'exact', head: true });
    out.userNotificationsTotal = count ?? null;
  } catch (error) {
    out.userNotificationsTotal = `error: ${error.message}`;
  }
  try {
    const { count } = await client
      .from('admin_notifications')
      .select('*', { count: 'exact', head: true })
      .eq('type', 'taxi_request');
    out.adminTaxiNotificationsTotal = count ?? null;
  } catch (error) {
    out.adminTaxiNotificationsTotal = `error: ${error.message}`;
  }
  return out;
}

main().catch((error) => {
  console.error('FAILED:', error?.message || error);
  process.exit(1);
});
