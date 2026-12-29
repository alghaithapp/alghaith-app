'use strict';
/**
 * قوائم الشراء من التجار («ماركت الغيث»):
 * كل إدخال بضاعة يتبع قائمة (تاجر، رقم اختياري، تاريخ، نقداً/آجل/قسم وقسم)،
 * والأصناف تدخل المخزون فوراً وتُحفظ بسعر شرائها. عند تغيّر سعر الشراء عن آخر شراء
 * يختار الموظف: سعر موحّد للكل الآن، أو القديم بسعره والجديد بعد نفاد القديم.
 * الجداول: supabase/20261207_kashier_purchases.sql
 */
const { createHash } = require('node:crypto');
const { assertSupabaseAdmin } = require('./common');
const market = require('./kashier_market');
const posConfig = require('./kashier_pos_config');

const { KashierError } = market;

const PAYMENT_TYPES = new Set(['cash', 'credit', 'partial']);
const PRICE_MODES = new Set(['unified', 'layered']);
/** تنبيه موعد التسديد قبل الموعد بهذه الأيام. */
const DUE_WARN_DAYS = 3;
// القائمة تُقفل بعد هذه المدة بلا إضافة، وتُفتح بكلمة المرور.
const PURCHASE_LOCK_MS = 30 * 60_000;
const PURCHASE_PASSWORD = String(process.env.KASHIER_PURCHASE_PASSWORD || '1984');
const PURCHASE_BATCH_MAX = 500;
const PURCHASE_BATCH_BACKGROUND_AT = 50;
const PURCHASE_BATCH_STALE_MS = 15 * 60_000;
const activeBatchStarts = new Map();

const db = () => assertSupabaseAdmin();

function tableMissing(error) {
  return /kashier_(suppliers|purchases|purchase_items|purchase_payments)/.test(String(error?.message || '')) &&
    /does not exist|schema cache|relation/i.test(String(error?.message || ''));
}

/** خطأ قاعدة البيانات: رسالة واضحة إن لم تُنشأ الجداول بعد. */
function dbError(error) {
  if (tableMissing(error)) return new KashierError('قوائم الشراء غير مفعّلة بعد في قاعدة البيانات.', 503);
  return error;
}

async function run(query) {
  const { data, error } = await query;
  if (error) throw dbError(error);
  return data;
}

const money = (n) => Math.round(Number(n || 0));
const fmt = (n) => money(n).toLocaleString('en-US');

// ── عملة القائمة: دينار أو دولار (الدولار بالسنت) ─────────────────────────
const cents = (n) => Math.round(Number(n || 0) * 100);
const currencyOf = (row) => (row?.currency === 'USD' ? 'USD' : 'IQD');
/** مبلغ بعملة القائمة: الدينار بلا كسور، والدولار لأقرب سنت. */
const amountIn = (n, currency) => (currency === 'USD' ? cents(n) / 100 : money(n));
const fmtIn = (n, currency) =>
  currency === 'USD' ? `$${amountIn(n, 'USD').toLocaleString('en-US', { maximumFractionDigits: 2 })}` : fmt(n);
const hasDecimals = (n, places) => Math.abs(n * 10 ** places - Math.round(n * 10 ** places)) > 1e-6;

/** سعر الصرف: كم دينار للدولار الواحد. */
function cleanRate(raw) {
  const n = Number(String(raw ?? '').trim());
  if (String(raw ?? '').trim() === '' || !(Number.isInteger(n) && n >= 100 && n <= 100_000)) {
    throw new KashierError('اكتب سعر صرف الدولار بالدينار.');
  }
  return n;
}

/** كلفة القطعة بالدولار (حتى 3 مراتب عشرية). */
function cleanCostUsd(raw) {
  const n = Number(String(raw ?? '').trim());
  if (String(raw ?? '').trim() === '' || !(n > 0 && n <= 1_000_000) || hasDecimals(n, 3)) {
    throw new KashierError('اكتب سعر الشراء بالدولار.');
  }
  return n;
}

/** الكلفة بالدينار = الدولار × سعر الصرف (لأقرب دينار). */
function costFromUsd(usd, rate) {
  return posConfig.cleanCost(Math.round(usd * rate));
}

function cleanName(raw, label = 'اسم التاجر') {
  const name = String(raw || '').replace(/\s+/g, ' ').trim();
  if (name.length < 2 || name.length > 80) throw new KashierError(`${label} من 2 إلى 80 حرفاً.`);
  return name;
}

function cleanDate(raw, label) {
  const on = String(raw || '').slice(0, 10);
  if (!posConfig.isValidDate(on)) throw new KashierError(`${label} غير صحيح.`);
  return on;
}

function cleanAmount(raw, label = 'المبلغ', currency = 'IQD') {
  const n = Number(String(raw ?? '').trim());
  const ok =
    currency === 'USD'
      ? n >= 0.01 && n <= 100_000_000 && !hasDecimals(n, 2)
      : Number.isInteger(n) && n >= 1 && n <= 10_000_000_000;
  if (!ok) throw new KashierError(`${label} غير صحيح.`);
  return currency === 'USD' ? cents(n) / 100 : n;
}

/** المتبقي على القائمة بعملتها: النقدية مسدّدة دائماً. */
function remainingOf(p) {
  if (p.payment_type === 'cash') return 0;
  const currency = currencyOf(p);
  return Math.max(0, amountIn(amountIn(p.total, currency) - amountIn(p.paid, currency), currency));
}

function mapPurchase(row, supplierName) {
  return {
    id: String(row.id),
    supplierId: String(row.supplier_id),
    supplierName: supplierName ?? String(row.supplier_name || ''),
    invoiceNo: String(row.invoice_no || ''),
    invoiceDate: String(row.invoice_date || ''),
    status: row.status === 'closed' ? 'closed' : 'open',
    paymentType: PAYMENT_TYPES.has(row.payment_type) ? row.payment_type : 'cash',
    currency: currencyOf(row),
    exchangeRate: currencyOf(row) === 'USD' ? Number(row.exchange_rate || 0) : null,
    // المجموع والمدفوع والمتبقي بعملة القائمة، وما يعادل المجموع بالدينار.
    total: amountIn(row.total, currencyOf(row)),
    totalIqd: row.total_iqd !== null && row.total_iqd !== undefined ? money(row.total_iqd) : currencyOf(row) === 'IQD' ? money(row.total) : 0,
    paid: amountIn(row.payment_type === 'cash' ? row.total : row.paid, currencyOf(row)),
    remaining: remainingOf(row),
    dueDate: row.due_date ? String(row.due_date) : null,
    createdByName: String(row.created_by_name || ''),
    createdAt: String(row.created_at || ''),
    closedAt: row.closed_at ? String(row.closed_at) : null,
  };
}

function effectiveProfitPercent(cost, price) {
  if (!(Number(cost) > 0) || !(Number(price) > 0)) return null;
  return Math.round(((Number(price) / Number(cost)) - 1) * 10000) / 100;
}

function gridPriceFromPercent(cost, raw, label) {
  if (!(Number(cost) > 0)) throw new KashierError('أدخل سعر الشراء قبل نسبة الربح.');
  const pct = posConfig.cleanMarkup(raw, label);
  const sale = Math.round(Number(cost) * (100 + pct) / 100);
  if (sale < 1 || sale > 100000000) throw new KashierError('سعر البيع غير صحيح.');
  return { pct, sale };
}

function mapItem(row) {
  return {
    id: String(row.id),
    productId: String(row.product_id),
    productName: String(row.product_name || ''),
    barcode: String(row.barcode || ''),
    qty: Number(row.qty || 0),
    unitCost: Number(row.unit_cost || 0),
    lineTotal: row.line_cost_iqd != null ? Number(row.line_cost_iqd) : money(Number(row.unit_cost || 0) * Number(row.qty || 0)),
    unitCostUsd: row.unit_cost_usd !== null && row.unit_cost_usd !== undefined ? Number(row.unit_cost_usd) : null,
    lineTotalUsd:
      row.line_cost_usd != null ? Number(row.line_cost_usd) : row.unit_cost_usd !== null && row.unit_cost_usd !== undefined ? cents(Number(row.unit_cost_usd) * Number(row.qty || 0)) / 100 : null,
    ...(row.merge_data ? { merge: row.merge_data } : {}),
    expiresOn: row.expires_on ? String(row.expires_on) : null,
    retailPrice: row.retail_price ? money(row.retail_price) : null,
    wholesalePrice: row.wholesale_price ? money(row.wholesale_price) : null,
    retailProfitPct: effectiveProfitPercent(row.unit_cost, row.retail_price),
    wholesaleProfitPct: effectiveProfitPercent(row.unit_cost, row.wholesale_price),
    priceMode: row.price_mode || null,
    createdByName: String(row.created_by_name || ''),
    createdAt: String(row.created_at || ''),
  };
}

function mapPayment(row) {
  return {
    id: String(row.id),
    amount: cents(row.amount) / 100,
    paidOn: String(row.paid_on || ''),
    note: String(row.note || ''),
    createdByName: String(row.created_by_name || ''),
    createdAt: String(row.created_at || ''),
  };
}

// ── التجار ────────────────────────────────────────────────────────────────

async function findOrCreateSupplier(phone, rawName, rawPhone) {
  const name = cleanName(rawName);
  // نفس الاسم بلا فرق أحرف كبيرة/صغيرة؛ % و _ حرفان عاديان هنا.
  const pattern = name.replace(/[\\%_]/g, (c) => `\\${c}`);
  const find = async () =>
    (await run(db().from('kashier_suppliers').select('*').eq('merchant_phone', phone).ilike('name', pattern).limit(1)))?.[0];
  const existing = await find();
  if (existing) return existing;
  const contact = String(rawPhone || '').replace(/[^\d+]/g, '').slice(0, 20) || null;
  const { data, error } = await db()
    .from('kashier_suppliers')
    .insert({ merchant_phone: phone, name, phone: contact })
    .select()
    .maybeSingle();
  if (!error) return data;
  // أُنشئ بنفس الاسم من جهاز آخر في نفس اللحظة.
  if (error.code === '23505') {
    const again = await find();
    if (again) return again;
  }
  throw dbError(error);
}

async function authorizeSupplierEdit(merchantPhone, supplierId, input = {}) {
  requirePurchaseEditPassword(input);
  const store = await market.requirePosStore(merchantPhone);
  const supplier = await run(db().from('kashier_suppliers').select('id').eq('merchant_phone', store.phone).eq('id', String(supplierId)).maybeSingle());
  if (!supplier) throw new KashierError('التاجر غير موجود.', 404);
  return { authorized: true };
}

async function updateSupplier(merchantPhone, supplierId, input = {}) {
  requirePurchaseEditPassword(input);
  const store = await market.requirePosStore(merchantPhone);
  const name = cleanName(input.name);
  const phone = String(input.phone ?? '').trim().replace(/[\s()-]/g, '');
  if (phone && !/^\+?\d{3,20}$/.test(phone)) throw new KashierError('رقم الهاتف غير صحيح.');
  const pattern = name.replace(/[\\%_]/g, (c) => `\\${c}`);
  const duplicates = await run(db().from('kashier_suppliers').select('id').eq('merchant_phone', store.phone).ilike('name', pattern).neq('id', String(supplierId)).limit(1));
  if (duplicates?.length) throw new KashierError('يوجد تاجر بهذا الاسم مسبقاً.', 409);
  const { data, error } = await db().from('kashier_suppliers')
    .update({ name, phone: phone || null }).eq('merchant_phone', store.phone).eq('id', String(supplierId))
    .select('id, name, phone').maybeSingle();
  if (error?.code === '23505') throw new KashierError('يوجد تاجر بهذا الاسم مسبقاً.', 409);
  if (error) throw dbError(error);
  if (!data) throw new KashierError('التاجر غير موجود.', 404);
  return { id: String(data.id), name: String(data.name), phone: String(data.phone || '') };
}

/** Read-only check. All supplier balances derive from its purchase lists. */
async function previewSupplierDeletion(merchantPhone, supplierId) {
  const store = await market.requirePosStore(merchantPhone);
  const supplier = await run(db().from('kashier_suppliers').select('id,name,phone')
    .eq('merchant_phone', store.phone).eq('id', String(supplierId)).maybeSingle());
  if (!supplier) throw new KashierError('التاجر غير موجود.', 404);
  const linked = await run(db().from('kashier_purchases').select('id')
    .eq('supplier_id', supplier.id).limit(1));
  return { id: String(supplier.id), name: supplier.name, phone: supplier.phone || '', eligible: !linked.length };
}

