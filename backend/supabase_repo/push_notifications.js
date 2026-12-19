const {
  nowIso,
  getPhoneVariants,
  resolvePhoneKey,
  selectMany,
  assertSupabaseAdmin,
} = require('./common');
const {
  ensureAppUser,
} = require('./users');

// عدد التوكنات المحتفظ بها لكل رقم+منصة — القديم يبقى احتياطياً
// حتى يتأكد الخادم من لاغيته عبر FCM بدل حذفه فوراً.
const MAX_TOKENS_PER_PLATFORM = 3;

const PAGE_SIZE = 1000;
// قائمة in() الطويلة تتجاوز طول الرابط فيفشل الطلب (يفشل عند ~900 رقم).
const IN_CHUNK_SIZE = 200;
const CHUNK_CONCURRENCY = 4;

/**
 * Supabase يقطع كل select عند 1000 صف بصمت — نقرأ على صفحات مرتبة بعمود فريد.
 * @param {() => any} buildQuery استعلام جديد لكل صفحة (يجب أن يشمل keyColumn في الأعمدة)
 * @param {string} keyColumn
 */
async function selectAllRows(buildQuery, keyColumn) {
  const rows = [];
  let last = null;
  for (;;) {
    let query = buildQuery().order(keyColumn, { ascending: true }).limit(PAGE_SIZE);
    if (last !== null) query = query.gt(keyColumn, last);
    const { data, error } = await query;
    if (error) throw new Error(error.message);
    rows.push(...(data || []));
    if ((data || []).length < PAGE_SIZE) return rows;
    last = data[data.length - 1][keyColumn];
  }
}

/** يقسّم القائمة دفعات وينفّذ عدداً محدوداً منها بالتوازي. */
async function runInChunks(items, size, worker) {
  const chunks = [];
  for (let offset = 0; offset < items.length; offset += size) {
    chunks.push(items.slice(offset, offset + size));
  }
  const results = [];
  for (let i = 0; i < chunks.length; i += CHUNK_CONCURRENCY) {
    results.push(...(await Promise.all(chunks.slice(i, i + CHUNK_CONCURRENCY).map(worker))));
  }
  return results;
}

async function saveDeviceToken(phone, data = {}) {
  const phoneKey = await resolvePhoneKey(phone);
  // app_user يُنشأ عند تسجيل الدخول — نضمنه في الخلفية دون حجب مسار التوكن الساخن.
  void ensureAppUser(phoneKey).catch(() => {});
  const token = String(data.token ?? '').trim();
  if (!token) {
    throw new Error('Device token is required.');
  }
  const platform = String(data.platform ?? 'unknown').trim() || 'unknown';
  const supabase = assertSupabaseAdmin();

  // حذف هذا التوكن من أي حساب آخر (إن وجد)
  await supabase
    .from('device_tokens')
    .delete()
    .eq('token', token)
    .neq('phone', phoneKey);

  // upsert واحد بدل (select + update/insert): يخفض رحلات Supabase
  // من ~6 إلى 2، وكان هذا المسار يستهلك ~1.3 ثانية في كل تسجيل.
  const payload = {
    phone: phoneKey,
    token,
    platform,
    updated_at: nowIso(),
  };
  const { data: inserted, error } = await supabase
    .from('device_tokens')
    .upsert(payload, { onConflict: 'phone,token' })
    .select();
  if (error) throw new Error(error.message);
  const saved = Array.isArray(inserted) ? inserted[0] || null : inserted || null;

  // تنظيف التوكنات الزائدة في الخلفية — لا يُحجب الاستجابة.
  void pruneDeviceTokens(supabase, phoneKey, platform).catch(() => {});

  return saved;
}

