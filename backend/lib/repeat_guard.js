/**
 * حارس التكرار: نسخ التطبيق القديمة (حتى 1.2.448) قد تدخل في حلقة تعيد نفس الطلبات
 * عشرات المرات في الثانية. بعد تجاوز الحد يُعاد آخر رد ناجح بدل الوصول لقاعدة البيانات.
 * الاستخدام العادي لا يبلغ الحد أبداً، فلا يتأثر.
 */

const COUNT_WINDOW_MS = 10_000;
const FREE_REPEATS = 5;
/** القراءة قصيرة العمر، والكتابة المتطابقة تُعاد كل نصف دقيقة. */
const READ_TTL_MS = 5_000;
const WRITE_TTL_MS = 30_000;
/** مهلة قبل رد المكرر: الرد الفوري يجعل حلقة الهاتف أسرع. */
const REPLAY_DELAY_MS = 1_500;
const WAIT_MAX_MS = 15_000;
const MAX_TRACKED = 5_000;

const READS = new Set([
  '/chat/inbox/unread-count',
  '/taxi/driver-penalty-status',
  '/taxi/incoming-requests',
  '/voice/pending',
]);
const WRITES = new Set(['PUT /device-token', 'PUT /push-inbox/opened', 'POST /taxi/driver-status']);
const WRITE_PATHS = new Set([...WRITES].map((w) => w.split(' ')[1]));

function isSuccess(status, body) {
  return status >= 200 && status < 300 && body?.success !== false && !body?.deferred;
}

function createRepeatGuard({ now = Date.now, replayDelayMs = REPLAY_DELAY_MS } = {}) {
  /** @type {Map<string, {startedAt:number,count:number,signature:string,result:any,pending:Promise<any>|null}>} */
  const tracked = new Map();

  function prune(at) {
    if (tracked.size < MAX_TRACKED) return;
    for (const [key, entry] of tracked) {
      if (!entry.pending && at - entry.startedAt > WRITE_TTL_MS + COUNT_WINDOW_MS) tracked.delete(key);
    }
    // ما زال ممتلئاً: أزل الأقدم.
    for (const key of tracked.keys()) {
      if (tracked.size < MAX_TRACKED) break;
      tracked.delete(key);
    }
  }

  return function repeatGuard(req, res, next) {
    const phone = req.authPhone;
    const path = req.path;
    if (!phone || req.kashierStaff) return next();
    const isRead = req.method === 'GET' && READS.has(path);
    if (!isRead && !WRITE_PATHS.has(path)) return next();

    const at = now();
    // الكتابة: مفتاح واحد للمسار، فأي تغيير (اتصال ثم عدم اتصال، أو حذف التوكن) يُلغي الرد المحفوظ.
    const key = isRead ? `${phone}|${req.originalUrl}` : `${phone}|${path}`;
    const signature = isRead ? '' : `${req.method} ${req.originalUrl} ${JSON.stringify(req.body ?? null)}`;
    let entry = tracked.get(key);
    if (!entry || entry.signature !== signature) {
      prune(at);
      entry = { startedAt: at, count: 0, signature, result: null, pending: null };
      tracked.set(key, entry);
    }
    if (at - entry.startedAt > COUNT_WINDOW_MS) {
      // حلقة مستمرة لا تأخذ مهلة مجانية جديدة كل نافذة.
      const looping = entry.count > FREE_REPEATS && at - entry.startedAt < 2 * COUNT_WINDOW_MS;
      entry.startedAt = at;
      entry.count = looping ? FREE_REPEATS : 0;
    }
    entry.count += 1;
    if (!isRead && !WRITES.has(`${req.method} ${path}`)) return next();
    if (entry.count <= FREE_REPEATS) return next();

    const replay = ({ status, body }) => {
      setTimeout(() => {
        if (!res.headersSent && !res.destroyed) res.status(status).json(body);
      }, replayDelayMs);
    };
    const ttl = isRead ? READ_TTL_MS : WRITE_TTL_MS;
    if (entry.result && at - entry.result.at < ttl) return replay(entry.result);
    if (entry.pending) {
      entry.pending.then((result) => (result ? replay(result) : next()));
      return undefined;
    }

    // هذا الطلب يُنفَّذ فعلاً، والمكرر أثناءه ينتظر نتيجته.
    let settle;
    const pending = new Promise((resolve) => {
      settle = resolve;
    });
    entry.pending = pending;
    const finish = (result) => {
      clearTimeout(timer);
      if (entry.pending === pending) entry.pending = null;
      settle(result);
    };
    const timer = setTimeout(() => finish(null), WAIT_MAX_MS);
    timer.unref?.();
    const sendJson = res.json.bind(res);
    res.json = (body) => {
      const result = { status: res.statusCode, body, at: now() };
      if (isSuccess(result.status, body)) entry.result = result;
      finish(result);
      return sendJson(body);
    };
    res.once('finish', () => finish(null));
    return next();
  };
}

module.exports = { createRepeatGuard, FREE_REPEATS };