async function deleteSupplier(merchantPhone, supplierId, input = {}) {
  requirePurchaseEditPassword(input);
  if (input.confirmed !== true) throw new KashierError('يجب تأكيد حذف التاجر.', 400);
  const store = await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock(`purchase-create:${store.phone}:${supplierId}`, async () => {
    const supplier = await previewSupplierDeletion(store.phone, supplierId);
    const blocked = () => Object.assign(new KashierError('لا يمكن حذف التاجر لوجود قوائم مشتريات مرتبطة به. يجب تسويتها وحذفها أولاً.', 409), { code: 'SUPPLIER_HAS_PURCHASES' });
    if (!supplier.eligible) throw blocked();
    // The restrictive database foreign key also protects against concurrent list creation.
    const { data, error } = await db().from('kashier_suppliers').delete()
      .eq('merchant_phone', store.phone).eq('id', supplier.id).select('id');
    if (error?.code === '23503') throw blocked();
    if (error) throw dbError(error);
    if (!data?.length) throw new KashierError('التاجر غير موجود.', 404);
    return { deleted: true, id: supplier.id, name: supplier.name };
  });
}

/** التجار مع عدد القوائم ومجموعها والمتبقي عليها. */
async function listSuppliers(merchantPhone) {
  const store = await market.requirePosStore(merchantPhone);
  const [suppliers, purchases] = await Promise.all([
    run(db().from('kashier_suppliers').select('*').eq('merchant_phone', store.phone).order('name', { ascending: true })),
    run(
      db()
        .from('kashier_purchases')
        .select('id, supplier_id, total, paid, payment_type, invoice_date, currency')
        .eq('merchant_phone', store.phone),
    ),
  ]);
  const stats = new Map();
  const empty = () => ({ count: 0, total: 0, paid: 0, remaining: 0, totalUsd: 0, paidUsd: 0, remainingUsd: 0, lastDate: '' });
  for (const p of purchases || []) {
    const s = stats.get(String(p.supplier_id)) || empty();
    s.count += 1;
    // كل عملة وحدها: الدينار بالدينار والدولار بالدولار.
    if (currencyOf(p) === 'USD') {
      s.totalUsd = (cents(s.totalUsd) + cents(p.total)) / 100;
      s.paidUsd = (cents(s.paidUsd) + cents(p.payment_type === 'cash' ? p.total : p.paid)) / 100;
      s.remainingUsd = (cents(s.remainingUsd) + cents(remainingOf(p))) / 100;
    } else {
      s.total += money(p.total);
      s.paid += money(p.payment_type === 'cash' ? p.total : p.paid);
      s.remaining += remainingOf(p);
    }
    if (String(p.invoice_date || '') > s.lastDate) s.lastDate = String(p.invoice_date || '');
    stats.set(String(p.supplier_id), s);
  }
  return (suppliers || []).map((row) => {
    const s = stats.get(String(row.id)) || empty();
    return {
      id: String(row.id),
      name: String(row.name || ''),
      phone: String(row.phone || ''),
      purchases: s.count,
      total: s.total,
      paid: s.paid,
      remaining: s.remaining,
      totalUsd: s.totalUsd,
      paidUsd: s.paidUsd,
      remainingUsd: s.remainingUsd,
      lastDate: s.lastDate || null,
    };
  });
}

// ── القوائم ───────────────────────────────────────────────────────────────

async function supplierNames(phone, ids) {
  const unique = [...new Set(ids.map(String))];
  if (!unique.length) return new Map();
  const rows = await run(db().from('kashier_suppliers').select('id, name').eq('merchant_phone', phone).in('id', unique));
  return new Map((rows || []).map((r) => [String(r.id), String(r.name || '')]));
}

async function listPurchases(merchantPhone, { supplierId, status } = {}) {
  const store = await market.requirePosStore(merchantPhone);
  let query = db().from('kashier_purchases').select('*').eq('merchant_phone', store.phone);
  if (supplierId) query = query.eq('supplier_id', String(supplierId));
  if (status === 'open' || status === 'closed') query = query.eq('status', status);
  const rows = (await run(query.order('created_at', { ascending: false }).limit(500))) || [];
  const names = await supplierNames(store.phone, rows.map((r) => r.supplier_id));
  return rows.map((r) => mapPurchase(r, names.get(String(r.supplier_id)) || ''));
}

async function loadPurchaseRow(phone, purchaseId) {
  const row = await run(
    db().from('kashier_purchases').select('*').eq('id', String(purchaseId || '')).eq('merchant_phone', phone).maybeSingle(),
  );
  if (!row) throw new KashierError('القائمة غير موجودة.', 404);
  return row;
}

/** Supabase limits each response; a list may already have more than one batch of items. */
async function purchaseItems(purchaseId, columns = '*') {
  const items = [];
  const pageSize = 500;
  for (let offset = 0; ; offset += pageSize) {
    const page = (await run(db().from('kashier_purchase_items').select(columns)
      .eq('purchase_id', purchaseId).order('created_at', { ascending: true }).order('id', { ascending: true })
      .range(offset, offset + pageSize - 1))) || [];
    items.push(...page);
    if (page.length < pageSize) return items;
  }
}

async function getPurchase(merchantPhone, purchaseId) {
  const store = await market.requirePosStore(merchantPhone);
  const row = await loadPurchaseRow(store.phone, purchaseId);
  const [items, payments, names] = await Promise.all([
    purchaseItems(row.id),
    run(db().from('kashier_purchase_payments').select('*').eq('purchase_id', row.id).order('created_at', { ascending: true })),
    supplierNames(store.phone, [row.supplier_id]),
  ]);
  return {
    ...mapPurchase(row, names.get(String(row.supplier_id)) || ''),
    items: (items || []).map((item) => ({ ...mapItem(item), ...(store.config?.purchaseItemDetails?.[row.id]?.[item.id] || {}) })),
    payments: (payments || []).map(mapPayment),
  };
}

function cleanPaymentTerms(input, invoiceDate) {
  const paymentType = PAYMENT_TYPES.has(String(input.paymentType)) ? String(input.paymentType) : 'cash';
  let dueDate = null;
  if (paymentType !== 'cash' && input.dueDate) {
    dueDate = cleanDate(input.dueDate, 'موعد التسديد');
    if (dueDate < invoiceDate) throw new KashierError('موعد التسديد قبل تاريخ القائمة.');
  }
  return { paymentType, dueDate };
}

/** قائمة شراء جديدة. `paidAmount` = المدفوع نقداً عند الشراء (قسم وقسم). */
async function createPurchase(merchantPhone, input = {}, actor) {
  const store = await market.requirePosStore(merchantPhone);
  const today = market.baghdadToday();
  const invoiceDate = input.invoiceDate ? cleanDate(input.invoiceDate, 'تاريخ القائمة') : today;
  if (invoiceDate > today) throw new KashierError('تاريخ القائمة بعد اليوم.');
  const invoiceNo = String(input.invoiceNo || '').trim().slice(0, 40) || null;
  const { paymentType, dueDate } = cleanPaymentTerms(input, invoiceDate);
  const currency = input.currency === 'USD' ? 'USD' : 'IQD';
  const exchangeRate = currency === 'USD' ? cleanRate(input.exchangeRate) : null;
  const paidAmount = paymentType === 'partial' ? cleanAmount(input.paidAmount, 'المبلغ المدفوع نقداً', currency) : 0;
  const supplier = input.supplierId
    ? await run(
        db().from('kashier_suppliers').select('*').eq('id', String(input.supplierId)).eq('merchant_phone', store.phone).maybeSingle(),
      )
    : await findOrCreateSupplier(store.phone, input.supplierName, input.supplierPhone);
  if (!supplier) throw new KashierError('التاجر غير موجود.', 404);
  return market.withStoreProductLock(`purchase-create:${store.phone}:${supplier.id}`, async () => {
    if (input.requireNoOpenSupplierPurchase === true) {
      const open = await run(db().from('kashier_purchases').select('id').eq('merchant_phone', store.phone).eq('supplier_id', supplier.id).eq('status', 'open').limit(1));
      if (open?.length) throw Object.assign(new KashierError('توجد قائمة مفتوحة لهذا التاجر. أغلقها أولاً قبل فتح قائمة جديدة.', 409), { code: 'SUPPLIER_PURCHASE_OPEN' });
    }
    const row = await run(
      db()
        .from('kashier_purchases')
        .insert({
          merchant_phone: store.phone,
          supplier_id: supplier.id,
          invoice_no: invoiceNo,
          invoice_date: invoiceDate,
          payment_type: paymentType,
          currency,
          exchange_rate: exchangeRate,
          paid: 0,
          total_iqd: 0,
          due_date: dueDate,
          created_by: actor.key,
          created_by_name: actor.name,
        })
        .select()
        .maybeSingle(),
    );
    if (paidAmount > 0) {
      await run(
        db().from('kashier_purchase_payments').insert({
          purchase_id: row.id,
          merchant_phone: store.phone,
          amount: paidAmount,
          paid_on: invoiceDate,
          note: 'دفعة عند الشراء',
          created_by_name: actor.name,
        }),
      );
      // المدفوع = مجموع الدفعات المسجّلة دائماً.
      await run(db().from('kashier_purchases').update({ paid: paidAmount }).eq('id', row.id));
    }
    return getPurchase(store.phone, row.id);
  });
}

/** تعديل بيانات القائمة: الرقم والتاريخ وطريقة الدفع وموعد التسديد. */
async function updatePurchase(merchantPhone, purchaseId, input = {}) {
  const store = await market.requirePosStore(merchantPhone);
  const row = await loadPurchaseRow(store.phone, purchaseId);
  const patch = {};
  const invoiceDate = input.invoiceDate !== undefined ? cleanDate(input.invoiceDate, 'تاريخ القائمة') : String(row.invoice_date);
  if (invoiceDate > market.baghdadToday()) throw new KashierError('تاريخ القائمة بعد اليوم.');
  if (input.invoiceDate !== undefined) patch.invoice_date = invoiceDate;
  if (input.invoiceNo !== undefined) patch.invoice_no = String(input.invoiceNo || '').trim().slice(0, 40) || null;
  if (input.paymentType !== undefined || input.dueDate !== undefined) {
    const terms = cleanPaymentTerms(
      { paymentType: input.paymentType ?? row.payment_type, dueDate: input.dueDate !== undefined ? input.dueDate : row.due_date },
      invoiceDate,
    );
    patch.payment_type = terms.paymentType;
    patch.due_date = terms.dueDate;
  }
  if (input.currency !== undefined || input.exchangeRate !== undefined) {
    const currency = input.currency !== undefined ? (input.currency === 'USD' ? 'USD' : 'IQD') : currencyOf(row);
    const items = (await run(db().from('kashier_purchase_items').select('id').eq('purchase_id', row.id).limit(1))) || [];
    // الأسعار حُسبت بسعر الصرف: لا يتغيّر بعد أول صنف.
    if (items.length) throw new KashierError('لا يتغيّر سعر الصرف أو العملة بعد إضافة أصناف للقائمة.');
    if (currency !== currencyOf(row) && Number(row.paid || 0) > 0) {
      throw new KashierError('لا تتغيّر عملة قائمة عليها دفعات.');
    }
    patch.currency = currency;
    patch.exchange_rate =
      currency === 'USD' ? cleanRate(input.exchangeRate !== undefined ? input.exchangeRate : row.exchange_rate) : null;
  }
  if (!Object.keys(patch).length) return getPurchase(store.phone, row.id);
  await run(db().from('kashier_purchases').update(patch).eq('id', row.id));
  return getPurchase(store.phone, row.id);
}

async function setPurchaseStatus(merchantPhone, purchaseId, status) {
  const store = await market.requirePosStore(merchantPhone);
  const row = await loadPurchaseRow(store.phone, purchaseId);
  await run(
    db()
      .from('kashier_purchases')
      .update({ status, closed_at: status === 'closed' ? new Date().toISOString() : null })
      .eq('id', row.id),
  );
  return getPurchase(store.phone, row.id);
}

