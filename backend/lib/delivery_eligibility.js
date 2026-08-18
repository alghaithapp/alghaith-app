// سابقاً كان الكابتن لا يرى توصيل المتجر إلا إذا كانت الأجرة ≥ 2000 د.ع.
// أُلغي الشرط: كل طلب توصيل داخل التطبيق يُعرض على المندوبين والكباتن معاً.
const DRIVER_DELIVERY_MIN_FEE_IQD = 0;

function readDeliveryFeeIqd(source) {
  const payload = source?.payload || source || {};
  const explicit = Number(payload.deliveryFeeIqd ?? payload.delivery_fee_iqd ?? 0);
  if (Number.isFinite(explicit) && explicit > 0) return Math.round(explicit);

  const note = `${String(payload.noteAr ?? '')}\n${String(payload.noteEn ?? '')}`;
  const match = note.match(/(?:رسوم التوصيل|Delivery fee)\s*:\s*(\d+)/i);
  return match ? Number.parseInt(match[1], 10) || 0 : 0;
}

function isDriverDeliveryEligible(_source) {
  return true;
}

module.exports = {
  DRIVER_DELIVERY_MIN_FEE_IQD,
  readDeliveryFeeIqd,
  isDriverDeliveryEligible,
};
