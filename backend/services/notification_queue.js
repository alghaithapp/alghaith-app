const {
  insertOutboxRow,
  claimPendingOutboxBatch,
  releaseStaleOutboxRows,
  purgeOldOutboxRows,
  markOutboxSent,
  markOutboxFailed,
} = require('../supabase_repo/notification_outbox');
const { sendPushToTokensDirect } = require('./notification_delivery');
const { removeDeviceTokens } = require('../supabase_repo');
const { assertSupabaseAdmin, nowIso } = require('../supabase_repo/common');

// الإرسال يتم فور إدراج الإشعار؛ هذا الفحص لإعادة المحاولات والصفوف العالقة فقط.
const POLL_MS = Math.max(5_000, Number.parseInt(process.env.NOTIFICATION_POLL_MS || '', 10) || 30_000);

let bullQueue = null;
let bullWorker = null;

async function claimOutboxRow(id) {
  const supabase = assertSupabaseAdmin();
  const { data, error } = await supabase
    .from('notification_outbox')
    .update({ status: 'processing', updated_at: nowIso() })
    .eq('id', id)
    .eq('status', 'pending')
    .select()
    .single();
  if (error) return null;
  return data || null;
}

function isQueueEnabled() {
  return Boolean(String(process.env.REDIS_URL || '').trim());
}

function getRedisConnection() {
  const url = String(process.env.REDIS_URL || '').trim();
  if (!url) return null;
  return { url };
}

/** الفحص المتكرر محفوظ في Redis: بدون حذفه يبقى الفحص القديم يعمل بمدته القديمة مع الجديد. */
async function removeOldPolls(queue) {
  try {
    for (const job of await queue.getRepeatableJobs()) {
      if (job.name === 'poll' && Number(job.every) !== POLL_MS) {
        await queue.removeRepeatableByKey(job.key);
      }
    }
  } catch (error) {
    console.error('notification poll cleanup error:', error?.message || error);
  }
}

async function initBullMq() {
  if (!isQueueEnabled() || bullQueue) return bullQueue;
  const { Queue, Worker } = require('bullmq');
  const connection = getRedisConnection();
  bullQueue = new Queue('notification_outbox', { connection });

  bullWorker = new Worker(
    'notification_outbox',
    async (job) => {
      const outboxId = job?.data?.outboxId;
      if (outboxId) {
        const row = await claimOutboxRow(outboxId);
        if (row) await deliverOutboxRow(row);
        return;
      }
      await processOutboxBatch();
    },
    {
      connection,
      limiter: {
        max: Number.parseInt(process.env.NOTIFICATION_RATE_MAX || '500', 10),
        duration: 60_000,
      },
    }
  );

  bullWorker.on('failed', (job, error) => {
    console.error('notification worker failed:', job?.id, error?.message || error);
  });

  await removeOldPolls(bullQueue);
  await bullQueue.add(
    'poll',
    {},
    {
      repeat: { every: POLL_MS },
      removeOnComplete: true,
      removeOnFail: 50,
    }
  );

  return bullQueue;
}

async function enqueuePushNotification({
  tokens,
  title,
  body,
  data = {},
  targetPhone = null,
  audienceRole = 'customer',
  eventKey = '',
  showSystemBanner = false,
  skipInboxTracking = false,
}) {
  const uniqueTokens = [
    ...new Set((tokens || []).map((item) => String(item || '').trim()).filter(Boolean)),
  ];
  if (!uniqueTokens.length) {
    return { queued: false, reason: 'no_tokens' };
  }

  const inline = !isQueueEnabled();
  const row = await insertOutboxRow({
    // الإرسال الفوري يحجز الصف عند إدخاله حتى لا يرسله المُستطلع مرة ثانية.
    status: inline ? 'processing' : 'pending',
    event_key: eventKey,
    audience_role: audienceRole,
    target_phone: targetPhone,
    fcm_tokens: uniqueTokens,
    title,
    body,
    data: {
      ...data,
      showSystemBanner: showSystemBanner ? 'true' : 'false',
      skipInboxTracking: skipInboxTracking ? 'true' : 'false',
    },
  });

  if (!inline) {
    await initBullMq();
    await bullQueue.add('deliver', { outboxId: row.id }, { removeOnComplete: true });
    return { queued: true, outboxId: row.id, via: 'bullmq', sent: 0, failed: 0, invalidTokens: [] };
  }

  return deliverOutboxRow(row);
}

async function deliverOutboxRow(row) {
  const tokens = Array.isArray(row.fcm_tokens) ? row.fcm_tokens : [];
  const showSystemBanner = row.data?.showSystemBanner === 'true';
  try {
    const result = await sendPushToTokensDirect(tokens, {
      title: row.title,
      body: row.body,
      data: row.data || {},
      showSystemBanner,
    });
    if (result.invalidTokens?.length) {
      await removeDeviceTokens(result.invalidTokens);
    }
    if (result.sent > 0) {
      await markOutboxSent(row.id);
    } else {
      // كل التوكنات ميتة (وحُذفت): إعادة المحاولة لن توصل شيئاً.
      const allInvalid =
        tokens.length > 0 && (result.invalidTokens?.length || 0) >= tokens.length;
      await markOutboxFailed(
        row.id,
        allInvalid ? 'all_tokens_invalid' : 'no_tokens_delivered',
        row.attempts,
        { final: allInvalid }
      );
    }
    return { ...result, queued: true, outboxId: row.id, via: 'inline' };
  } catch (error) {
    await markOutboxFailed(row.id, error?.message || String(error), row.attempts);
    throw error;
  }
}

const STALE_SWEEP_MS = 60_000;
let lastStaleSweepAt = 0;

async function sweepStaleOutboxRows() {
  const now = Date.now();
  if (now - lastStaleSweepAt < STALE_SWEEP_MS) return;
  lastStaleSweepAt = now;
  try {
    const { released, expired } = await releaseStaleOutboxRows();
    if (released || expired) {
      console.warn(`notification outbox: released=${released} expired=${expired} stale rows`);
    }
  } catch (error) {
    console.error('notification outbox stale sweep error:', error?.message || error);
  }
}

const PURGE_EVERY_MS = 6 * 60 * 60_000;
let lastPurgeAt = 0;

async function purgeOldOutbox() {
  const now = Date.now();
  if (now - lastPurgeAt < PURGE_EVERY_MS) return;
  lastPurgeAt = now;
  try {
    const removed = await purgeOldOutboxRows();
    if (removed) console.log(`notification outbox: purged ${removed} old rows`);
  } catch (error) {
    console.error('notification outbox purge error:', error?.message || error);
  }
}

async function processOutboxBatch() {
  await sweepStaleOutboxRows();
  await purgeOldOutbox();
  const rows = await claimPendingOutboxBatch(25);
  for (const row of rows) {
    try {
      await deliverOutboxRow(row);
    } catch (error) {
      console.error('outbox deliver error:', row.id, error?.message || error);
    }
  }
  return rows.length;
}

function startNotificationWorker() {
  if (isQueueEnabled()) {
    initBullMq().catch((error) => {
      console.error('notification queue init error:', error?.message || error);
    });
    return;
  }
  setInterval(() => {
    processOutboxBatch().catch((error) => {
      console.error('notification poll error:', error?.message || error);
    });
  }, POLL_MS);
}

module.exports = {
  enqueuePushNotification,
  processOutboxBatch,
  removeOldPolls,
  startNotificationWorker,
  isQueueEnabled,
};
