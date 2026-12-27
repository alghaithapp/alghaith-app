'use strict';
const { createHash, randomBytes, randomUUID, timingSafeEqual } = require('node:crypto');
const { assertSupabaseAdmin } = require('./common');
const market = require('./kashier_market');
const DEVICE_TABLE = 'kashier_label_print_devices';
const JOB_TABLE = 'kashier_label_print_jobs';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const hash = token => createHash('sha256').update(token).digest('hex');
const fail = (message, status = 400) => { throw new market.KashierError(message, status); };
const db = () => assertSupabaseAdmin();
function result(response) { if (response.error) throw response.error; return response.data; }
function idOf(value) { if (typeof value !== 'string' || !UUID.test(value)) fail('معرّف طلب الطباعة غير صالح.'); return value; }
function printerOf(value) { if (typeof value !== 'string' || !value.trim() || value.length > 200) fail('اختر طابعة ستيكرات محددة من إعدادات الكاشير.'); return value.trim(); }
function jobView(job, device) {
  const stale = job.status === 'claimed' && Date.now() - Date.parse(job.claimed_at) > 15 * 60_000;
  const disconnected = job.status === 'pending' && device?.device_id !== job.device_id;
  return { id: job.id, productId: job.product_id, product: job.product, copies: job.copies,
    status: stale || disconnected ? 'review_required' : job.status, submittedCopies: job.submitted_copies,
    error: stale ? 'لم يؤكد الحاسوب نتيجة الطباعة. تحقق من الورق قبل طلب جديد.' : disconnected ? 'تم تغيير جهاز الطباعة قبل التنفيذ.' : job.error,
    createdAt: job.created_at, claimedAt: job.claimed_at, finishedAt: job.finished_at };
}
async function device(phone) {
  return result(await db().from(DEVICE_TABLE).select('*').eq('merchant_phone',phone).maybeSingle());
}
async function findJob(phone,id) {
  return result(await db().from(JOB_TABLE).select('*').eq('merchant_phone',phone).eq('id',id).maybeSingle());
}
async function deviceStatus(phone) {
  const store = await market.requirePosStore(phone);
  const paired = await device(store.phone);
  return { paired: Boolean(paired), printer: paired?.printer || null, checkedAt: paired?.checked_at || null,
    online: !!paired && Date.now() - Date.parse(paired.checked_at) < 90_000 };
}
async function pair(phone, input) {
  const store = await market.requirePosStore(phone);
  const printer = printerOf(input.printer);
  const token = randomBytes(32).toString('hex');
  const deviceId = randomUUID();
  result(await db().from(DEVICE_TABLE).upsert({merchant_phone:store.phone, device_id:deviceId, token_hash:hash(token), printer, checked_at:new Date().toISOString()}));
  return { deviceId, token };
}
async function assertDevice(phone, input) {
  const store = await market.requirePosStore(phone);
  const paired = await device(store.phone);
  if (!paired || paired.device_id !== input.deviceId || typeof input.token !== 'string' || !/^[a-f0-9]{64}$/.test(input.token) ||
      !timingSafeEqual(Buffer.from(hash(input.token),'hex'),Buffer.from(paired.token_hash,'hex'))) fail('هذا الحاسوب غير مربوط بطابعة الوكيل.',403);
  return {phone:store.phone, paired};
}
async function unpair(phone, input) {
  const {phone:merchantPhone, paired} = await assertDevice(phone,input);
  result(await db().from(DEVICE_TABLE).delete().eq('merchant_phone',merchantPhone).eq('device_id',paired.device_id));
  return {paired:false};
}
async function queue(phone, input) {
  const store = await market.requirePosStore(phone);
  const id = idOf(input.id);
  const copies = input.copies;
  if (!Number.isInteger(copies) || copies < 1 || copies > 5000) fail('عدد الستيكرات من 1 إلى 5000 لكل طلب.');
  const productId = String(input.productId || '').trim();
  if (!productId || productId.length > 120) fail('حدد المنتج.');
  const existing = await findJob(store.phone,id);
  if (existing) {
    if (existing.product_id !== productId || existing.copies !== copies) fail('معرّف الطلب مستخدم لبيانات مختلفة.',409);
    return jobView(existing,await device(store.phone));
  }
  const paired = await device(store.phone);
  if (!paired) fail('اربط طابعة الستيكرات من إعدادات الكاشير أولاً.',409);
  const product = await market.getStoreProduct(store.phone,productId);
  const barcode = String(product.barcode || '').trim();
  if (!barcode) fail('المنتج بلا باركود. احفظ باركود المنتج أولاً.');
  const snapshot = {nameAr:String(product.nameAr || ''), barcode, price:Number(product.price), wholesalePrice:product.wholesalePrice ?? null};
  const inserted = await db().from(JOB_TABLE).insert({merchant_phone:store.phone,id,device_id:paired.device_id,product_id:productId,product:snapshot,copies}).select('*').single();
  if (inserted.error?.code === '23505') {
    const duplicate = await findJob(store.phone,id);
    if (!duplicate || duplicate.product_id !== productId || duplicate.copies !== copies) fail('معرّف الطلب مستخدم لبيانات مختلفة.',409);
    return jobView(duplicate,paired);
  }
  return jobView(result(inserted),paired);
}
async function status(phone, id) {
  const store = await market.requirePosStore(phone);
  const job = await findJob(store.phone,idOf(id));
  if (!job) fail('طلب الطباعة غير موجود.',404);
  return jobView(job,await device(store.phone));
}
async function claim(phone, input) {
  const {phone:merchantPhone, paired} = await assertDevice(phone,input);
  const now = new Date().toISOString();
  const printer = printerOf(input.printer);
  if (printer !== paired.printer) fail('تغيّرت الطابعة المحددة. اربط الطابعة مجدداً.',409);
  const heartbeat = result(await db().from(DEVICE_TABLE).update({checked_at:now}).eq('merchant_phone',merchantPhone).eq('device_id',paired.device_id).select('device_id').maybeSingle());
  if (!heartbeat) fail('تم تغيير جهاز الطباعة.',403);
  const jobs = result(await db().from(JOB_TABLE).select('id').eq('merchant_phone',merchantPhone).eq('device_id',paired.device_id).eq('status','pending').order('created_at',{ascending:true}).limit(1));
  if (!jobs.length) return {job:null};
  // Conditional update is atomic in PostgreSQL. Never requeue a claimed physical print.
  const job = result(await db().from(JOB_TABLE).update({status:'claimed',claimed_at:now}).eq('merchant_phone',merchantPhone).eq('device_id',paired.device_id).eq('id',jobs[0].id).eq('status','pending').select('*').maybeSingle());
  return {job:job ? jobView(job,paired) : null};
}
async function report(phone,input) {
  const {phone:merchantPhone, paired} = await assertDevice(phone,input);
  const job = await findJob(merchantPhone,idOf(input.id));
  if (!job || job.device_id !== paired.device_id) fail('طلب الطباعة غير موجود لهذا الجهاز.',404);
  if (job.status !== 'claimed') return jobView(job,paired);
  const count = input.submittedCopies;
  if (!Number.isInteger(count) || count < 0 || count > job.copies || (input.ok === true && count !== job.copies)) fail('نتيجة الطباعة غير صالحة.');
  const saved = result(await db().from(JOB_TABLE).update({status:input.ok === true?'submitted':'review_required',submitted_copies:count,error:input.ok === true?null:String(input.error || 'تعذّر تأكيد الطباعة.').slice(0,300),finished_at:new Date().toISOString()}).eq('merchant_phone',merchantPhone).eq('device_id',paired.device_id).eq('id',job.id).eq('status','claimed').select('*').maybeSingle());
  return jobView(saved || await findJob(merchantPhone,job.id),paired);
}
module.exports = { deviceStatus,pair,unpair,queue,status,claim,report };
