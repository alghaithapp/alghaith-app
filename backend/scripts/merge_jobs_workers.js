/**
 * دمج تنظيف منازل + عامل تحميل وتنزيل → الوظائف والعمال
 * cleaner / loading_worker → jobs_workers
 */
require('dotenv').config({ path: require('path').join(__dirname, '..', '.env') });
const { assertSupabaseAdmin } = require('../supabase_repo/common');

const FROM_IDS = ['cleaner', 'loading_worker'];
const TO_ID = 'jobs_workers';
const TO_LABEL = 'الوظائف والعمال';

function patchInfo(info, toId) {
  const next = info && typeof info === 'object' ? { ...info } : {};
  if (FROM_IDS.includes(String(next.professionId || '').trim())) {
    next.professionId = toId;
  }
  if (FROM_IDS.includes(String(next.profession_id || '').trim())) {
    next.profession_id = toId;
  }
  return next;
}

async function migrateMerchantProfiles(supabase) {
  let total = 0;
  for (const from of FROM_IDS) {
    const { data, error } = await supabase
      .from('merchant_profiles')
      .select('phone, professional_category_id, service_sub_category, professional_info')
      .eq('professional_category_id', from);
    if (error) throw new Error(`merchant_profiles select ${from}: ${error.message}`);
    for (const row of data || []) {
      const info = patchInfo(row.professional_info, TO_ID);
      const payload = {
        professional_category_id: TO_ID,
        professional_info: info,
      };
      if (FROM_IDS.includes(String(row.service_sub_category || '').trim())) {
        payload.service_sub_category = TO_ID;
      }
      const { error: upErr } = await supabase
        .from('merchant_profiles')
        .update(payload)
        .eq('phone', row.phone);
      if (upErr) throw new Error(`merchant_profiles update ${row.phone}: ${upErr.message}`);
      total += 1;
    }
  }
  for (const from of FROM_IDS) {
    const { data, error } = await supabase
      .from('merchant_profiles')
      .select('phone, professional_category_id, service_sub_category, professional_info')
      .eq('service_sub_category', from);
    if (error) throw new Error(`merchant_profiles sub select ${from}: ${error.message}`);
    for (const row of data || []) {
      const current = String(row.professional_category_id || '').trim();
      if (current && current !== from && current !== TO_ID) continue;
      const info = patchInfo(row.professional_info, TO_ID);
      const { error: upErr } = await supabase
        .from('merchant_profiles')
        .update({
          professional_category_id: TO_ID,
          service_sub_category: TO_ID,
          professional_info: info,
        })
        .eq('phone', row.phone);
      if (upErr) throw new Error(`merchant_profiles sub update ${row.phone}: ${upErr.message}`);
      total += 1;
    }
  }
  return total;
}

async function migrateCustomerProfessionals(supabase) {
  let total = 0;
  for (const table of ['customer_professional_profiles', 'customer_professionals']) {
    for (const from of FROM_IDS) {
      try {
        const { data, error } = await supabase
          .from(table)
          .select('id, profession_id, professional_info')
          .eq('profession_id', from);
        if (error) {
          if (/relation|does not exist|42P01|PGRST205|schema cache/i.test(error.message || '')) continue;
          throw error;
        }
        for (const row of data || []) {
          const info = patchInfo(row.professional_info, TO_ID);
          const { error: upErr } = await supabase
            .from(table)
            .update({ profession_id: TO_ID, professional_info: info })
            .eq('id', row.id);
          if (upErr) throw upErr;
          total += 1;
        }
      } catch (err) {
        if (/relation|does not exist|42P01|PGRST205|schema cache/i.test(String(err?.message || ''))) continue;
        throw err;
      }
    }
  }
  return total;
}

async function migratePlatformSettings(supabase) {
  try {
    const { data, error } = await supabase
      .from('platform_settings')
      .select('key, value')
      .eq('key', 'professionalCategories')
      .maybeSingle();
    if (error) {
      if (/relation|does not exist|PGRST205|schema cache/i.test(error.message || '')) return 0;
      throw error;
    }
    if (!data?.value) return 0;
    const raw = typeof data.value === 'string' ? JSON.parse(data.value) : data.value;
    const items = Array.isArray(raw?.items) ? raw.items : Array.isArray(raw) ? raw : null;
    if (!items) return 0;

    const next = [];
    let changed = false;
    let hasTarget = false;
    for (const item of items) {
      const id = String(item?.id || '').trim();
      if (FROM_IDS.includes(id)) {
        changed = true;
        continue;
      }
      if (id === TO_ID) {
        hasTarget = true;
        next.push({
          ...item,
          id: TO_ID,
          labelAr: TO_LABEL,
          label_ar: TO_LABEL,
          labelEn: item.labelEn || item.label_en || 'Jobs & Workers',
        });
        continue;
      }
      next.push(item);
    }
    if (!hasTarget) {
      next.push({
        id: TO_ID,
        labelAr: TO_LABEL,
        labelEn: 'Jobs & Workers',
        enabled: true,
        builtin: true,
      });
      changed = true;
    }
    if (!changed) return 0;

    const payload = Array.isArray(raw?.items)
      ? { ...raw, items: next, updatedAt: new Date().toISOString() }
      : next;
    const { error: upErr } = await supabase
      .from('platform_settings')
      .update({ value: payload })
      .eq('key', 'professionalCategories');
    if (upErr) throw upErr;
    return 1;
  } catch (err) {
    if (/relation|does not exist|PGRST205|schema cache/i.test(String(err?.message || ''))) return 0;
    throw err;
  }
}

async function main() {
  const supabase = assertSupabaseAdmin();
  const merchants = await migrateMerchantProfiles(supabase);
  const customers = await migrateCustomerProfessionals(supabase);
  const settings = await migratePlatformSettings(supabase);
  console.log(
    JSON.stringify(
      {
        ok: true,
        to: TO_ID,
        merchantsUpdated: merchants,
        customersUpdated: customers,
        settingsUpdated: settings,
      },
      null,
      2,
    ),
  );
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
