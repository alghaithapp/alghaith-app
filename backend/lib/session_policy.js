/** سياسة عمر الجلسة — منطق نقي قابل للاختبار. */
const DAY = 24 * 60 * 60;

/** عمر الجلسة العادية، وأطول غياب يمكن بعده التجديد دون رمز جديد. */
const SESSION_MAX_AGE_SECONDS = 180 * DAY;

/** المشرف: 30 يوماً من تسجيل الدخول نفسه، ولا يمدّدها التجديد. */
const ADMIN_SESSION_MAX_AGE_SECONDS = 30 * DAY;

/** وقت انتهاء التوكن الجديد (ثوانٍ). */
function sessionExpiry({ now, authAt, isAdmin }) {
  return isAdmin ? authAt + ADMIN_SESSION_MAX_AGE_SECONDS : now + SESSION_MAX_AGE_SECONDS;
}

/** هل يمكن تجديد هذه الجلسة دون رمز تحقق؟ (الإلغاء والحظر يُفحصان منفصلين) */
function canRenewSession(session, { now, isAdmin }) {
  if (session.typ !== 'session' || !session.iat) return false;
  if (now - session.iat >= SESSION_MAX_AGE_SECONDS) return false;
  return !isAdmin || now - session.authAt < ADMIN_SESSION_MAX_AGE_SECONDS;
}

module.exports = {
  SESSION_MAX_AGE_SECONDS,
  ADMIN_SESSION_MAX_AGE_SECONDS,
  sessionExpiry,
  canRenewSession,
};