/** مجموع القائمة بعملتها، وما يعادله بالدينار. */
async function recomputeTotal(purchase) {
  const items = await purchaseItems(purchase.id);
  const totalIqd = items.reduce((sum, i) => sum + (i.line_cost_iqd != null ? Number(i.line_cost_iqd) : money(Number(i.unit_cost || 0) * Number(i.qty || 0))), 0);
  const total =
    currencyOf(purchase) === 'USD'
      ? cents(items.reduce((sum, i) => sum + (i.line_cost_usd != null ? Number(i.line_cost_usd) : Number(i.unit_cost_usd || 0) * Number(i.qty || 0)), 0)) / 100
      : totalIqd;
  await run(db().from('kashier_purchases').update({ total, total_iqd: totalIqd }).eq('id', purchase.id));
  return total;
}

// ── مقارنة سعر الشراء بآخر شراء ───────────────────────────────────────────

/** آخر شراء لهذا المنتج (من أي تاجر)، أو سعر الشراء المسجّل للمنتج إن لم يُشترَ بقائمة. */
async function lastPurchaseOf(phone, productId, { excludeItemId } = {}) {
  let query = db()
    .from('kashier_purchase_items')
    .select('id, purchase_id, unit_cost, created_at')
    .eq('merchant_phone', phone)
    .eq('product_id', String(productId))
    .gt('unit_cost', 0)
    .order('created_at', { ascending: false })
    .limit(2);
  const rows = ((await run(query)) || []).filter((r) => String(r.id) !== String(excludeItemId || ''));
  const last = rows[0];
  if (!last) return null;
  const purchase = await run(
    db().from('kashier_purchases').select('id, supplier_id, invoice_date').eq('id', last.purchase_id).maybeSingle(),
  );
  const names = purchase ? await supplierNames(phone, [purchase.supplier_id]) : new Map();
  return {
    unitCost: money(last.unit_cost),
    supplierName: purchase ? names.get(String(purchase.supplier_id)) || '' : '',
    date: purchase ? String(purchase.invoice_date || '') : String(last.created_at || '').slice(0, 10),
    purchaseId: purchase ? String(purchase.id) : null,
  };
}

/** أحدث دفعة شراء للمنتج لاستخدام عدد الستيكرات، مستقلة عن مخزونه الحالي. */
async function latestReceiptQuantity(merchantPhone, productId) {
  const store = await market.requirePosStore(merchantPhone);
  const product = await market.getStoreProduct(store.phone, productId);
  const rows = await run(db().from('kashier_purchase_items').select('id,purchase_id,qty,created_at')
    .eq('merchant_phone', store.phone).eq('product_id', product.id).order('created_at', { ascending: false }).limit(1));
  const row = rows?.[0];
  return { qty: row ? Number(row.qty) : null, purchaseId: row ? String(row.purchase_id) : null, weighed: Boolean(product.scaleCode) };
}

/** هل يختلف سعر الشراء الجديد عن السابق؟ (يُسأل قبل الحفظ ليظهر التنبيه للموظف). */
async function priceCheck(merchantPhone, productId, rawCost) {
  const store = await market.requirePosStore(merchantPhone);
  const product = await market.getStoreProduct(store.phone, productId);
  const cost = rawCost === undefined || rawCost === '' ? null : Number(rawCost) === 0 && String(rawCost).trim() !== '' ? 0 : posConfig.cleanCost(rawCost);
  let last = await lastPurchaseOf(store.phone, product.id);
  if (!last && product.costPrice) {
    last = { unitCost: product.costPrice, supplierName: '', date: '', purchaseId: null };
  }
  const changed = Boolean(last && cost !== null && cost > 0 && last.unitCost !== cost);
  const pendingOther = Boolean(product.nextPrice && product.nextPrice.cost !== cost);
  return {
    last,
    changed,
    // «القديم بسعره» ممكن: قطع قديمة بسعر مسجّل ولا سعر آخر مؤجَّل.
    canLayer: Number(product.stockQuantity || 0) > 0 && Boolean(product.costPrice) && !pendingOther,
    diffPct: changed ? Math.round(((cost - last.unitCost) / last.unitCost) * 1000) / 10 : 0,
    oldStock: product.stockQuantity,
    currentPrice: product.basePrice ?? product.price,
  };
}

// ── أصناف القائمة ─────────────────────────────────────────────────────────

/** وحدة المخزون لكل وحدة في القائمة: كيلو = 1000 غرام للمنتج بالوزن. */
function stockUnit(product) {
  return product?.scaleCode ? posConfig.GRAMS_PER_KG : 1;
}

async function assertOpen(phone, purchaseId) {
  const row = await loadPurchaseRow(phone, purchaseId);
  if (row.status !== 'open') throw new KashierError('القائمة منتهية. أعد فتحها لإضافة أصناف.');
  return row;
}

/** قائمة مرّ على آخر إضافة فيها 30 دقيقة: لا يُضاف إليها إلا بكلمة المرور. */
async function assertUnlocked(phone, purchase, password, now = Date.now()) {
  const last = (
    await run(
      db()
        .from('kashier_purchase_items')
        .select('created_at')
        .eq('purchase_id', purchase.id)
        .order('created_at', { ascending: false })
        .limit(1),
    )
  )?.[0];
  const at = Date.parse(String(last?.created_at || purchase.created_at || ''));
  if (!Number.isFinite(at) || now - at <= PURCHASE_LOCK_MS) return;
  if (password == null || String(password).trim() === '') {
    throw Object.assign(new KashierError('اكتب كلمة المرور لإضافة صنف لهذه القائمة.', 403), { code: 'PURCHASE_LOCKED' });
  }
  if (String(password).trim() !== PURCHASE_PASSWORD) {
    throw Object.assign(new KashierError('كلمة المرور غير صحيحة.', 403), { code: 'PURCHASE_LOCKED' });
  }
}

/** Free merchandise has its own zero-cost purchase row. Existing catalog prices are preserved. */
async function addFreePurchaseItem(store, purchase, input, quantity, actor, saveProduct) {
  const np = input.newProduct || {};
  const deferExpiry = input.deferExpiry === true;
  const costUsd = currencyOf(purchase) === 'USD' ? 0 : null;
  let product;
  let expiresOn;
  const existing = Boolean(input.productId);
  if (existing) {
    product = await market.getStoreProduct(store.phone, input.productId);
    expiresOn = market.expiryFor(product.subCategory, input.expiresOn, deferExpiry);
  } else {
    expiresOn = market.expiryFor(market.cleanDepartment(np.subCategory), input.expiresOn, deferExpiry);
    const retail = Number(input.retailPrice ?? np.price);
    const wholesale = input.wholesalePrice == null || input.wholesalePrice === '' ? null : Number(input.wholesalePrice);
    if (!Number.isInteger(retail) || retail < 1 || retail > 100000000 ||
        (wholesale !== null && (!Number.isInteger(wholesale) || wholesale < 1 || wholesale > retail))) {
      throw new KashierError('اكتب سعر بيع مستقل وصحيح للمنتج المجاني.');
    }
    product = await market.createProduct(store.phone, {
      nameAr: np.nameAr, barcode: np.barcode, deferBarcode: np.deferBarcode === true,
      subCategory: np.subCategory, sectionId: np.sectionId, scaleCode: np.scaleCode,
      quantity: quantity * (np.scaleCode ? posConfig.GRAMS_PER_KG : 1),
      expiresOn, deferExpiry, price: retail, lowStockAt: input.lowStockAt,
    }, saveProduct, actor, { purchasePricing: { cost: 0, retailPct: null, wholesalePct: null, wholesale } });
  }
  const stockQty = quantity * stockUnit(product);
  const priceMode = existing ? 'free' : 'free_new';
  let item;
  try {
    item = await run(db().from('kashier_purchase_items').insert({
      purchase_id: purchase.id, merchant_phone: store.phone, product_id: product.id,
      product_name: product.nameAr, barcode: product.barcode || null, qty: quantity,
      unit_cost: 0, unit_cost_usd: costUsd, expires_on: expiresOn,
      retail_price: product.basePrice ?? product.price, wholesale_price: product.wholesalePrice ?? null,
      price_mode: priceMode, created_by_name: actor.name,
    }).select().maybeSingle());
    if (existing) {
      product = (await market.receiveStock(store.phone, product.id, stockQty, { expiresOn, deferExpiry, actor })).product;
    }
  } catch (error) {
    if (item) await run(db().from('kashier_purchase_items').delete().eq('id', item.id));
    if (!existing) await market.removeReceivedStock(store.phone, product.id, stockQty, expiresOn).catch(() => {});
    throw error;
  }
  return { item: mapItem(item), product, total: await recomputeTotal(purchase), priceMode };
}

/**
 * صنف جديد في القائمة: منتج موجود (productId) أو منتج جديد (newProduct)،
 * يدخل المخزون فوراً. `priceMode` إجباري عندما يختلف سعر الشراء عن آخر شراء.
 * @param {(phone:string, data:object) => Promise<object>} saveProduct saveMerchantProduct
 */
async function addPurchaseItem(merchantPhone, purchaseId, input = {}, actor, saveProduct) {
  return market.withStoreProductLock(`purchase:${purchaseId}`, () => addPurchaseItemUnlocked(merchantPhone, purchaseId, input, actor, saveProduct));
}

