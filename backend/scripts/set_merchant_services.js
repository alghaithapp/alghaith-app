#!/usr/bin/env node
/**
 * ÙŠØ¨Ø¯Ù‘Ù„ Ø®Ø¯Ù…Ø§Øª Ù…ØªØ¬Ø± Ù„Ø®Ø¯Ù…Ø©: ÙŠÙ…Ù†Ø­ Ø®Ø¯Ù…ØªÙŠÙ† ÙˆÙŠÙˆÙ‚Ù/ÙŠØ­Ø°Ù ØºÙŠØ±Ù‡Ø§.
 *
 * Ø§Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù…: node scripts/set_merchant_services.js <phone> <service1,service2,...> [activeService]
 * Ù…Ø«Ø§Ù„:     node scripts/set_merchant_services.js +9647702843487 bazar_ghaith,restaurant restaurant
 *
 * Steps (mirror the app's own logic):
 *  1) merchant_profiles.service_ids        â† Ù‚Ø§Ø¦Ù…Ø© Ø§Ù„Ø®Ø¯Ù…Ø§Øª Ø§Ù„Ù…Ø¹Ø±ÙˆØ¶Ø© ÙÙŠ Ø§Ù„ØªØ·Ø¨ÙŠÙ‚
 *  2) active/primary_service_id            â† Ø§Ù„Ø®Ø¯Ù…Ø© Ø§Ù„Ù†Ø´Ø·Ø©
 *  3) merchant_service_profiles             â† ÙŠØ­Ø°Ù ØµÙÙˆÙ Ø§Ù„Ø®Ø¯Ù…Ø§Øª Ø§Ù„ØªÙŠ Ø£Ø®Ø±Ø¬Ù†Ø§Ù‡Ø§
 *     (deleteMerchantServiceProfile ÙŠØ­Ø°Ù (phone, service_id, service_sub_category))
 *
 * dry-run Ø§ÙØªØ±Ø§Ø¶ÙŠ: Ø£Ø¶Ù --apply Ù„Ù„ØªÙ†ÙÙŠØ° ÙØ¹Ù„ÙŠØ§Ù‹.
 */
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
if (!process.env.SUPABASE_URL) {
  require('dotenv').config({ path: 'C:/New folder/alghaith-app/backend/.env' });
}
const { createClient } = require('@supabase/supabase-js');
const supabase = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const APPLY = process.argv.includes('--apply');

async function main() {
  const phone = String(process.argv[2] || '').trim();
  const wanted = String(process.argv[3] || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
  const active = String(process.argv[4] || wanted[0] || '').trim();

  if (!phone || wanted.length === 0) {
    throw new Error('Usage: node scripts/set_merchant_services.js <phone> <svc1,svc2,...> [active] [--apply]');
  }
  if (!wanted.includes(active)) {
    throw new Error(`active service "${active}" must be one of: ${wanted.join(', ')}`);
  }

  const { data: profile, error } = await supabase
    .from('merchant_profiles')
    .select('phone, store_name, service_ids, primary_service_id, active_service_id, service_enabled')
    .eq('phone', phone)
    .maybeSingle();
  if (error) throw new Error(error.message);
  if (!profile) throw new Error(`No merchant_profiles row for ${phone}`);

  const before = Array.isArray(profile.service_ids) ? profile.service_ids : [];
  const removed = before.filter((s) => !wanted.includes(s));
  const added = wanted.filter((s) => !before.includes(s));

  console.log('=== PLAN ===');
  console.log('store            :', profile.store_name);
  console.log('service_ids before:', JSON.stringify(before));
  console.log('service_ids after :', JSON.stringify(wanted));
  console.log('added            :', added.length ? added.join(', ') : '(none)');
  console.log('removed          :', removed.length ? removed.join(', ') : '(none)');
  console.log('active_service_id:', profile.active_service_id, '->', active);
  console.log('mode             :', APPLY ? 'APPLY' : 'DRY-RUN');

  if (!APPLY) {
    console.log('\nDry run only. Re-run with --apply to write.');
    return;
  }

  // 1) service_ids + active/primary + service_enabled
  const enabledMap = { ...(profile.service_enabled || {}) };
  for (const id of wanted) enabledMap[id] = true;
  for (const id of removed) delete enabledMap[id];

  const patch = {
    service_ids: wanted,
    service_enabled: enabledMap,
    active_service_id: active,
    primary_service_id: active,
    updated_at: new Date().toISOString(),
  };
  const { error: upErr } = await supabase
    .from('merchant_profiles')
    .update(patch)
    .eq('phone', phone);
  if (upErr) throw new Error(`merchant_profiles update failed: ${upErr.message}`);
  console.log('\n[ok] merchant_profiles updated');

  // 2) Ø­Ø°Ù ØµÙÙˆÙ Ø§Ù„Ø®Ø¯Ù…Ø§Øª Ø§Ù„Ù…ÙØ®Ø±ÙŽØ¬Ø© (Ù†ÙØ³ Ø³Ù„ÙˆÙƒ deleteMerchantServiceProfile)
  for (const serviceId of removed) {
    const { data: rows, error: listErr } = await supabase
      .from('merchant_service_profiles')
      .select('service_sub_category, restaurant_category')
      .eq('phone', phone)
      .eq('service_id', serviceId);
    if (listErr) throw new Error(`list ${serviceId} failed: ${listErr.message}`);
    for (const row of rows || []) {
      const { error: delErr } = await supabase
        .from('merchant_service_profiles')
        .delete()
        .eq('phone', phone)
        .eq('service_id', serviceId)
        .eq('service_sub_category', row.service_sub_category || '');
      if (delErr) throw new Error(`delete ${serviceId} failed: ${delErr.message}`);
      console.log(
        `[ok] deleted merchant_service_profiles row: service=${serviceId} sub="${row.service_sub_category || ''}"`,
      );
    }
  }

  // 3) Ø¹Ø±Ø¶ Ù…Ø§ ØªØ¨Ù‚Ù‰
  const { data: after } = await supabase
    .from('merchant_service_profiles')
    .select('service_id, service_sub_category, restaurant_category, is_approved')
    .eq('phone', phone)
    .order('service_id');
  console.log('\nremaining merchant_service_profiles rows:');
  for (const r of after || []) {
    console.log(
      ` - ${r.service_id} | sub="${r.service_sub_category || ''}" | cat=${r.restaurant_category || '-'} | approved=${r.is_approved}`,
    );
  }
}

main().catch((error) => {
  console.error('FAILED:', error?.message || error);
  process.exit(1);
});
