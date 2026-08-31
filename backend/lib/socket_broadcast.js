/**
 * بث الأحداث لحظياً عبر خادم Socket.io (VPS).
 *
 * المتغيرات:
 *   SOCKET_URL            — افتراضي https://socket.alghaithst.com
 *   SOCKET_BROADCAST_KEY  — يجب أن يطابق BROADCAST_KEY في خادم VPS.
 *
 * يُستدعى من مسارات التكسي لإعلام العملاء/الكباتن فوراً
 * (أسرع من الاستطلاع) دون إفشال الطلب الأصلي إن فشل البث.
 */

const SOCKET_URL = String(
  process.env.SOCKET_URL || 'https://socket.alghaithst.com'
).replace(/\/+$/, '');
const SOCKET_BROADCAST_KEY = String(process.env.SOCKET_BROADCAST_KEY || '').trim();

/**
 * يبث حدثاً إلى غرفة معينة في خادم Socket.io.
 * fire-and-forget — أي فشل يُسجّل فقط ولا يعطل العملية.
 */
async function socketBroadcast({ room, event, payload }) {
  if (!SOCKET_BROADCAST_KEY) return;
  const r = String(room || '').trim();
  const e = String(event || '').trim();
  if (!r || !e) return;
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 3000);
    await fetch(`${SOCKET_URL}/api/broadcast`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ key: SOCKET_BROADCAST_KEY, room: r, event: e, payload: payload || {} }),
      signal: controller.signal,
    });
    clearTimeout(timer);
  } catch (error) {
    console.warn(`socket broadcast ${e} -> ${r}:`, error?.message || error);
  }
}

/** غرفة الكباتن من نفس النوع (economic/tuktuk/wazz...). */
function driverTypeRoom(taxiType) {
  const type = String(taxiType || 'economic').trim() || 'economic';
  return `drivers:${type}`;
}

/** غرفة كابتن واحد — لبث حصري (أولوية التكسي الاقتصادي). */
function driverRoom(phone) {
  const digits = String(phone || '').replace(/\D/g, '');
  if (digits.length < 10) return '';
  const last10 = digits.slice(-10);
  return `driver:+964${last10}`;
}

/** غرفة الزبون (تُحجز عند تسجيل دخول الزبون في التطبيق). */
function customerRoom(phone) {
  return `customer:${String(phone || '').trim()}`;
}

/** غرفة رحلة محددة (التتبع اللحظي للكابتن). */
function tripRoom(requestId) {
  return `trip:${String(requestId || '').trim()}`;
}

/** غرفة التاجر — طلبات/حالات تصل فوراً بدل الاستطلاع. */
function merchantRoom(phone) {
  return `merchant:${String(phone || '').trim()}`;
}

/** غرفة عمليات الأدمن — أحداث جديدة (طلبات/شكاوى/تذاكر) فوراً. */
function adminOpsRoom() {
  return 'admin:ops';
}

/** غرفة مجمّع المندوبين — طلبات توصيل جديدة/محجوزة فوراً. */
function couriersRoom() {
  return 'couriers';
}

/** غرفة مندوب محدد — تحديثات الطلبات المعيّنة له. */
function courierRoom(phone) {
  return `courier:${String(phone || '').trim()}`;
}

/** غرفة مستخدم — إشعارات لحظية (رسائل جديدة/غير مقروء...) خارج غرف المحادثة. */
function userRoom(phone) {
  return `user:${String(phone || '').trim()}`;
}

/** غرفة محادثة بين طرفين — تطابق room = threadType:threadId في التطبيق. */
function chatRoom(threadType, threadId) {
  return `${String(threadType || '').trim()}:${String(threadId || '').trim()}`;
}

/**
 * بث رسالة محادثة لغرفة المحادثة.
 * best-effort فقط — أي فشل يُسجَّل ولا يمنع حفظ الرسالة أو إطلاق الإشعار.
 */
function broadcastChatMessage(threadType, threadId, message) {
  try {
    void socketBroadcast({
      room: chatRoom(threadType, threadId),
      event: 'message',
      payload: message || {},
    });
  } catch (error) {
    console.warn('chat broadcast error:', error?.message || error);
  }
}

module.exports = {
  socketBroadcast,
  driverTypeRoom,
  driverRoom,
  customerRoom,
  tripRoom,
  merchantRoom,
  adminOpsRoom,
  couriersRoom,
  courierRoom,
  userRoom,
  chatRoom,
  broadcastChatMessage,
};