async function addPurchaseItemUnlocked(merchantPhone, purchaseId, input, actor, saveProduct, { directManager = false } = {}) {
  const store = await market.requirePosStore(merchantPhone);
  const purchase = await assertOpen(store.phone, purchaseId);
  if (!directManager || actor?.role !== 'manager') await assertUnlocked(store.phone, purchase, input.password);
  const names = await supplierNames(store.phone, [purchase.supplier_id]);
  const supplierName = names.get(String(purchase.supplier_id)) || '';
  const quantity = Number(input.quantity);
  if (!(Number.isInteger(quantity) && quantity >= 1 && quantity <= 1_000_000)) throw new KashierError('اكتب الكمية.');
  // القائمة بالدولار: الكلفة تُكتب بالدولار وتُحوَّل للدينار بسعر صرف القائمة.
  const currency = currencyOf(purchase);
  const rawCost = currency === 'USD' ? input.costUsd ?? input.costPrice : input.costPrice;
  const explicitlyZero = rawCost !== undefined && rawCost !== null && String(rawCost).trim() !== '' && Number(rawCost) === 0;
  if (input.free === true && !explicitlyZero) throw new KashierError('كلفة الصنف المجاني يجب أن تساوي صفر.');
  if (explicitlyZero) {
    if (Boolean(input.productId) === Boolean(input.newProduct)) throw new KashierError('اختر منتجاً موجوداً أو جديداً.');
    return addFreePurchaseItem(store, purchase, input, quantity, actor, saveProduct);
  }
  const costUsd = currency === 'USD' ? cleanCostUsd(input.costUsd) : null;
  const cost = currency === 'USD' ? costFromUsd(costUsd, Number(purchase.exchange_rate || 0)) : posConfig.cleanCost(input.costPrice);
  // كل التحقق قبل أي كتابة: لا يتغيّر السعر ثم يفشل الاستلام.
  // الصلاحية للغذائية فقط (المنزلية بلا صلاحية).
  const deferExpiry = input.deferExpiry === true;
  let expiresOn = input.productId ? null : market.expiryFor(market.cleanDepartment(input.newProduct?.subCategory), input.expiresOn, deferExpiry);
  const built = posConfig.buildProductPricing({ cost, retailPct: input.retailPct, wholesalePct: input.wholesalePct });

  let product;
  let priceMode = null;
  if (input.productId) {
    product = await market.getStoreProduct(store.phone, input.productId);
    expiresOn = market.expiryFor(product.subCategory, input.expiresOn, deferExpiry);
    // بالوزن: الكمية في القائمة بالكيلو والمخزون بالغرام.
    const stockQty = quantity * stockUnit(product);
    const check = await priceCheck(store.phone, product.id, cost);
    const oldStock = Number(product.stockQuantity || 0);
    // قطع الدفعة الجديدة المؤجَّلة السعر الموجودة الآن (قبل هذا الاستلام).
    const pendingQty = product.nextPrice ? Math.max(0, oldStock - product.nextPrice.oldQtyLeft) : 0;
    // نفس سعر الدفعة المؤجَّلة: تُضاف إليها بلا سؤال.
    const samePending = Boolean(product.nextPrice && product.nextPrice.cost === cost);
    if (input.priceMode === 'layered' && product.nextPrice && !samePending) {
      throw new KashierError(
        `«${product.nameAr}» عليه سعر جديد ينتظر نفاد القديم (${fmt(product.nextPrice.retail)}). اختر «سعر موحّد».`,
      );
    }
    if (check.changed && !samePending) {
      if (!PRICE_MODES.has(String(input.priceMode))) {
        const err = new KashierError(
          `سعر الشراء تغيّر: سبق شراؤه${check.last.supplierName ? ` من ${check.last.supplierName}` : ''} بـ ${fmt(check.last.unitCost)}. اختر طريقة التسعير.`,
          409,
        );
        err.code = 'price_changed';
        err.details = check;
        throw err;
      }
      priceMode = String(input.priceMode);
    } else if (samePending) {
      priceMode = 'layered';
    }
    // «القديم بسعره»: لا يتغيّر السعر الآن، ويُؤجَّل الجديد حتى تنفد القطع القديمة.
    const layered =
      priceMode === 'layered' && oldStock > pendingQty && product.stockQuantity !== null && Boolean(product.costPrice);
    if (priceMode === 'layered' && !layered) priceMode = 'unified';
    const patch = {};
    if (!layered) Object.assign(patch, { costPrice: cost, retailPct: built.entry.retailPct, wholesalePct: built.entry.wholesalePct });
    if (input.lowStockAt !== undefined) patch.lowStockAt = input.lowStockAt === '' ? null : input.lowStockAt;
    if (Object.keys(patch).length) product = await market.updateProduct(store.phone, product.id, patch, actor);

    // الصنف يُسجّل أولاً حتى لا تدخل كمية بلا صنف في القائمة.
    const item = await run(
      db()
        .from('kashier_purchase_items')
        .insert({
          purchase_id: purchase.id,
          merchant_phone: store.phone,
          product_id: product.id,
          product_name: product.nameAr,
          barcode: product.barcode || null,
          qty: quantity,
          unit_cost: cost,
          unit_cost_usd: costUsd,
          expires_on: expiresOn,
          retail_price: built.retail,
          wholesale_price: built.wholesale,
          price_mode: priceMode || 'unified',
          created_by_name: actor.name,
        })
        .select()
        .maybeSingle(),
    );
    try {
      const result = await market.receiveStock(store.phone, product.id, stockQty, { expiresOn, deferExpiry, actor });
      product = result.product;
    } catch (error) {
      await run(db().from('kashier_purchase_items').delete().eq('id', item.id));
      throw error;
    }
    if (layered) {
      await market.setPendingPrice(store.phone, product.id, {
        cost,
        retailPct: built.entry.retailPct,
        wholesalePct: built.entry.wholesalePct,
        retail: built.retail,
        wholesale: built.wholesale,
        // كمية الدفعات الجديدة: عندما يصل المخزون إليها تكون القديمة قد نفدت.
        switchAtQty: pendingQty + stockQty,
        purchaseId: purchase.id,
        supplierName,
        at: new Date().toISOString(),
      });
      product = await market.getStoreProduct(store.phone, product.id);
    }
    const total = await recomputeTotal(purchase);
    return { item: mapItem(item), product, total, priceMode: priceMode || 'unified' };
  }

  // منتج جديد في المتجر: يُنشأ بكميته وتاريخ صلاحيته مباشرة.
  const np = input.newProduct || {};
  const newUnit = np.scaleCode ? posConfig.GRAMS_PER_KG : 1;
  const created = await market.createProduct(
    store.phone,
    {
      nameAr: np.nameAr,
      barcode: np.barcode,
      deferBarcode: np.deferBarcode === true,
      subCategory: np.subCategory,
      sectionId: np.sectionId,
      scaleCode: np.scaleCode || undefined,
      quantity: quantity * newUnit,
      expiresOn,
      deferExpiry,
      costPrice: cost,
      retailPct: input.retailPct,
      wholesalePct: input.wholesalePct,
      lowStockAt: input.lowStockAt,
    },
    saveProduct,
    actor,
  );
  let item;
  try {
    item = await run(
      db()
        .from('kashier_purchase_items')
        .insert({
          purchase_id: purchase.id,
          merchant_phone: store.phone,
          product_id: created.id,
          product_name: created.nameAr,
          barcode: created.barcode || null,
          qty: quantity,
          unit_cost: cost,
          unit_cost_usd: costUsd,
          expires_on: expiresOn,
          retail_price: created.price,
          wholesale_price: created.wholesalePrice || null,
          price_mode: 'unified',
          created_by_name: actor.name,
        })
        .select()
        .maybeSingle(),
    );
  } catch (error) {
    // لا تبقى كمية بلا صنف في القائمة.
    await market.removeReceivedStock(store.phone, created.id, quantity * newUnit, expiresOn).catch(() => {});
    throw error;
  }
  const total = await recomputeTotal(purchase);
  return { item: mapItem(item), product: created, total, priceMode: 'unified' };
}

/** حذف صنف من قائمة مفتوحة أو منتهية بكلمة المرور، وإرجاع كميته من المخزون. */
async function removePurchaseItem(merchantPhone, purchaseId, itemId, input = {}, actor) {
  const store = await market.requirePosStore(merchantPhone);
  if (String(input.password ?? '').trim() !== PURCHASE_PASSWORD) {
    throw Object.assign(new KashierError('كلمة المرور غير صحيحة.', 403), { code: 'PURCHASE_DELETE_PASSWORD' });
  }
  return market.withStoreProductLock(store.phone, async () => {
    const purchase = await loadPurchaseRow(store.phone, purchaseId);
    const item = await run(
      db().from('kashier_purchase_items').select('*').eq('id', String(itemId || '')).eq('purchase_id', purchase.id).maybeSingle(),
    );
    if (!item) throw new KashierError('الصنف غير موجود في القائمة.', 404);
    const product = await market.getStoreProduct(store.phone, item.product_id);
    const stockQty = Number(item.qty || 0) * stockUnit(product);
    // الحذف المشروط بوجود الصف يمنع إرجاع الكمية مرتين عند تكرار الطلب.
    const deleted = await run(
      db().from('kashier_purchase_items').delete().eq('id', item.id).eq('purchase_id', purchase.id).select('id'),
    );
    if (!deleted?.length) throw new KashierError('الصنف حُذف من قبل.', 409);
    await market.removeReceivedStock(store.phone, item.product_id, stockQty, item.expires_on);
    if (item.price_mode === 'layered') await market.reducePendingPrice(store.phone, item.product_id, stockQty);
    await recomputeTotal(purchase);
    await market.notify(store.phone, {
      kind: 'stock',
      text: `حذف ${actor?.name || 'موظف'} الصنف «${item.product_name}» من قائمة الشراء بتاريخ ${purchase.invoice_date}`,
      roles: ['manager', 'stock'],
      by: actor?.key,
      productId: String(item.product_id),
    });
    return getPurchase(store.phone, purchase.id);
  });
}

function requirePurchaseEditPassword(input) {
  if (String(input.password ?? '').trim() !== PURCHASE_PASSWORD) {
    throw Object.assign(new KashierError('كلمة المرور غير صحيحة.', 403), { code: 'PURCHASE_EDIT_PASSWORD' });
  }
}

async function authorizeCatalogEdit(merchantPhone, productId) {
  await market.getStoreProduct(merchantPhone, productId);
  return { authorized: true };
}

async function updateCatalogGrid(merchantPhone, productId, input = {}, actor) {
  const store = await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock(store.phone, async () => {
    const product = await market.getStoreProduct(store.phone, productId);
    const patch = {};
    for (const field of ['nameAr', 'barcode', 'stockQuantity', 'isAvailable', 'subCategory', 'sectionId', 'lowStockAt']) {
      if (input[field] !== undefined) patch[field] = input[field];
    }
    const price = (raw) => {
      const n = Number(raw);
      if (!Number.isInteger(n) || n < 1 || n > 100000000) throw new KashierError('السعر غير صحيح.');
      return n;
    };
    const pricingChanged = input.costPrice !== undefined || input.wholesalePrice !== undefined || input.price !== undefined || input.retailPct !== undefined || input.wholesalePct !== undefined;
    let pricing;
    if (pricingChanged) {
      if (product.nextPrice) throw new KashierError('للمنتج سعر مؤجل. سوِّ السعر المؤجل قبل تغيير الأسعار.', 409);
      let retail = input.price === undefined ? product.basePrice ?? product.price : price(input.price);
      const cost = input.costPrice === undefined ? product.costPrice ?? null : input.costPrice === null ? null : price(input.costPrice);
      let wholesale = input.wholesalePrice === undefined ? product.wholesalePrice ?? null : input.wholesalePrice === null ? null : price(input.wholesalePrice);
      let retailPct = null;
      let wholesalePct = null;
      if (input.retailPct !== undefined) {
        const calculated = gridPriceFromPercent(cost, input.retailPct, 'المفرد');
        retail = calculated.sale; retailPct = calculated.pct;
      }
      if (input.wholesalePct !== undefined) {
        if (input.wholesalePct === null || input.wholesalePct === '') wholesale = null;
        else {
          const calculated = gridPriceFromPercent(cost, input.wholesalePct, 'الجملة');
          wholesale = calculated.sale; wholesalePct = calculated.pct;
        }
      }
      if (wholesale !== null && (!cost || wholesale > retail)) throw new KashierError('تحقق من سعر الشراء والجملة والمفرد.');
      patch.price = retail;
      pricing = cost === null ? null : { cost, retailPct, wholesalePct, wholesale };
    }
    let batches;
    if (input.batches !== undefined) {
      if (!Array.isArray(input.batches) || input.batches.length > 12) throw new KashierError('قائمة الصلاحية غير صحيحة.');
      batches = [];
      for (const batch of input.batches) batches = posConfig.addBatch(batches, posConfig.cleanExpiryDate(batch.on), posConfig.cleanBatchQty(batch.qty));
      const stock = patch.stockQuantity === undefined ? product.stockQuantity : patch.stockQuantity;
      if (stock !== null && batches.reduce((sum, b) => sum + b.qty, 0) > Number(stock)) throw new KashierError('مجموع دفعات الصلاحية أكبر من المخزون.');
      if (!batches.length && Number(stock) > 0) throw new KashierError('أدخل تاريخ صلاحية صحيحاً للكمية المتوفرة.');
    }
    if (patch.stockQuantity !== undefined && input.expectedStockQuantity !== product.stockQuantity) throw new KashierError('تغير مخزون المنتج أثناء التعديل. أعد فتح التعديل.', 409);
    const updated = Object.keys(patch).length ? await market.updateProduct(store.phone, product.id, patch, actor, { lockHeld: true, purchasePricing: pricing, expectedStockQuantity: input.expectedStockQuantity }) : product;
    return batches ? market.setExpiryBatches(store.phone, product.id, batches) : updated;
  });
}

async function authorizePurchaseEdit(merchantPhone, purchaseId) {
  const store = await market.requirePosStore(merchantPhone);
  await loadPurchaseRow(store.phone, purchaseId);
  return { authorized: true };
}

/** تعديل سطر الشراء: القيم المحاسبية والكمية وتفاصيل المنتج. */
async function updatePurchaseItemDetails(merchantPhone, purchaseId, itemId, input = {}, actor = market.actorOf(null)) {
  return market.withStoreProductLock(`purchase:${purchaseId}`, () => updatePurchaseItemDetailsUnlocked(merchantPhone, purchaseId, itemId, input, actor));
}

