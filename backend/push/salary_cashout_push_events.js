const { sendPushToPhone } = require('../push_events');
const { getSalaryCashoutHandlerPhoneKey } = require('../lib/salary_cashout_config');

function buildPushPayload({ title, body, data = {} }) {
  return {
    title,
    body,
    data: {
      category: 'salary_cashout',
      ...data,
    },
  };
}

function serviceTitle(requestType) {
  return String(requestType || '').trim() === 'card_topup'
    ? 'طلب شحن بطاقة'
    : 'طلب صرف راتب';
}

async function notifyHandlerNewRequest(request) {
  const handlerPhone = await getSalaryCashoutHandlerPhoneKey();
  const requestId = String(request?.id || '').trim();
  if (!handlerPhone || !requestId) return { sent: 0, failed: 0 };

  const title = serviceTitle(request.requestType);
  const amount = Number(request.amountIqd || 0);
  const name = String(request.fullName || '').trim() || 'زبون';
  const body = amount > 0 ? `${name} — ${amount} د.ع` : name;

  const data = {
    eventKey: 'salary_cashout:new_request',
    category: 'salary_cashout',
    audience: 'driver',
    requestId,
    requestType: String(request.requestType || 'salary_cashout'),
    title,
    body,
  };

  try {
    const { insertUserNotificationsBulk } = require('../supabase_repo/user_notifications');
    const { nowIso } = require('../supabase_repo/common');
    await insertUserNotificationsBulk([
      {
        phone: handlerPhone,
        title,
        body,
        audience: 'driver',
        category: 'salary_cashout',
        event_key: `salary_cashout:new:${requestId}`,
        is_read: false,
        created_at: nowIso(),
      },
    ]);
  } catch (_) {}

  const result = await sendPushToPhone(
    handlerPhone,
    buildPushPayload({ title, body, data }),
    { showSystemBanner: true, immediate: true },
  );
  return result;
}

module.exports = {
  notifyHandlerNewRequest,
};
