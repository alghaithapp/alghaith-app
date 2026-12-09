const { v4: uuidv4 } = require('uuid');
const { assertSupabaseAdmin, nowIso } = require('./common');

async function insertOutboxRow(row) {
  const supabase = assertSupabaseAdmin();
  const payload = {
    id: row.id || uuidv4(),
    event_key: String(row.event_key || row.eventKey || '').trim(),
    audience_role: String(row.audience_role || row.audienceRole || 'customer').trim(),
    target_phone: row.target_phone || row.targetPhone || null,
    fcm_tokens: Array.isArray(row.fcm_tokens || row.fcmTokens)
      ? row.fcm_tokens || row.fcmTokens
      : [],
    title: String(row.title || 'الغيث').trim(),
    body: String(row.body || '').trim(),
    data: row.data && typeof row.data === 'object' ? row.data : {},
    // 'processing' = محجوز لمن أدخله (إرسال فوري) حتى لا يلتقطه المُستطلع ويرسله ثانية.
    status: row.status === 'processing' ? 'processing' : 'pending',
    attempts: 0,
    scheduled_at: row.scheduled_at || row.scheduledAt || nowIso(),
    created_at: nowIso(),
    updated_at: nowIso(),
  };
  const { data, error } = await supabase
    .from('notification_outbox')
    .insert(payload)
    .select()
    .single();
  if (error) throw new Error(error.message);
  return data;
}

async function claimPendingOutboxBatch(limit = 25) {
  const supabase = assertSupabaseAdmin();
  const { data: rows, error } = await supabase
    .from('notification_outbox')
    .select('*')
    .eq('status', 'pending')
    .lte('scheduled_at', nowIso())
    .order('scheduled_at', { ascending: true })
    .limit(limit);
  if (error) throw new Error(error.message);
  if (!rows?.length) return [];

  const ids = rows.map((row) => row.id);
  // نُرجع فقط ما حجزناه فعلاً: صف حجزه عامل آخر بين القراءة والتحديث لا يُرسل مرتين.
  const { data: claimed, error: updateError } = await supabase
    .from('notification_outbox')
    .update({ status: 'processing', updated_at: nowIso() })
    .eq('status', 'pending')
    .in('id', ids)
    .select();
  if (updateError) throw new Error(updateError.message);
  return claimed || [];
}

/**
 * صفوف بقيت «قيد المعالجة» لأن الخادم توقف أثناء الإرسال (نشر/إعادة تشغيل).
 * الحديثة تعود للانتظار لتُرسل، والقديمة جداً تُغلق حتى لا يصل إشعار فات وقته.
 */
async function releaseStaleOutboxRows({ staleMs = 2 * 60_000, maxAgeMs = 30 * 60_000 } = {}) {
  const supabase = assertSupabaseAdmin();
  const now = Date.now();
  const staleBefore = new Date(now - staleMs).toISOString();
  const tooOldBefore = new Date(now - maxAgeMs).toISOString();

  const { data: expired, error: expireError } = await supabase
    .from('notification_outbox')
    .update({ status: 'failed', last_error: 'stale_processing', updated_at: nowIso() })
    .eq('status', 'processing')
    .lt('updated_at', staleBefore)
    .lt('created_at', tooOldBefore)
    .select('id');
  if (expireError) throw new Error(expireError.message);

  const { data: released, error: releaseError } = await supabase
    .from('notification_outbox')
    .update({ status: 'pending', scheduled_at: nowIso(), updated_at: nowIso() })
    .eq('status', 'processing')
    .lt('updated_at', staleBefore)
    .select('id');
  if (releaseError) throw new Error(releaseError.message);

  return { released: released?.length || 0, expired: expired?.length || 0 };
}

async function markOutboxSent(id) {
  const supabase = assertSupabaseAdmin();
  await supabase
    .from('notification_outbox')
    .update({
      status: 'sent',
      sent_at: nowIso(),
      updated_at: nowIso(),
      last_error: null,
    })
    .eq('id', id);
}

async function markOutboxFailed(id, message, attempts, { final = false } = {}) {
  const supabase = assertSupabaseAdmin();
  const nextAttempts = Number(attempts || 0) + 1;
  // final: لا فائدة من إعادة المحاولة (كل التوكنات ميتة مثلاً).
  const retry = !final && nextAttempts < 5;
  await supabase
    .from('notification_outbox')
    .update({
      status: retry ? 'pending' : 'failed',
      attempts: nextAttempts,
      last_error: String(message || '').slice(0, 500),
      scheduled_at: retry
        ? new Date(Date.now() + Math.min(nextAttempts * 30_000, 300_000)).toISOString()
        : nowIso(),
      updated_at: nowIso(),
    })
    .eq('id', id);
}

/**
 * حذف الإشعارات المنتهية (أُرسلت أو فشلت نهائياً) الأقدم من المدة المحددة:
 * لا فائدة منها بعد الإرسال، وكل صف يحمل توكنات الأجهزة فيكبر الجدول بلا داعٍ.
 */
async function purgeOldOutboxRows({ maxAgeMs = 14 * 24 * 60 * 60_000 } = {}) {
  const supabase = assertSupabaseAdmin();
  const before = new Date(Date.now() - maxAgeMs).toISOString();
  const { data, error } = await supabase
    .from('notification_outbox')
    .delete()
    .in('status', ['sent', 'failed'])
    .lt('created_at', before)
    .select('id');
  if (error) throw new Error(error.message);
  return data?.length || 0;
}

module.exports = {
  insertOutboxRow,
  purgeOldOutboxRows,
  claimPendingOutboxBatch,
  releaseStaleOutboxRows,
  markOutboxSent,
  markOutboxFailed,
};