async function updatePurchaseItemDetailsUnlocked(merchantPhone, purchaseId, itemId, input, actor) {
  const store = await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock(store.phone, async () => {
    const purchase = await loadPurchaseRow(store.phone, purchaseId);
    const item = await run(db().from('kashier_purchase_items').select('*').eq('id', String(itemId)).eq('purchase_id', purchase.id).maybeSingle());
    if (!item) throw new KashierError('الصنف غير موجود.', 404);
    const product = await market.getStoreProduct(store.phone, item.product_id);
    const previous = store.config?.purchaseItemDetails?.[purchase.id]?.[item.id] || {};
    const cartons = input.cartons === undefined ? previous.cartons ?? null : input.cartons === null || input.cartons === '' ? null : Number(input.cartons);
    if (cartons !== null && (!Number.isInteger(cartons) || cartons < 0 || cartons > 1000000)) throw new KashierError('عدد الكراتين غير صحيح.');
    const unit = String(input.unit ?? previous.unit ?? '').trim();
    const notes = String(input.notes ?? previous.notes ?? '').trim();
    if (unit.length > 40 || notes.length > 500) throw new KashierError('بيانات التعبئة أو الملاحظات طويلة جداً.');
    const qty = input.qty === undefined ? Number(item.qty) : Number(input.qty);
    if (!Number.isInteger(qty) || qty < 1 || qty > 1000000) throw new KashierError('الكمية غير صحيحة.');
    const usd = currencyOf(purchase) === 'USD';
    const freeReceipt = Number(item.unit_cost) === 0;
    if (freeReceipt && input.unitCost !== undefined && (String(input.unitCost).trim() === '' || Number(input.unitCost) !== 0)) throw new KashierError('كلفة الصنف المجاني صفر.');
    const sameCost = input.unitCost === undefined || Number(input.unitCost) === Number(usd ? item.unit_cost_usd : item.unit_cost);
    const costUsd = usd ? (freeReceipt ? 0 : sameCost ? Number(item.unit_cost_usd) : cleanCostUsd(input.unitCost)) : null;
    const cost = freeReceipt ? 0 : sameCost ? Number(item.unit_cost) : usd ? costFromUsd(costUsd, Number(purchase.exchange_rate)) : posConfig.cleanCost(input.unitCost);
    const name = input.productName === undefined ? item.product_name : cleanName(input.productName, 'اسم المنتج');
    const barcode = input.barcode === undefined ? String(product.barcode || '') : String(input.barcode || '').replace(/\s+/g, '').trim();
    const expiresOn = input.expiresOn === undefined ? item.expires_on || null : input.expiresOn ? posConfig.cleanExpiryDate(input.expiresOn) : null;
    const price = (raw, prior, optional = false) => {
      if (raw === undefined) return prior == null ? null : money(prior);
      if (optional && (raw === null || raw === '')) return null;
      const n = Number(raw);
      if (!Number.isInteger(n) || n < 1 || n > 100000000) throw new KashierError('سعر البيع غير صحيح.');
      return n;
    };
    let retail = price(input.retailPrice, item.retail_price);
    let wholesale = price(input.wholesalePrice, item.wholesale_price, true);
    let retailPct = null;
    let wholesalePct = null;
    if (input.retailPct !== undefined) {
      const calculated = gridPriceFromPercent(cost, input.retailPct, 'المفرد');
      retail = calculated.sale; retailPct = calculated.pct;
    }
    if (input.wholesalePct !== undefined) {
      if (input.wholesalePct === null || input.wholesalePct === '') wholesale = null;
      else {
        const calculated = gridPriceFromPercent(cost, input.wholesalePct, 'الجملة');
        wholesale = calculated.sale; wholesalePct = calculated.pct;
      }
    }
    if (retail && wholesale && wholesale > retail) throw new KashierError('سعر الجملة أكبر من سعر المفرد.');
    const delta = (qty - Number(item.qty)) * stockUnit(product);
    const dateChanged = expiresOn !== (item.expires_on || null);
    const pricingChanged = cost !== Number(item.unit_cost) || retail !== (item.retail_price == null ? null : money(item.retail_price)) || wholesale !== (item.wholesale_price == null ? null : money(item.wholesale_price));
    if (product.nextPrice && (delta || pricingChanged)) throw new KashierError('للمنتج سعر مؤجل قيد التطبيق. سوِّ السعر المؤجل قبل تعديل الكمية أو الأسعار.', 409);
    const oldStock = Number(product.stockQuantity || 0);
    if (oldStock + delta < 0 || oldStock + delta > 1000000) throw new KashierError('كمية المخزون لا تسمح بهذا التصحيح.', 409);
    // لا ننقل تاريخ صلاحية كمية سبق بيعها أو كمية غير متاحة في الدفعة.
    const oldBatches = (product.expiry?.batches || []).map(({ on, qty }) => ({ on, qty }));
    let batches = oldBatches;
    if (dateChanged || delta) {
      const oldDate = item.expires_on || null;
      const oldQty = Number(item.qty) * stockUnit(product);
      const available = oldDate ? (batches.find((b) => b.on === oldDate)?.qty || 0) : Math.max(0, oldStock - batches.reduce((sum, b) => sum + b.qty, 0));
      const remove = dateChanged ? oldQty : Math.max(0, -delta);
      if (remove > available) throw new KashierError('كمية الدفعة المتبقية لا تسمح بتصحيح الكمية أو الصلاحية.', 409);
      if (oldDate && remove) batches = posConfig.removeBatchQty(batches, oldDate, remove);
      const add = dateChanged ? qty * stockUnit(product) : Math.max(0, delta);
      if (expiresOn && add) batches = posConfig.addBatch(batches, expiresOn, add);
    }
    const latest = (await run(db().from('kashier_purchase_items').select('id').eq('merchant_phone', store.phone).eq('product_id', product.id).gt('unit_cost', 0).order('created_at', { ascending: false }).limit(1)))?.[0];
    const updateCatalogPricing = pricingChanged && !item.merge_data && (freeReceipt ? item.price_mode === 'free_new' && !latest : latest?.id === item.id);
    const productPatch = {};
    if (name !== item.product_name && name !== product.nameAr) productPatch.nameAr = name;
    if (barcode !== String(product.barcode || '')) productPatch.barcode = barcode;
    if (updateCatalogPricing && retail) productPatch.price = retail;
    const oldPricing = store.pricing?.byProduct?.[product.id] || null;
    const newPricing = updateCatalogPricing ? { cost, retailPct, wholesalePct, wholesale } : undefined;
    const oldRow = { product_name: item.product_name, barcode: item.barcode, qty: item.qty, unit_cost: item.unit_cost, unit_cost_usd: item.unit_cost_usd, expires_on: item.expires_on, retail_price: item.retail_price, wholesale_price: item.wholesale_price };
    const patch = { product_name: name, barcode: barcode || null, qty, unit_cost: cost, unit_cost_usd: costUsd, expires_on: expiresOn, retail_price: retail, wholesale_price: wholesale };
    if (item.merge_data) {
      oldRow.line_cost_iqd = item.line_cost_iqd;
      oldRow.line_cost_usd = item.line_cost_usd;
      patch.line_cost_iqd = sameCost && qty === Number(item.qty) ? item.line_cost_iqd : money(cost * qty);
      patch.line_cost_usd = usd ? (sameCost && qty === Number(item.qty) ? item.line_cost_usd : cents(costUsd * qty) / 100) : null;
    }
    let productSaved = false, stockSaved = false, rowSaved = false, configSaved = false;
    try {
      if (Object.keys(productPatch).length || updateCatalogPricing) {
        await market.updateProduct(store.phone, product.id, productPatch, actor, { lockHeld: true, purchasePricing: newPricing });
        productSaved = true;
      }
      if (delta) {
        await market.correctPurchaseStock(store, product.id, delta);
        stockSaved = true;
      }
      await market.updatePosConfig(store.phone, (config) => {
        const details = config.purchaseItemDetails ||= {};
        (details[purchase.id] ||= {})[item.id] = { cartons, unit, notes };
        if (dateChanged || delta) {
          const expiry = posConfig.readExpiry(config);
          if (batches.length) expiry.byProduct[product.id] = batches;
          else delete expiry.byProduct[product.id];
          config.expiry = expiry;
        }
      });
      configSaved = true;
      await run(db().from('kashier_purchase_items').update(patch).eq('id', item.id).eq('purchase_id', purchase.id));
      rowSaved = true;
      await recomputeTotal(purchase);
    } catch (error) {
      // استرجاع الأجزاء التي كُتبت قبل فشل عملية الحفظ.
      if (rowSaved) {
        await run(db().from('kashier_purchase_items').update(oldRow).eq('id', item.id)).catch(console.error);
        await recomputeTotal(purchase).catch(console.error);
      }
      if (configSaved) await market.updatePosConfig(store.phone, (config) => {
        const list = config.purchaseItemDetails?.[purchase.id];
        if (list) list[item.id] = previous;
        if (dateChanged || delta) {
          const expiry = posConfig.readExpiry(config);
          if (oldBatches.length) expiry.byProduct[product.id] = oldBatches;
          else delete expiry.byProduct[product.id];
          config.expiry = expiry;
        }
      }).catch(console.error);
      if (stockSaved) await market.correctPurchaseStock(store, product.id, -delta).catch(console.error);
      if (productSaved) await market.updateProduct(store.phone, product.id, { nameAr: product.nameAr, barcode: product.barcode || '', price: product.basePrice ?? product.price }, actor, { lockHeld: true, purchasePricing: oldPricing }).catch(console.error);
      throw error;
    }
    return getPurchase(store.phone, purchase.id);
  });
}

async function completePurchaseItemExpiry(merchantPhone, purchaseId, itemId, input = {}) {
  const store = await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock(store.phone, async () => {
    const purchase = await loadPurchaseRow(store.phone, purchaseId);
    const item = await run(db().from('kashier_purchase_items').select('*').eq('id', String(itemId)).eq('purchase_id', purchase.id).maybeSingle());
    if (!item) throw new KashierError('الصنف غير موجود.', 404);
    if (item.expires_on) throw new KashierError('تاريخ هذه الدفعة مسجل مسبقاً.', 409);
    const date = posConfig.cleanExpiryDate(input.expiresOn);
    const product = await market.getStoreProduct(store.phone, item.product_id);
    const existing = (product.expiry?.batches || []).map(b => ({on:b.on,qty:b.qty}));
    const pending = Number(product.stockQuantity || 0) - existing.reduce((sum,b) => sum+b.qty,0);
    const qty = Number(item.qty) * stockUnit(product);
    if (pending < qty) throw new KashierError('الكمية غير المسجلة الصلاحية أقل من كمية الدفعة. راجع المنتج والمخزون.', 409);
    await market.setExpiryBatches(store.phone, product.id, posConfig.addBatch(existing,date,qty));
    await run(db().from('kashier_purchase_items').update({expires_on:date}).eq('id',item.id).eq('purchase_id',purchase.id));
    return getPurchase(store.phone,purchase.id);
  });
}

/** حذف قائمة فارغة فقط، مع التحقق من كلمة المرور والدفعات المالية. */
async function deletePurchase(merchantPhone, purchaseId, input = {}) {
  const store = await market.requirePosStore(merchantPhone);
  if (String(input.password ?? '').trim() !== PURCHASE_PASSWORD) throw new KashierError('كلمة المرور غير صحيحة.', 403);
  return market.withStoreProductLock(`purchase:${purchaseId}`, () => market.withStoreProductLock(store.phone, async () => {
    const purchase = await getPurchase(store.phone, purchaseId);
    if (purchase.items?.length) throw Object.assign(new KashierError('لا يمكن حذف القائمة وفيها أصناف. احذف جميع الأصناف من القائمة أولاً.', 409), { code: 'PURCHASE_NOT_EMPTY' });
    if (purchase.payments?.length) throw new KashierError('القائمة تحتوي دفعات مالية مسجلة. يجب تسوية الدفعات قبل حذفها.', 409);
    const deleted = await run(db().from('kashier_purchases').delete().eq('id', purchase.id).eq('merchant_phone', store.phone).select('id'));
    if (!deleted?.length) throw new KashierError('القائمة غير موجودة.', 404);
    return { deleted: true, id: purchase.id };
  }));
}

// ── حذف منتج أُضيف بالخطأ ─────────────────────────────────────────────────

/** هل بيع المنتج من الكاشير أو طُلب من التطبيق؟ */
async function productWasSold(store, productId) {
  const [sales, orders] = await Promise.all([
    run(
      db()
        .from('kashier_pos_sales')
        .select('id')
        .eq('merchant_phone', store.phone)
        .contains('items', JSON.stringify([{ productId }]))
        .limit(1),
    ),
    run(
      db()
        .from('customer_orders')
        .select('id')
        .in('merchant_phone', market.phonesOf(store))
        .contains('order_payload', { lineItems: [{ productId }] })
        .limit(1),
    ),
  ]);
  return Boolean(sales?.length || orders?.length);
}

/**
 * حذف منتج نهائياً (المدير): من المنتجات والمخزون ومن القوائم المفتوحة التي أُدخل فيها.
 * لا يُحذف ما بيع منه (الفواتير والاسترجاع يحتاجانه) ولا ما في قائمة منتهية (حساب التاجر).
 */