// نحتفظ بآخر MAX_TOKENS_PER_PLATFORM توكنات فقط لكل رقم+منصة.
// لا نحذف القديم فوراً — يبقى احتياطياً حتى يتأكد الخادم من لاغيته.
async function pruneDeviceTokens(supabase, phoneKey, platform) {
  const phoneVariants = [...new Set(getPhoneVariants(phoneKey).filter(Boolean))];

  const recentBase = supabase.from('device_tokens').select('id');
  const recentFiltered =
    phoneVariants.length > 0
      ? recentBase.in('phone', phoneVariants)
      : recentBase.eq('phone', phoneKey);
  const { data: recent, error: listError } = await recentFiltered
    .eq('platform', platform)
    .order('updated_at', { ascending: false })
    .limit(MAX_TOKENS_PER_PLATFORM);
  if (listError) return;

  const keepIds = (recent || []).map((row) => row.id);
  if (keepIds.length >= MAX_TOKENS_PER_PLATFORM) {
    // مهلة أمان 24 ساعة: لا نحذف التوكنات القديمة فوراً — نحذف فقط
    // ما لم يُحدَّث خلال آخر 24 ساعة.
    const graceCutoff = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
    const pruneBase = supabase.from('device_tokens').delete();
    const pruneFiltered =
      phoneVariants.length > 0
        ? pruneBase.in('phone', phoneVariants)
        : pruneBase.eq('phone', phoneKey);
    const { error: pruneError } = await pruneFiltered
      .eq('platform', platform)
      .not('id', 'in', `(${keepIds.join(',')})`)
      .lt('updated_at', graceCutoff);
    if (pruneError) {
      console.error('device token prune error:', pruneError.message);
    }
  }
}

async function deleteDeviceToken(phone, token) {
  const phoneKey = await resolvePhoneKey(phone);
  const normalizedToken = String(token || '').trim();
  if (!normalizedToken) {
    throw new Error('Device token is required.');
  }
  const supabase = assertSupabaseAdmin();
  const { error } = await supabase
    .from('device_tokens')
    .delete()
    .eq('phone', phoneKey)
    .eq('token', normalizedToken);
  if (error) throw new Error(error.message);
  return { success: true };
}

async function deleteAllDeviceTokens(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const supabase = assertSupabaseAdmin();
  const { error } = await supabase.from('device_tokens').delete().eq('phone', phoneKey);
  if (error) throw new Error(error.message);
  return { success: true };
}

async function getDeviceTokensForPhone(phone) {
  const variants = getPhoneVariants(phone);
  if (variants.length === 0) return [];
  return selectMany(
    'device_tokens',
    [{ method: 'in', column: 'phone', value: variants }],
    { column: 'updated_at', ascending: false }
  );
}

async function recordPushInboxDelivered(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const supabase = assertSupabaseAdmin();
  const now = nowIso();
  const { data: existing, error: readError } = await supabase
    .from('push_inbox_state')
    .select('*')
    .eq('phone', phoneKey)
    .maybeSingle();

  if (readError && !/does not exist/i.test(readError.message || '')) {
    throw new Error(readError.message);
  }
  if (readError && /does not exist/i.test(readError.message || '')) {
    return { skipped: true };
  }

  const nextCount = Number(existing?.unread_count || 0) + 1;
  const payload = {
    phone: phoneKey,
    unread_count: nextCount,
    last_push_at: now,
    updated_at: now,
  };

  if (existing) {
    const { error } = await supabase
      .from('push_inbox_state')
      .update(payload)
      .eq('phone', phoneKey);
    if (error) throw new Error(error.message);
  } else {
    const { error } = await supabase.from('push_inbox_state').insert(payload);
    if (error) throw new Error(error.message);
  }

  return { success: true, unreadCount: nextCount };
}

/**
 * مثل recordPushInboxDelivered لكن للبث الجماعي: استعلامان لكل دفعة بدل عدة
 * استعلامات متزامنة لكل مستلم. الأرقام هنا مأخوذة من device_tokens فلا تحتاج
 * resolvePhoneKey. فشل دفعة لا يُفشل الباقي لأن الإشعار أُرسل فعلاً.
 */
async function recordPushInboxDeliveredBulk(phones) {
  const unique = [...new Set((phones || []).map((item) => String(item || '').trim()).filter(Boolean))];
  if (!unique.length) return;
  const supabase = assertSupabaseAdmin();
  const now = nowIso();

  await runInChunks(unique, IN_CHUNK_SIZE, async (chunk) => {
    try {
      const { data, error: readError } = await supabase
        .from('push_inbox_state')
        .select('phone, unread_count')
        .in('phone', chunk);
      if (readError) throw new Error(readError.message);

      const counts = new Map(
        (data || []).map((row) => [row.phone, Number(row.unread_count || 0)]),
      );
      const upsertPhones = (list) =>
        supabase.from('push_inbox_state').upsert(
          list.map((phone) => ({
            phone,
            unread_count: (counts.get(phone) || 0) + 1,
            last_push_at: now,
            updated_at: now,
          })),
          { onConflict: 'phone' },
        );
      let { error } = await upsertPhones(chunk);
      // 23503: رقم توكن بلا حساب في app_users (لا قيد على device_tokens) يُسقط
      // الدفعة كلها — نستبعده ونعيد كتابة الباقي.
      if (error?.code === '23503') {
        const { data: users, error: usersError } = await supabase
          .from('app_users')
          .select('phone')
          .in('phone', chunk);
        if (usersError) throw new Error(usersError.message);
        if (!users?.length) return;
        ({ error } = await upsertPhones(users.map((row) => row.phone)));
      }
      if (error) throw new Error(error.message);
    } catch (error) {
      if (!/does not exist/i.test(error.message || '')) {
        console.error('push inbox bulk update error:', error.message);
      }
    }
  });
}

