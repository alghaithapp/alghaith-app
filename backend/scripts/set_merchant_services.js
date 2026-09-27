#!/usr/bin/env node
/**
 * يبدّل خدمات متجر لخدمة: يمنح خدمتين ويوقف/يحذف غيرها.
 *
 * الاستخدام: node scripts/set_merchant_services.js <phone> <service1,service2,...> [activeService]
 * مثال:     node scripts/set_merchant_services.js +9647702843487 bazar_ghaith,restaurant restaurant
 *
 * Steps (mirror the app's own logic):
 *  1) merchant_profiles.service_ids        ← قائمة الخدمات المعروضة في التطبيق
 *  2) active/primary_service_id            ← الخدمة النشطة
 *  3) merchant_service_profiles             ← يحذف صفوف الخدمات التي أخرجناها
 *     (deleteMerchantServiceProfile يحذف (phone, service_id, service_sub_category))
 *
 * dry-run افتراضي: أضف --apply للتنفيذ فعلياً.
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
    .select('phone, store_name, service_ids, primary_service_id, active_service_id')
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

  // 1) service_ids + active/primary
  const patch = {
    service_ids: wanted,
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

  // 2) حذف صفوف الخدمات المُخرَجة (نفس سلوك deleteMerchantServiceProfile)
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

  // 3) عرض ما تبقى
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