async function deleteProduct(merchantPhone, productId, actor) {
  const store = await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock(store.phone, async () => {
    const product = await market.getStoreProduct(store.phone, productId);
    if (await productWasSold(store, product.id)) {
      throw new KashierError(`لا يمكن حذف «${product.nameAr}» لأنه بيع من قبل. اجعله «غير متوفر» بدل الحذف.`, 409);
    }
    const items =
      (await run(
        db()
          .from('kashier_purchase_items')
          .select('id, purchase_id')
          .eq('merchant_phone', store.phone)
          .eq('product_id', product.id),
      )) || [];
    const purchaseIds = [...new Set(items.map((i) => i.purchase_id))];
    const lists = purchaseIds.length ? (await run(db().from('kashier_purchases').select('*').in('id', purchaseIds))) || [] : [];
    const closed = lists.find((p) => p.status !== 'open');
    if (closed) {
      const names = await supplierNames(store.phone, [closed.supplier_id]);
      throw new KashierError(
        `«${product.nameAr}» في قائمة منتهية (${names.get(String(closed.supplier_id)) || 'تاجر'} ${closed.invoice_date}). أعد فتح القائمة أولاً.`,
        409,
      );
    }
    // القوائم أولاً: إن تعذّر حذف المنتج بعدها تكفي إعادة المحاولة.
    if (items.length) {
      await run(db().from('kashier_purchase_items').delete().in('id', items.map((i) => i.id)));
      for (const list of lists) await recomputeTotal(list);
    }
    await market.removeProduct(store, product, actor);
    return { deleted: true, id: product.id, purchaseIds: purchaseIds.map(String) };
  });
}

// ── التسديد ───────────────────────────────────────────────────────────────

async function addPayment(merchantPhone, purchaseId, input = {}, actor) {
  return market.withStoreProductLock(`purchase:${purchaseId}`, () => addPaymentUnlocked(merchantPhone, purchaseId, input, actor));
}

async function addPaymentUnlocked(merchantPhone, purchaseId, input, actor) {
  const store = await market.requirePosStore(merchantPhone);
  const row = await loadPurchaseRow(store.phone, purchaseId);
  if (row.payment_type === 'cash') throw new KashierError('هذه القائمة مدفوعة نقداً.');
  const currency = currencyOf(row);
  const amount = cleanAmount(input.amount, 'المبلغ', currency);
  const remaining = remainingOf(row);
  if (cents(amount) > cents(remaining)) throw new KashierError(`المبلغ أكبر من المتبقي (${fmtIn(remaining, currency)}).`);
  const paidOn = input.paidOn ? cleanDate(input.paidOn, 'تاريخ الدفع') : market.baghdadToday();
  if (paidOn > market.baghdadToday()) throw new KashierError('تاريخ الدفع بعد اليوم.');
  const payment = await run(
    db().from('kashier_purchase_payments').insert({
      purchase_id: row.id,
      merchant_phone: store.phone,
      amount,
      paid_on: paidOn,
      note: String(input.note || '').trim().slice(0, 120) || null,
      created_by_name: actor.name,
    }).select('id').maybeSingle(),
  );
  const payments = (await run(db().from('kashier_purchase_payments').select('amount').eq('purchase_id', row.id))) || [];
  const paid = payments.reduce((sum, p) => sum + cents(p.amount), 0) / 100;
  // دفعتان في نفس اللحظة تجاوزتا المتبقي: تُلغى هذه.
  if (cents(paid) > cents(row.total) && payment?.id) {
    await run(db().from('kashier_purchase_payments').delete().eq('id', payment.id));
    throw new KashierError('سُجّلت دفعة أخرى الآن. راجع المتبقي وحاول مجدداً.', 409);
  }
  await run(db().from('kashier_purchases').update({ paid }).eq('id', row.id));
  return getPurchase(store.phone, row.id);
}

/** قوائم آجلة اقترب موعد تسديدها أو فات (للإشعارات). */
async function duePayments(merchantPhone, today = market.baghdadToday()) {
  const store = await market.requirePosStore(merchantPhone);
  const limit = new Date(`${today}T00:00:00Z`);
  limit.setUTCDate(limit.getUTCDate() + DUE_WARN_DAYS);
  let rows;
  try {
    rows = await run(
      db()
        .from('kashier_purchases')
        .select('*')
        .eq('merchant_phone', store.phone)
        .neq('payment_type', 'cash')
        .lte('due_date', limit.toISOString().slice(0, 10)),
    );
  } catch (error) {
    if (error?.status === 503) return [];
    throw error;
  }
  const open = (rows || []).filter((r) => r.due_date && remainingOf(r) > 0);
  const names = await supplierNames(store.phone, open.map((r) => r.supplier_id));
  return open
    .map((r) => ({
      purchaseId: String(r.id),
      supplierName: names.get(String(r.supplier_id)) || '',
      invoiceNo: String(r.invoice_no || ''),
      remaining: remainingOf(r),
      currency: currencyOf(r),
      dueDate: String(r.due_date),
      daysLeft: posConfig.daysBetween(today, String(r.due_date)),
    }))
    .sort((a, b) => a.dueDate.localeCompare(b.dueDate));
}

// Batch approval applies only to one purchase. It cannot invoke delete, sales, or payment endpoints.
const BATCH_CREATE_FIELDS = ['supplierId','supplierName','supplierPhone','invoiceNo','invoiceDate','paymentType','currency','exchangeRate','dueDate'];
const BATCH_ADD_FIELDS = ['productId','newProduct','quantity','costPrice','costUsd','free','retailPrice','wholesalePrice','retailPct','wholesalePct','expiresOn','deferExpiry','priceMode','lowStockAt'];
const BATCH_NEW_PRODUCT_FIELDS = ['nameAr','barcode','deferBarcode','subCategory','sectionId','scaleCode'];
const BATCH_CORRECTION_FIELDS = ['productName','barcode','qty','unitCost','retailPrice','wholesalePrice','retailPct','wholesalePct','expiresOn','cartons','unit','notes'];

function batchFields(value, fields) {
  if (!value || typeof value !== 'object' || Array.isArray(value) ||
      Object.keys(value).some(key => !fields.includes(key))) {
    throw new KashierError('تحتوي المسودة على عملية أو حقل غير مسموح به ضمن اعتماد المشتريات.');
  }
  return value;
}

function canonicalBatch(value) {
  if (Array.isArray(value)) return value.map(canonicalBatch);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(key => [key,canonicalBatch(value[key])]));
  return value;
}

function batchHash(value) {
  return createHash('sha256').update(JSON.stringify(canonicalBatch(value))).digest('hex');
}

function batchQuantity(value) {
  if (!Number.isInteger(value) || value < 1 || value > 1000000) throw new KashierError('كمية الصنف غير صحيحة.');
  return value;
}

function batchCost(value, currency) {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) throw new KashierError('حدد تكلفة الصنف صراحةً، والصفر للأصناف المجانية.');
  if (value === 0) return 0;
  return currency === 'USD' ? cleanCostUsd(value) : posConfig.cleanCost(value);
}

async function previewPurchaseBatch(merchantPhone, input = {}) {
  const store = await market.requirePosStore(merchantPhone);
  const plan = batchFields(input, ['purchaseId','purchase','operations','expectedTotal']);
  if (Boolean(plan.purchaseId) === Boolean(plan.purchase)) throw new KashierError('حدد قائمة واحدة موجودة أو بيانات قائمة جديدة.');
  if (!Array.isArray(plan.operations) || !plan.operations.length || plan.operations.length > PURCHASE_BATCH_MAX) throw new KashierError(`أدخل من صنف واحد إلى ${PURCHASE_BATCH_MAX} صنف.`);
  if (typeof plan.expectedTotal !== 'number' || !Number.isFinite(plan.expectedTotal) || plan.expectedTotal < 0) throw new KashierError('أدخل إجمالي الفاتورة المتوقع.');
  let existing;
  let plannedSupplierName;
  if (plan.purchaseId) existing = await getPurchase(store.phone, plan.purchaseId);
  else {
    batchFields(plan.purchase, BATCH_CREATE_FIELDS);
    if (!['cash','credit'].includes(plan.purchase.paymentType)) throw new KashierError('الدفعات المالية تحتاج إجراء اعتماد منفصلاً.');
    if (!plan.purchase.supplierId && !plan.purchase.supplierName) throw new KashierError('حدد التاجر.');
    if (plan.purchase.supplierId) {
      const supplier=await run(db().from('kashier_suppliers').select('id,name').eq('merchant_phone',store.phone).eq('id',plan.purchase.supplierId).maybeSingle());
      if(!supplier)throw new KashierError('التاجر غير موجود.',404);
      plannedSupplierName=supplier.name;
    } else plannedSupplierName=cleanName(plan.purchase.supplierName);
    if (plan.purchase.invoiceDate && cleanDate(plan.purchase.invoiceDate,'تاريخ القائمة') > market.baghdadToday()) throw new KashierError('تاريخ القائمة بعد اليوم.');
    if (plan.purchase.currency === 'USD') cleanRate(plan.purchase.exchangeRate);
  }
  const currency = existing?.currency ?? (plan.purchase.currency === 'USD' ? 'USD' : 'IQD');
  const before = existing?.total ?? 0;
  const rows = [];
  const corrections = new Set();
  const sections = plan.operations.some(op => op?.kind === 'add' && op.item?.newProduct)
    ? await market.readStoreSections(store.phone) : [];
  const productIds = [...new Set(plan.operations.filter(op => op?.kind === 'add' && op.item?.productId).map(op => String(op.item.productId)))];
  const products = new Map();
  for (let offset = 0; offset < productIds.length; offset += 100) {
    const page = await market.listStoreProductsByIds(store.phone, productIds.slice(offset, offset + 100), { maintenance: false });
    for (const product of page) products.set(String(product.id), product);
  }
  // Preload only the last positive purchase cost, in bounded parallel groups.
  const lastCosts = new Map();
  const paidIds = [...new Set(plan.operations.filter(op => op?.kind === 'add' && op.item?.productId && Number(currency === 'USD' ? op.item.costUsd ?? op.item.costPrice : op.item.costPrice) > 0).map(op => String(op.item.productId)))];
  for (let offset = 0; offset < paidIds.length; offset += 12) {
    await Promise.all(paidIds.slice(offset, offset + 12).map(async id => {
      const latest = (await run(db().from('kashier_purchase_items').select('unit_cost').eq('merchant_phone', store.phone)
        .eq('product_id', id).gt('unit_cost', 0).order('created_at', { ascending: false }).limit(1)))?.[0];
      lastCosts.set(id, latest ? money(latest.unit_cost) : products.get(id)?.costPrice || null);
    }));
  }
  let total = existing ? existing.items.reduce((sum,item)=>sum + (currency==='USD'?(item.merge?item.lineTotalUsd:Number(item.unitCostUsd)*item.qty):item.lineTotal),0) : 0;
  for (let index = 0; index < plan.operations.length; index++) {
    const op = plan.operations[index];
    if (op?.kind === 'add') {
      batchFields(op, ['kind','item']);
      if (existing?.status === 'closed') throw new KashierError('القائمة منتهية. أعد فتحها قبل إضافة أصناف.');
      const item = batchFields(op.item, BATCH_ADD_FIELDS);
      if (Boolean(item.productId) === Boolean(item.newProduct)) throw new KashierError('حدد منتجاً موجوداً أو جديداً.');
      const qty = batchQuantity(item.quantity);
      const cost = batchCost(currency === 'USD' ? item.costUsd ?? item.costPrice : item.costPrice, currency);
      if (item.free === true && cost !== 0) throw new KashierError('تكلفة الصنف المجاني يجب أن تكون صفراً.');
      let name, product, built, sectionId;
      if (item.productId) {
        product = products.get(String(item.productId));
        if (!product) throw new KashierError('المنتج غير موجود في متجرك.', 404);
        name = product.nameAr;
        market.expiryFor(product.subCategory,item.expiresOn,item.deferExpiry===true);
        if (cost > 0) {
          const iqd = currency === 'USD' ? costFromUsd(cost,existing?.exchangeRate ?? Number(plan.purchase.exchangeRate)) : cost;
          const previousCost = lastCosts.get(String(product.id));
          if (previousCost && previousCost !== iqd && !PRICE_MODES.has(item.priceMode) && product.nextPrice?.cost !== iqd) throw new KashierError('اختر طريقة التسعير للصنف: '+name);
        }
      } else {
        batchFields(item.newProduct,BATCH_NEW_PRODUCT_FIELDS);
        name = market.cleanProductName(item.newProduct.nameAr);
        const department = market.cleanDepartment(item.newProduct.subCategory);
        try {
          sectionId = market.resolveNewProductSection(sections, item.newProduct.sectionId, department);
        } catch (error) {
          if (error instanceof KashierError) {
            error.message = `الصنف ${index + 1} «${name}»: ${error.message}`;
            error.details = { ...error.details, index: index + 1, productName: name };
          }
          throw error;
        }
        market.cleanBarcode(item.newProduct.barcode);
        market.expiryFor(department,item.expiresOn,item.deferExpiry===true);
        if (cost === 0 && (!Number.isInteger(item.retailPrice) || item.retailPrice < 1)) throw new KashierError('حدد سعر بيع المنتج المجاني الجديد: '+name);
      }
      if (cost > 0) {
        const iqd = currency === 'USD' ? costFromUsd(cost,existing?.exchangeRate ?? Number(plan.purchase.exchangeRate)) : cost;
        built=posConfig.buildProductPricing({cost:iqd,retailPct:item.retailPct,wholesalePct:item.wholesalePct});
      }
      const line = amountIn(cost * qty,currency);
      total += cost*qty;
      const retailPrice = built?.retail ?? (product ? product.basePrice??product.price : item.retailPrice);
      const wholesalePrice = built ? built.wholesale : product ? product.wholesalePrice??null : item.wholesalePrice??null;
      if (wholesalePrice!==null&&(!Number.isInteger(wholesalePrice)||wholesalePrice<1||wholesalePrice>retailPrice)) throw new KashierError('سعر الجملة غير صحيح للصنف: '+name);
      rows.push({index:index+1,kind:'add',name,qty,unitCost:cost,lineTotal:line,retailPrice,wholesalePrice,free:cost===0,...(sectionId!==undefined?{sectionId}:{} )});
    } else if (op?.kind === 'correct') {
      batchFields(op, ['kind','itemId','patch']);
      const item = existing?.items.find(row=>row.id === op.itemId);
      if (!item || corrections.has(op.itemId)) throw new KashierError('حدد سطر تصحيح واحداً موجوداً في القائمة لكل عملية.');
      corrections.add(op.itemId);
      const patch = batchFields(op.patch,BATCH_CORRECTION_FIELDS);
      if (!Object.keys(patch).length) throw new KashierError('حدد التصحيح المطلوب.');
      const priorCost = currency === 'USD' ? item.unitCostUsd : item.unitCost;
      const qty = patch.qty === undefined ? item.qty : batchQuantity(patch.qty);
      const cost = patch.unitCost === undefined || Number(patch.unitCost)===priorCost ? priorCost : batchCost(patch.unitCost,currency);
      if ((priorCost===0)!==(cost===0)) throw new KashierError('لا يمكن تحويل صنف مدفوع إلى مجاني أو العكس ضمن التصحيح.');
      if (patch.productName !== undefined) cleanName(patch.productName,'اسم المنتج');
      if (patch.expiresOn) posConfig.cleanExpiryDate(patch.expiresOn);
      if (patch.retailPrice !== undefined && (!Number.isInteger(patch.retailPrice)||patch.retailPrice<1||patch.retailPrice>100000000)) throw new KashierError('سعر البيع غير صحيح.');
      if (patch.wholesalePrice != null && (!Number.isInteger(patch.wholesalePrice)||patch.wholesalePrice<1||patch.wholesalePrice>100000000)) throw new KashierError('سعر الجملة غير صحيح.');
      const iqdCost=currency==='USD'?(cost===0?0:costFromUsd(cost,existing.exchangeRate)):cost;
      if(patch.retailPct!==undefined)gridPriceFromPercent(iqdCost,patch.retailPct,'المفرد');
      if(patch.wholesalePct!=null)gridPriceFromPercent(iqdCost,patch.wholesalePct,'الجملة');
      const previousLine = item.merge ? (currency==='USD'?item.lineTotalUsd:item.lineTotal) : priorCost*item.qty;
      const sameLine = cost===priorCost && qty===item.qty;
      const line = sameLine&&item.merge ? previousLine : amountIn(cost*qty,currency);
      total += (item.merge?line:cost*qty)-previousLine;
      rows.push({index:index+1,kind:'correct',name:patch.productName??item.productName,itemId:item.id,qty,unitCost:cost,lineTotal:line,previousQty:item.qty,previousUnitCost:priorCost,changes:patch});
    } else throw new KashierError('اعتماد القائمة يقتصر على الإضافة والتصحيح.');
  }
  total = amountIn(total,currency);
  if (total !== amountIn(plan.expectedTotal,currency)) throw new KashierError('إجمالي المسودة '+fmtIn(total,currency)+' لا يطابق إجمالي الفاتورة '+fmtIn(plan.expectedTotal,currency)+'. راجع الأصناف قبل الاعتماد.',409);
  if (existing?.payments?.length && existing.paid > total) throw new KashierError('التصحيح يجعل المدفوع أكبر من إجمالي القائمة. يلزم تسوية مالية مستقلة.',409);
  const snapshot = existing ? {id:existing.id,status:existing.status,currency:existing.currency,exchangeRate:existing.exchangeRate,total:existing.total,paid:existing.paid,items:existing.items} : null;
  return {revision:batchHash({plan,snapshot,rows,plannedSupplierName,total}),purchaseId:existing?.id??null,invoiceNo:existing?.invoiceNo??plan.purchase?.invoiceNo??'',supplierName:existing?.supplierName??plannedSupplierName??'',currency,before,total,rows};
}

