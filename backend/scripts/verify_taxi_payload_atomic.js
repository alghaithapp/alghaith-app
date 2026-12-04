#!/usr/bin/env node
/**
 * يتحقّق من تركيب دوال الذرّية لتكسي على قاعدة Supabase — بدون أي كتابة بيانات.
 *
 * الاستخدام (بعد تنفيذ supabase/20261110_taxi_payload_atomic.sql):
 *   node scripts/verify_taxi_payload_atomic.js
 *
 * الطريقة: نستدعي كل دالة بمعرّف طلب غير موجود، فنتوقع خطأ REQUEST_NOT_FOUND
 * (يثبت أن الدالة موجودة وقابلة للنداء بصلاحية service_role) دون لمس أي صف.
 */
const path = require('path');

require('dotenv').config({ path: path.join(__dirname, '..', '.env') });

const { createClient } = require('@supabase/supabase-js');

const PROBE_ID = '__verify_taxi_payload_atomic__';

function line(ok, name, detail) {
  const mark = ok ? '✅' : '❌';
  console.log(`${mark} ${name}${detail ? ` — ${detail}` : ''}`);
  return ok;
}

async function main() {
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) {
    console.error('SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY غير مضبوطة في backend/.env');
    process.exit(1);
  }

  const supabase = createClient(url, key, { auth: { persistSession: false } });
  let failed = 0;

  // 1) دالة المسافة: قيمة متوقعة لحساب معروف (~44.6 كم بين بغداد وكربلاء).
  {
    const { data, error } = await supabase.rpc('taxi_haversine_km', {
      p_lat1: 33.3152,
      p_lng1: 44.3661,
      p_lat2: 32.6191,
      p_lng2: 44.0361,
    });
    const km = Number(data);
    const ok = !error && Number.isFinite(km) && km > 70 && km < 95;
    if (!ok) failed += 1;
    line(ok, 'taxi_haversine_km', error ? error.message : `${km} كم`);
    if (error) console.error('   ↳ نفّذ supabase/20261110_taxi_payload_atomic.sql أولاً.');
  }

  // 2) تحديث الموقع: يجب أن يرمي REQUEST_NOT_FOUND لمعرّف غير موجود.
  {
    const { error } = await supabase.rpc('taxi_apply_driver_location', {
      p_request_id: PROBE_ID,
      p_lat: 32.9267429,
      p_lng: 44.7688886,
    });
    const ok = /REQUEST_NOT_FOUND/i.test(String(error?.message || ''));
    if (!ok) failed += 1;
    line(ok, 'taxi_apply_driver_location', error?.message || 'بدون خطأ متوقع!');
  }

  // 3) انتقال الحالة: نفس المنطق.
  {
    const { error } = await supabase.rpc('taxi_apply_status_transition', {
      p_request_id: PROBE_ID,
      p_expected_status: 'picked_up',
      p_status_key: 'completed',
      p_patch: {},
    });
    const ok = /REQUEST_NOT_FOUND/i.test(String(error?.message || ''));
    if (!ok) failed += 1;
    line(ok, 'taxi_apply_status_transition', error?.message || 'بدون خطأ متوقع!');
  }

  // 4) الدمج الجزئي: معرّف غير موجود ⇒ null بلا خطأ.
  {
    const { data, error } = await supabase.rpc('taxi_merge_request_payload', {
      p_request_id: PROBE_ID,
      p_patch: { __probe: true },
    });
    const ok = !error && data === null;
    if (!ok) failed += 1;
    line(ok, 'taxi_merge_request_payload', error?.message || `returned=${JSON.stringify(data)}`);
  }

  console.log('');
  if (failed > 0) {
    console.error(`فشل ${failed} فحص/فحوص — طبّق الهجرة ثم أعد التشغيل.`);
    process.exit(1);
  }
  console.log('كل دوال الذرّية مركّبة وتعمل. الخادم سيتحوّل إليها تلقائياً.');
}

main().catch((error) => {
  console.error('verify failed:', error?.message || error);
  process.exit(1);
});