async function markPushInboxOpened(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const supabase = assertSupabaseAdmin();
  const now = nowIso();
  const { data: existing, error: readError } = await supabase
    .from('push_inbox_state')
    .select('phone')
    .eq('phone', phoneKey)
    .maybeSingle();

  if (readError && !/does not exist/i.test(readError.message || '')) {
    throw new Error(readError.message);
  }
  if (readError && /does not exist/i.test(readError.message || '')) {
    return { success: true, skipped: true };
  }

  const payload = {
    unread_count: 0,
    last_opened_at: now,
    updated_at: now,
  };

  if (existing) {
    const { error } = await supabase
      .from('push_inbox_state')
      .update(payload)
      .eq('phone', phoneKey);
    if (error) throw new Error(error.message);
  } else {
    const { error } = await supabase.from('push_inbox_state').insert({
      phone: phoneKey,
      ...payload,
    });
    if (error) throw new Error(error.message);
  }

  return { success: true };
}

async function markPushInboxReminderSent(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const supabase = assertSupabaseAdmin();
  const now = nowIso();
  const { error } = await supabase
    .from('push_inbox_state')
    .update({
      last_reminder_at: now,
      updated_at: now,
    })
    .eq('phone', phoneKey);
  if (error && !/does not exist/i.test(error.message || '')) {
    throw new Error(error.message);
  }
  return { success: true };
}

async function listPushInboxStatesNeedingReminder() {
  const supabase = assertSupabaseAdmin();
  let data;
  try {
    data = await selectAllRows(() => supabase.from('push_inbox_state').select('*'), 'phone');
  } catch (error) {
    if (/does not exist/i.test(error.message || '')) return [];
    throw error;
  }

  const reminderAfterMs = 2 * 60 * 60 * 1000;
  // أقدم من هذا لا يستحق تذكيراً (صفوف قديمة كانت مخفية خلف حد الـ1000).
  const reminderMaxAgeMs = 7 * 24 * 60 * 60 * 1000;
  const nowMs = Date.now();

  return data.filter((row) => {
    const unreadCount = Number(row.unread_count || 0);
    if (unreadCount <= 0) return false;

    const lastPush = new Date(row.last_push_at || 0);
    const pushAgeMs = nowMs - lastPush.getTime();
    if (Number.isNaN(pushAgeMs) || pushAgeMs < reminderAfterMs || pushAgeMs > reminderMaxAgeMs) {
      return false;
    }

    const lastOpened = row.last_opened_at ? new Date(row.last_opened_at) : null;
    if (
      lastOpened &&
      !Number.isNaN(lastOpened.getTime()) &&
      lastOpened.getTime() >= lastPush.getTime()
    ) {
      return false;
    }

    const lastReminder = row.last_reminder_at ? new Date(row.last_reminder_at) : null;
    if (
      lastReminder &&
      !Number.isNaN(lastReminder.getTime()) &&
      lastReminder.getTime() >= lastPush.getTime()
    ) {
      return false;
    }

    return true;
  });
}

async function removeDeviceTokens(tokens = []) {
  const normalized = [...new Set(tokens.map((item) => String(item || '').trim()).filter(Boolean))];
  if (!normalized.length) return { success: true };
  const supabase = assertSupabaseAdmin();
  const { error } = await supabase.from('device_tokens').delete().in('token', normalized);
  if (error) throw new Error(error.message);
  return { success: true };
}

module.exports = {
  saveDeviceToken,
  deleteDeviceToken,
  deleteAllDeviceTokens,
  getDeviceTokensForPhone,
  removeDeviceTokens,
  recordPushInboxDelivered,
  recordPushInboxDeliveredBulk,
  markPushInboxOpened,
  markPushInboxReminderSent,
  listPushInboxStatesNeedingReminder,
  selectAllRows,
  runInChunks,
  IN_CHUNK_SIZE,
};