function cleanBatchId(id) {
  if (typeof id !== 'string' || !/^[a-zA-Z0-9-]{16,80}$/.test(id)) throw new KashierError('معرف الاعتماد غير صحيح.');
  return id;
}

async function getPurchaseBatch(merchantPhone,id) {
  const store = await market.requirePosStore(merchantPhone);
  const found = store.config?.purchaseBatchApprovals?.[cleanBatchId(id)];
  if (!found) throw new KashierError('اعتماد القائمة غير موجود.',404);
  if (found.status === 'executing' && !activeBatchStarts.has(`${store.phone}:${id}`) &&
      Date.now() - Date.parse(found.updatedAt || found.startedAt) > PURCHASE_BATCH_STALE_MS) {
    return { ...found, status: 'review_required', error: 'توقف تقدم الاعتماد. راجع البنود المحفوظة قبل إنشاء اعتماد جديد.' };
  }
  return found;
}

async function applyPurchaseBatch(merchantPhone,input={},actor,saveProduct,{background=false,directManager=false}={}) {
  const store = await market.requirePosStore(merchantPhone);
  if (actor?.role !== 'manager') throw new KashierError('الاعتماد الجماعي للمدير فقط.',403);
  if (!directManager) requirePurchaseEditPassword(input);
  batchFields(input,['batchId','revision','plan','password']);
  const id = cleanBatchId(input.batchId);
  const plan = input.plan;
  const key = `${store.phone}:${id}`;
  const active = activeBatchStarts.get(key);
  if (active) {
    if (active.revision !== input.revision) throw new KashierError('معرف الاعتماد مستعمل لمسودة أخرى.',409);
    return active.started;
  }
  if (store.config?.purchaseBatchApprovals?.[id]) {
    const previous = await getPurchaseBatch(store.phone, id);
    if (previous.revision !== input.revision) throw new KashierError('معرف الاعتماد مستعمل لمسودة أخرى.',409);
    return previous;
  }
  const detach = background && Array.isArray(plan?.operations) && plan.operations.length > PURCHASE_BATCH_BACKGROUND_AT;
  let notifyStarted, rejectStarted;
  const started = detach ? new Promise((resolve, reject) => { notifyStarted = resolve; rejectStarted = reject; }) : null;
  if (detach) activeBatchStarts.set(key, { revision: input.revision, started });
  const task = market.withStoreProductLock(`purchase-batch:${key}`, async()=>{
    let record;
    const existing = await market.requirePosStore(store.phone);
    const previous = existing.config?.purchaseBatchApprovals?.[id];
    if (previous) {
      if (previous.revision !== input.revision) throw new KashierError('معرف الاعتماد مستعمل لمسودة أخرى.',409);
      return previous;
    }
    const execute=async()=>{
      const preview=await previewPurchaseBatch(store.phone,plan);
      if(preview.revision!==input.revision)throw Object.assign(new KashierError('تغيرت القائمة أو المسودة. أعد المراجعة والاعتماد.',409),{code:'PURCHASE_BATCH_STALE'});
      record={id,revision:preview.revision,status:'executing',purchaseId:preview.purchaseId,total:preview.total,currency:preview.currency,totalOperations:plan.operations.length,results:[],firstOperation:plan.operations[0],startedAt:new Date().toISOString()};
      const checkpoint=()=>market.updatePosConfig(store.phone,config=>{
        record.updatedAt = new Date().toISOString();
        (config.purchaseBatchApprovals ||= {})[id]=JSON.parse(JSON.stringify(record));
      });
      await checkpoint();
      // A long approved list keeps the same lock until completion. The HTTP client
      // receives the durable checkpoint immediately and polls the existing status API.
      if (notifyStarted) notifyStarted(JSON.parse(JSON.stringify(record)));
      try {
        if(!record.purchaseId){
          const purchase=await createPurchase(store.phone,{...plan.purchase,requireNoOpenSupplierPurchase:true},actor);
          record.purchaseId=purchase.id;
          await checkpoint();
        }
        const applyRows=async()=>{
          for(let index=0;index<plan.operations.length;index++){
            const operation=plan.operations[index];
            record.currentOperation=index+1;
            await checkpoint();
            const result=operation.kind==='add'
              ? await addPurchaseItemUnlocked(store.phone,record.purchaseId,{...operation.item,password:input.password},actor,saveProduct,{directManager})
              : await updatePurchaseItemDetailsUnlocked(store.phone,record.purchaseId,operation.itemId,operation.patch,actor);
            record.results.push({index:index+1,kind:operation.kind,itemId:result.item?.id??operation.itemId,status:'completed'});
            record.currentOperation=null;
            await checkpoint();
          }
          const saved=await getPurchase(store.phone,record.purchaseId);
          record.actualTotal=saved.total;
          record.status=saved.total===record.total?'completed':'review_required';
        };
        // A newly created list gets its own lock before receiving any stock.
        if(plan.purchaseId)await applyRows();
        else await market.withStoreProductLock(`purchase:${record.purchaseId}`,applyRows);
      }catch(error){
        record.status='review_required';
        const knownSectionError = ['SECTION_REQUIRED','SECTION_NOT_FOUND','SECTION_DEPARTMENT_MISMATCH'].includes(error?.code || error?.message);
        record.error = error instanceof KashierError ? error.message : knownSectionError
          ? 'تعذر حفظ الصنف لأن فئته غير محددة أو غير صالحة.'
          : 'تعذر تأكيد تنفيذ العملية. تحقق من القائمة قبل إعادة أي طلب.';
        if (knownSectionError) record.errorCode = error.code || error.message;
        console.error('kashier purchase batch stopped', { batchId: id, purchaseId: record.purchaseId, operation: record.currentOperation ?? null, code: error?.code || (knownSectionError ? error.message : error?.name || 'UNKNOWN'), message: error?.message });
      }
      record.finishedAt=new Date().toISOString();
      await checkpoint();
      return record;
    };
    return plan?.purchaseId ? market.withStoreProductLock(`purchase:${plan.purchaseId}`,execute) : execute();
  });
  if (!detach) return task;
  void task.then(notifyStarted, error => {
    rejectStarted(error);
    console.error('kashier background purchase batch error', { batchId: id, code: error?.code || error?.name });
  }).finally(() => activeBatchStarts.delete(key));
  return started;
}

/**
 * Release only terminal, zero-result approvals with positive evidence of no writes.
 * The original checkpoint remains permanently recorded and cannot be replayed.
 */
async function reconcilePurchaseBatches(merchantPhone,input={},actor) {
  if(actor?.role!=='manager')throw new KashierError('تسوية طلبات الشراء للمدير فقط.',403);
  const purchaseId=String(input.purchaseId||'');
  const requested=input.batches;
  if(!purchaseId||!Array.isArray(requested)||!requested.length||requested.length>50)throw new KashierError('حدد القائمة وطلبات المراجعة.');
  const ids=requested.map(entry=>cleanBatchId(entry.batchId));
  if(new Set(ids).size!==ids.length)throw new KashierError('توجد معرفات مكررة.');
  const store=await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock('purchase:'+purchaseId,async()=>{
    await loadPurchaseRow(store.phone,purchaseId);
    const verified=[];
    for(let i=0;i<requested.length;i++){
      const entry=requested[i],id=ids[i],record=await getPurchaseBatch(store.phone,id);
      if(record.purchaseId!==purchaseId||record.revision!==entry.revision)throw new KashierError('الطلب لا يطابق القائمة أو المعاينة.',409);
      if(record.status==='reconciled'){verified.push({id,revision:record.revision,resolution:record.resolution,already:true});continue;}
      if(record.status!=='review_required'||!Array.isArray(record.results)||record.results.length!==0||record.currentOperation!==1||!record.finishedAt)
        throw new KashierError('الطلب لا يمثل توقفاً مؤكداً قبل أول بند؛ يلزم تدقيق مستقل.',409);
      const started=Date.parse(record.startedAt),finished=Date.parse(record.finishedAt);
      if(!Number.isFinite(started)||!Number.isFinite(finished)||finished<started)throw new KashierError('وقت تنفيذ الطلب غير صالح.',409);
      const from=new Date(started-10000).toISOString(),to=new Date(finished+10000).toISOString();
      const op=record.firstOperation||entry.firstOperation;
      if(!op||record.firstOperation&&entry.firstOperation&&batchHash(record.firstOperation)!==batchHash(entry.firstOperation))throw new KashierError('تعذر مطابقة العملية الأولى.',409);
      const rows=await run(db().from('kashier_purchase_items').select('id').eq('merchant_phone',store.phone).eq('purchase_id',purchaseId).gte('created_at',from).lte('created_at',to).limit(1));
      if(rows?.length)throw new KashierError('ظهرت بنود مشتريات خلال وقت التنفيذ؛ يلزم تدقيق مستقل.',409);
      let method;
      if(op.kind==='add'&&op.item?.newProduct&&!op.item.productId){
        const created=await run(db().from('merchant_products').select('id').in('phone',market.phonesOf(store)).gte('created_at',from).lte('created_at',to).limit(1));
        if(created?.length)throw new KashierError('ظهرت منتجات خلال وقت التنفيذ؛ يلزم تدقيق مستقل.',409);
        method='no_new_product_or_receipt';
      }else if(op.kind==='correct'&&op.itemId&&op.patch?.barcode&&Object.keys(op.patch).every(key=>['barcode','productName'].includes(key))&&String(record.error||'').includes('الباركود مسجّل لمنتج آخر')){
        const item=await run(db().from('kashier_purchase_items').select('*').eq('merchant_phone',store.phone).eq('purchase_id',purchaseId).eq('id',op.itemId).maybeSingle());
        if(!item)throw new KashierError('تعذر العثور على السطر المستهدف.',409);
        const product=await run(db().from('merchant_products').select('id,barcode,name_ar,updated_at').in('phone',market.phonesOf(store)).eq('id',String(item.product_id)).maybeSingle());
        const duplicate=await run(db().from('merchant_products').select('id').in('phone',market.phonesOf(store)).eq('barcode',op.patch.barcode).neq('id',String(item.product_id)).limit(1));
        if(!product||!duplicate?.length||String(item.barcode||'')===op.patch.barcode||String(product.barcode||'')===op.patch.barcode||
           (op.patch.productName&&String(item.product_name||'')===op.patch.productName)||
           !Number.isFinite(Date.parse(product.updated_at))||Date.parse(product.updated_at)>=started)
          throw new KashierError('تغيرت بيانات الصنف المستهدف؛ يلزم تدقيق مستقل.',409);
        method='duplicate_barcode_before_write';
      }else throw new KashierError('لا توجد أدلة كافية للتسوية التلقائية لهذه العملية.',409);
      verified.push({id,revision:record.revision,resolution:{method,verified:true,completedOperations:0,resolvedAt:new Date().toISOString(),resolvedBy:actor.name||'المدير',purchaseId}});
    }
    return market.updatePosConfig(store.phone,config=>{
      const records=config.purchaseBatchApprovals||{};
      for(const v of verified){
        const current=records[v.id];
        if(!current||current.revision!==v.revision||!['review_required','reconciled'].includes(current.status)||current.results?.length!==0)
          throw new KashierError('تغيّرت حالة أحد الطلبات أثناء التدقيق.',409);
      }
      for(const v of verified){
        const current=records[v.id];
        if(current.status!=='reconciled')records[v.id]={...current,status:'reconciled',resolution:v.resolution,updatedAt:new Date().toISOString()};
      }
      return {status:'reconciled',purchaseId,results:verified.map(v=>({batchId:v.id,status:records[v.id].status,resolution:records[v.id].resolution}))};
    });
  });
}

function normalizeMergeRequest(input = {}) {
  const plan = {
    purchaseId: String(input.purchaseId || ''), itemId: String(input.itemId || ''),
    targetProductId: String(input.targetProductId || ''), barcode: String(input.barcode || '').trim(),
    unitsPerSourceUnit: Number(input.unitsPerSourceUnit), expectedFinalStock: Number(input.expectedFinalStock),
    unit: String(input.unit || 'قطعة').trim()
  };
  if (!plan.purchaseId || !plan.itemId || !plan.targetProductId || !plan.barcode ||
      !Number.isSafeInteger(plan.unitsPerSourceUnit) || plan.unitsPerSourceUnit < 1 || plan.unitsPerSourceUnit > 1000000 ||
      !Number.isSafeInteger(plan.expectedFinalStock) || plan.expectedFinalStock < 1 || plan.expectedFinalStock > 1000000 ||
      plan.unit.length > 40) throw new KashierError('حدد القائمة والبند والباركود والكمية الفعلية ومعامل تحويل العبوة.');
  return plan;
}

async function previewProductMerge(merchantPhone, input = {}) {
  const request = normalizeMergeRequest(input);
  const store = await market.requirePosStore(merchantPhone);
  const purchase = await getPurchase(store.phone, request.purchaseId);
  const receipt = purchase.items.find(item => item.id === request.itemId);
  if (!receipt || receipt.merge || receipt.productId === request.targetProductId || receipt.barcode)
    throw new KashierError('حدد بنداً مؤقتاً بلا باركود لم يسبق دمجه.',409);
  const source = await market.getStoreProduct(store.phone, receipt.productId);
  const target = await market.getStoreProduct(store.phone, request.targetProductId);
  if (source.barcode || target.barcode !== request.barcode)
    throw new KashierError('الباركود لا يطابق المنتج الأصلي أو الصنف المؤقت له باركود.',409);
  if (source.scaleCode || target.scaleCode || source.nextPrice || target.nextPrice || source.offer)
    throw new KashierError('لا يمكن دمج صنف موزون أو عليه سعر مؤجل أو عرض مؤقت.',409);
  if (source.stockQuantity !== receipt.qty || !Number.isInteger(target.stockQuantity))
    throw new KashierError('رصيد الصنف المؤقت لا يطابق كامل الدفعة. راجع الجرد قبل الدمج.',409);
  const convertedQuantity = receipt.qty * request.unitsPerSourceUnit;
  if (target.stockQuantity + convertedQuantity !== request.expectedFinalStock)
    throw new KashierError('الجرد الفعلي لا يطابق مجموع المخزون بعد تحويل العبوات.',409);
  const [other,sales,returns,damage] = await Promise.all([
    run(db().from('kashier_purchase_items').select('id').eq('merchant_phone',store.phone).eq('product_id',source.id).neq('id',receipt.id).limit(1)),
    run(db().from('kashier_pos_sales').select('id').eq('merchant_phone',store.phone).contains('items',JSON.stringify([{productId:source.id}])).limit(1)),
    run(db().from('kashier_returns').select('id').eq('merchant_phone',store.phone).eq('product_id',source.id).limit(1)),
    run(db().from('kashier_product_damage').select('id').eq('merchant_phone',store.phone).eq('product_id',source.id).limit(1))
  ]);
  if ([other,sales,returns,damage].some(rows=>rows?.length))
    throw new KashierError('الصنف المؤقت مرتبط بدفعات أو مبيعات أو استرجاعات أو إتلاف؛ يحتاج مراجعة مستقلة.',409);
  const plan = { ...request,sourceProductId:source.id,sourceStock:source.stockQuantity,targetStock:target.stockQuantity,
    sourceQty:receipt.qty,lineTotalIqd:receipt.lineTotal,lineTotalUsd:receipt.lineTotalUsd,invoiceTotal:purchase.total,
    targetPrice:target.price,targetWholesale:target.wholesalePrice??null };
  const preview = {
    plan, purchaseId:purchase.id, invoiceNo:purchase.invoiceNo,supplierName:purchase.supplierName,currency:purchase.currency,
    source:{id:source.id,name:source.nameAr,stock:source.stockQuantity,receiptQty:receipt.qty,unitCost:receipt.unitCost,retailPrice:receipt.retailPrice,wholesalePrice:receipt.wholesalePrice},
    target:{id:target.id,name:target.nameAr,barcode:target.barcode,stock:target.stockQuantity,retailPrice:target.price,wholesalePrice:target.wholesalePrice??null,costPrice:target.costPrice??null},
    convertedQuantity,stockAfter:request.expectedFinalStock,sourceStockAfter:0,
    unitCostIqd:receipt.lineTotal/convertedQuantity,lineTotalIqd:receipt.lineTotal,lineTotalUsd:receipt.lineTotalUsd,invoiceTotal:purchase.total
  };
  return {...preview,revision:batchHash(preview)};
}

function mergeError(error) {
  const message=String(error?.message||'');
  if (/schema cache|does not exist|could not find/i.test(message)) return new KashierError('تحتاج ميزة الدمج إلى تثبيت تحديث قاعدة البيانات.',503);
  if (/merge_source_has_history/.test(message)) return new KashierError('الصنف المؤقت له حركات أو دفعات أخرى؛ يلزم تدقيق مستقل حتى لا يتغير التاريخ.',409);
  if (/merge_/.test(message)) return new KashierError('تعذر الدمج بسبب اختلاف المخزون أو التكلفة أو حالة الصنف. أعد قراءة المعاينة.',409);
  return error;
}

async function applyProductMerge(merchantPhone, input = {}, actor) {
  if (actor?.role !== 'manager') throw new KashierError('الدمج للمدير فقط.',403);
  const id=cleanBatchId(input.mergeId),request=normalizeMergeRequest(input.plan);
  const store=await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock('purchase:'+request.purchaseId,()=>market.withStoreProductLock(store.phone,async()=>{
    try {
      const previous=await run(db().from('kashier_product_merges').select('plan,result').eq('merchant_phone',store.phone).eq('id',id).maybeSingle());
      if(previous) {
        if(batchHash(normalizeMergeRequest(previous.plan))!==batchHash(request)) throw new KashierError('معرّف الدمج مستخدم لخطة أخرى.',409);
        return previous.result;
      }
      const preview=await previewProductMerge(store.phone,request);
      if(input.revision!==preview.revision) throw new KashierError('تغيّرت بيانات الدمج. اعرض المعاينة الجديدة أولاً.',409);
      const result=await run(db().rpc('kashier_merge_purchase_product',{
        p_store:store.phone,p_phones:market.phonesOf(store),p_id:id,p_plan:preview.plan,p_actor:actor.name||'المدير'
      }));
      await market.invalidateMergedCatalog(store.phone);
      return result;
    } catch(error) {throw mergeError(error);}
  }));
}

async function getProductMerge(merchantPhone,id) {
  const store=await market.requirePosStore(merchantPhone);
  try {
    const found=await run(db().from('kashier_product_merges').select('result').eq('merchant_phone',store.phone).eq('id',cleanBatchId(id)).maybeSingle());
    if(!found)throw new KashierError('عملية الدمج غير موجودة.',404);
    return found.result;
  } catch(error){throw mergeError(error);}
}

module.exports = {
  PURCHASE_LOCK_MS,
  PURCHASE_BATCH_MAX,
  DUE_WARN_DAYS,
  listSuppliers,
  authorizeSupplierEdit,
  updateSupplier,
  previewSupplierDeletion,
  deleteSupplier,
  listPurchases,
  getPurchase,
  createPurchase,
  updatePurchase,
  setPurchaseStatus,
  priceCheck,
  latestReceiptQuantity,
  addPurchaseItem,
  previewPurchaseBatch,
  applyPurchaseBatch,
  getPurchaseBatch,
  reconcilePurchaseBatches,
  previewProductMerge,
  applyProductMerge,
  getProductMerge,
  removePurchaseItem,
  deletePurchase,
  authorizeCatalogEdit,
  updateCatalogGrid,
  authorizePurchaseEdit,
  updatePurchaseItemDetails,
  completePurchaseItemExpiry,
  deleteProduct,
  addPayment,
  duePayments,
  remainingOf,
};


