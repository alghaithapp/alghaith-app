'use strict';
/**
 * المساهمون («ماركت الغيث»): أصحاب بضاعة يعرضونها في الماركت مقابل نسبة من البيع.
 * منتجاتهم في جدول خاص فتظهر في الكاشير فقط (لا في تطبيق الغيث)، وتُباع في نفس الفاتورة،
 * لكن مبيعاتها تُحفظ في حساب المساهم بالنسبة المتفق عليها وقت البيع، حتى التسوية.
 * الجداول: supabase/20261208_kashier_partners_returns.sql
 */
const { assertSupabaseAdmin } = require('./common');
const market = require('./kashier_market');
const posConfig = require('./kashier_pos_config');

const { KashierError } = market;
const db = () => assertSupabaseAdmin();

const TABLES = /kashier_partner(s|_products|_moves|_sales|_settlements)/;

function tableMissing(error) {
  return TABLES.test(String(error?.message || '')) && /does not exist|schema cache|relation/i.test(String(error?.message || ''));
}

function dbError(error) {
  if (tableMissing(error)) return new KashierError('المساهمون غير مفعّلون بعد في قاعدة البيانات.', 503);
  return error;
}

async function run(query) {
  const { data, error } = await query;
  if (error) throw dbError(error);
  return data;
}

const money = (n) => Math.round(Number(n || 0));
const fmt = (n) => money(n).toLocaleString('en-US');
const commissionOf = (lineTotal, pct) => Math.round((money(lineTotal) * Number(pct || 0)) / 100);

// ── تسلسل العمليات على المساهم نفسه (التسوية) ───────────────────────────────

const locks = new Map();
function withLock(key, fn) {
  const previous = locks.get(key) || Promise.resolve();
  const runIt = previous.catch(() => {}).then(fn);
  const tail = runIt.catch(() => {});
  locks.set(key, tail);
  tail.then(() => {
    if (locks.get(key) === tail) locks.delete(key);
  });
  return runIt;
}

// ── التحقق من المدخلات ──────────────────────────────────────────────────────

function cleanName(raw) {
  const name = String(raw || '').replace(/\s+/g, ' ').trim();
  if (name.length < 2 || name.length > 80) throw new KashierError('اسم المساهم من 2 إلى 80 حرفاً.');
  return name;
}

function cleanPct(raw) {
  const pct = Number(String(raw ?? '').trim());
  if (!(Number.isFinite(pct) && pct >= 0 && pct <= 100) || Math.round(pct * 100) !== pct * 100) {
    throw new KashierError('النسبة رقم من 0 إلى 100.');
  }
  return pct;
}

function cleanContact(raw) {
  return String(raw || '').replace(/[^\d+]/g, '').slice(0, 20) || null;
}

function cleanNote(raw) {
  return String(raw || '').trim().slice(0, 200) || null;
}

/** تاريخ انتهاء اختياري لمنتج المساهم: فارغ = بلا تاريخ، والمنزلية بلا صلاحية. */
function cleanOptionalExpiry(raw, department) {
  if (department === 'home_goods') return null;
  if (raw === undefined || raw === null || raw === '') return null;
  return market.cleanNewExpiry(raw);
}

// ── المساهمون ──────────────────────────────────────────────────────────────

function mapPartner(row) {
  return {
    id: String(row.id),
    name: String(row.name || ''),
    phone: String(row.phone || ''),
    commissionPct: Number(row.commission_pct || 0),
    note: String(row.note || ''),
    isActive: row.is_active !== false,
    createdAt: String(row.created_at || ''),
  };
}

async function getPartner(storePhone, partnerId) {
  const rows = await run(
    db().from('kashier_partners').select('*').eq('merchant_phone', storePhone).eq('id', String(partnerId || '')).limit(1),
  );
  if (!rows?.[0]) throw new KashierError('المساهم غير موجود.', 404);
  return rows[0];
}

/**
 * المساهمون. للمدير: مع عدد المنتجات والبضاعة الباقية وحساب ما بِيع منذ آخر تسوية.
 * لموظف الإدخال (full=false): الاسم فقط لاختيار المساهم عند إدخال منتجاته.
 */
async function listPartners(merchantPhone, { full = true } = {}) {
  const store = await market.requirePosStore(merchantPhone);
  const partners = await run(
    db().from('kashier_partners').select('*').eq('merchant_phone', store.phone).order('name', { ascending: true }),
  );
  if (!full) {
    return (partners || []).filter((p) => p.is_active !== false).map((p) => ({ id: String(p.id), name: String(p.name || '') }));
  }
  const [products, open, settlements] = await Promise.all([
    run(db().from('kashier_partner_products').select('partner_id, stock_quantity, is_active').eq('merchant_phone', store.phone)),
    run(
      db()
        .from('kashier_partner_sales')
        .select('partner_id, qty, line_total, commission')
        .eq('merchant_phone', store.phone)
        .is('settlement_id', null),
    ),
    run(
      db()
        .from('kashier_partner_settlements')
        .select('partner_id, created_at')
        .eq('merchant_phone', store.phone)
        .order('created_at', { ascending: false }),
    ),
  ]);
  const stats = new Map();
  const statOf = (id) => {
    const key = String(id);
    if (!stats.has(key)) stats.set(key, { products: 0, stock: 0, soldQty: 0, soldTotal: 0, commission: 0, lastSettledAt: null });
    return stats.get(key);
  };
  for (const p of products || []) {
    if (p.is_active === false) continue;
    const s = statOf(p.partner_id);
    s.products += 1;
    s.stock += Number(p.stock_quantity || 0);
  }
  for (const l of open || []) {
    const s = statOf(l.partner_id);
    s.soldQty += Number(l.qty || 0);
    s.soldTotal += money(l.line_total);
    s.commission += money(l.commission);
  }
  for (const st of settlements || []) {
    const s = statOf(st.partner_id);
    if (!s.lastSettledAt) s.lastSettledAt = String(st.created_at);
  }
  return (partners || []).map((row) => {
    const s = statOf(row.id);
    return { ...mapPartner(row), ...s, net: s.soldTotal - s.commission };
  });
}

async function createPartner(merchantPhone, input = {}, actor = market.actorOf(null)) {
  const store = await market.requirePosStore(merchantPhone);
  const name = cleanName(input.name);
  const { data, error } = await db()
    .from('kashier_partners')
    .insert({
      merchant_phone: store.phone,
      name,
      phone: cleanContact(input.phone),
      commission_pct: cleanPct(input.commissionPct),
      note: cleanNote(input.note),
    })
    .select()
    .maybeSingle();
  if (error) {
    if (error.code === '23505') throw new KashierError('يوجد مساهم بهذا الاسم.', 409);
    throw dbError(error);
  }
  if (actor.role !== 'manager') {
    await market.notify(store.phone, {
      kind: 'product',
      text: `${actor.name} أضاف مساهماً جديداً: ${data.name} — نسبة الماركت ${Number(data.commission_pct || 0)}٪`,
      roles: ['manager'],
      by: actor.key,
    });
  }
  return mapPartner(data);
}

/** تعديل المساهم. النسبة الجديدة تُطبّق على المبيعات القادمة فقط. */
async function updatePartner(merchantPhone, partnerId, input = {}) {
  const store = await market.requirePosStore(merchantPhone);
  const row = await getPartner(store.phone, partnerId);
  const patch = {};
  if (input.name !== undefined) patch.name = cleanName(input.name);
  if (input.phone !== undefined) patch.phone = cleanContact(input.phone);
  if (input.commissionPct !== undefined) patch.commission_pct = cleanPct(input.commissionPct);
  if (input.note !== undefined) patch.note = cleanNote(input.note);
  if (input.isActive !== undefined) patch.is_active = input.isActive !== false;
  if (!Object.keys(patch).length) return mapPartner(row);
  const { data, error } = await db().from('kashier_partners').update(patch).eq('id', row.id).select().maybeSingle();
  if (error) {
    if (error.code === '23505') throw new KashierError('يوجد مساهم بهذا الاسم.', 409);
    throw dbError(error);
  }
  // إيقاف المساهم يخفي منتجاته من الكاشير: نحدّث وقت التعديل لتلتقطه المزامنة.
  if (patch.is_active !== undefined) {
    await run(
      db()
        .from('kashier_partner_products')
        .update({ updated_at: new Date().toISOString() })
        .eq('partner_id', row.id),
    );
  }
  return mapPartner(data);
}

// ── منتجات المساهمين ──────────────────────────────────────────────────────

function mapProduct(row) {
  return {
    id: String(row.id),
    partnerId: String(row.partner_id),
    nameAr: String(row.name_ar || ''),
    barcode: String(row.barcode || ''),
    price: money(row.price),
    stockQuantity: Number(row.stock_quantity || 0),
    department: row.department === 'home_goods' ? 'home_goods' : 'food_items',
    expiresOn: row.expires_on ? String(row.expires_on) : null,
    isActive: row.is_active !== false,
    createdAt: String(row.created_at || ''),
    updatedAt: String(row.updated_at || ''),
  };
}

/** منتج المساهم بشكل منتجات الكاشير (للبيع والبحث بالباركود). */
function toPosProduct(row, store, activePartners, today = market.baghdadToday()) {
  const p = mapProduct(row);
  const active = p.isActive && activePartners.has(p.partnerId);
  const out = {
    id: p.id,
    nameAr: p.nameAr,
    barcode: p.barcode,
    price: p.price,
    stockQuantity: p.stockQuantity,
    category: 'partner',
    subCategory: p.department,
    sectionId: '',
    image: '',
    hasImage: false,
    isAvailable: active && p.stockQuantity > 0,
    partnerId: p.partnerId,
    lowStockAt: store?.stockAlerts?.defaultAt ?? market.DEFAULT_LOW_STOCK_AT,
    lowStockOwn: false,
  };
  if (p.expiresOn && p.stockQuantity > 0) {
    const info = posConfig.expiryInfo([{ on: p.expiresOn, qty: p.stockQuantity }], p.stockQuantity, store?.expiry?.warnDays ?? 7, today);
    if (info) out.expiry = info;
  }
  return out;
}

async function activePartnerIds(storePhone) {
  const rows = await run(
    db().from('kashier_partners').select('id, is_active').eq('merchant_phone', storePhone),
  );
  return new Set((rows || []).filter((r) => r.is_active !== false).map((r) => String(r.id)));
}

/**
 * منتجات المساهمين لمزامنة الكاشير: كلها، أو ما تغيّر بعد `sinceIso`.
 * لا ترمي إن لم تُنشأ الجداول بعد (المزامنة تعمل كالسابق).
 */
async function posProducts(store, sinceIso) {
  try {
    let query = db().from('kashier_partner_products').select('*').eq('merchant_phone', store.phone);
    if (sinceIso) query = query.gt('updated_at', sinceIso);
    const [rows, active] = await Promise.all([run(query.order('updated_at', { ascending: true }).limit(5000)), activePartnerIds(store.phone)]);
    return (rows || []).map((row) => toPosProduct(row, store, active));
  } catch (error) {
    if (error instanceof KashierError && error.status === 503) return [];
    throw error;
  }
}

async function posProductCount(store) {
  const { count, error } = await db()
    .from('kashier_partner_products')
    .select('id', { count: 'exact', head: true })
    .eq('merchant_phone', store.phone);
  if (error) {
    if (tableMissing(error)) return 0;
    throw error;
  }
  return Number(count || 0);
}

/** منتجات مساهمين محددة لحساب البيع: مع نسبة الماركت الحالية لكل مساهم. */
async function saleProducts(merchantPhone, ids) {
  const unique = [...new Set((ids || []).map((id) => String(id || '').trim()).filter(Boolean))]
    // معرّفات منتجات المساهمين UUID فقط.
    .filter((id) => /^[0-9a-f-]{36}$/i.test(id))
    .slice(0, 500);
  if (!unique.length) return [];
  const store = await market.requirePosStore(merchantPhone);
  const { data: rows, error } = await db()
    .from('kashier_partner_products')
    .select('*')
    .eq('merchant_phone', store.phone)
    .in('id', unique);
  if (error) {
    if (tableMissing(error)) return [];
    throw error;
  }
  if (!rows?.length) return [];
  const partners = await run(
    db()
      .from('kashier_partners')
      .select('id, commission_pct, is_active')
      .eq('merchant_phone', store.phone)
      .in('id', [...new Set(rows.map((r) => String(r.partner_id)))]),
  );
  const byId = new Map((partners || []).filter((p) => p.is_active !== false).map((p) => [String(p.id), p]));
  return rows
    .filter((r) => r.is_active !== false && byId.has(String(r.partner_id)))
    .map((r) => ({
      id: String(r.id),
      nameAr: String(r.name_ar || ''),
      price: money(r.price),
      stockQuantity: Number(r.stock_quantity || 0),
      partnerId: String(r.partner_id),
      commissionPct: Number(byId.get(String(r.partner_id)).commission_pct || 0),
    }));
}

async function listPartnerProducts(merchantPhone, partnerId) {
  const store = await market.requirePosStore(merchantPhone);
  const partner = await getPartner(store.phone, partnerId);
  const rows = await run(
    db()
      .from('kashier_partner_products')
      .select('*')
      .eq('merchant_phone', store.phone)
      .eq('partner_id', partner.id)
      .order('created_at', { ascending: false }),
  );
  return (rows || []).map(mapProduct);
}

async function getProductRow(storePhone, productId) {
  const rows = await run(
    db().from('kashier_partner_products').select('*').eq('merchant_phone', storePhone).eq('id', String(productId || '')).limit(1),
  );
  if (!rows?.[0]) throw new KashierError('المنتج غير موجود.', 404);
  return rows[0];
}

async function addMove(storePhone, row, kind, qty, actor) {
  await run(
    db().from('kashier_partner_moves').insert({
      merchant_phone: storePhone,
      partner_id: row.partner_id,
      product_id: row.id,
      product_name: row.name_ar,
      kind,
      qty,
      created_by_name: actor?.name || 'المدير',
    }),
  );
}

/** منتج جديد لمساهم: الاسم وسعر البيع والكمية، والباركود (أو يولّده النظام). */
async function createPartnerProduct(merchantPhone, partnerId, input = {}, actor = market.actorOf(null)) {
  const store = await market.requirePosStore(merchantPhone);
  const partner = await getPartner(store.phone, partnerId);
  if (partner.is_active === false) throw new KashierError('المساهم موقوف.');
  const nameAr = market.cleanProductName(input.nameAr);
  const price = market.cleanPrice(input.price);
  const quantity = market.cleanQuantity(input.quantity, { min: 1 });
  const wanted = market.cleanBarcode(input.barcode);
  const department = market.cleanDepartment(input.department);
  const expiresOn = cleanOptionalExpiry(input.expiresOn, department);
  const row = await market.withStoreProductLock(store.phone, async () => {
    let barcode = wanted;
    if (barcode) await market.assertBarcodeFreeInStore(store, barcode);
    else barcode = await market.generateFreeBarcode(store);
    const { data, error } = await db()
      .from('kashier_partner_products')
      .insert({
        merchant_phone: store.phone,
        partner_id: partner.id,
        name_ar: nameAr,
        barcode,
        price,
        stock_quantity: quantity,
        department,
        expires_on: expiresOn,
      })
      .select()
      .maybeSingle();
    if (error) {
      if (error.code === '23505') throw new KashierError('هذا الباركود مسجّل لمنتج آخر.', 409);
      throw dbError(error);
    }
    return data;
  });
  await addMove(store.phone, row, 'in', quantity, actor);
  if (actor.role !== 'manager') {
    await market.notify(store.phone, {
      kind: 'product',
      text: `${actor.name} أدخل منتج المساهم ${partner.name}: «${nameAr}» × ${quantity}`,
      roles: ['manager'],
      by: actor.key,
    });
  }
  return mapProduct(row);
}

/** تعديل الاسم وسعر البيع والباركود والصلاحية، أو إيقاف المنتج. */
async function updatePartnerProduct(merchantPhone, productId, input = {}) {
  const store = await market.requirePosStore(merchantPhone);
  return market.withStoreProductLock(store.phone, async () => {
    const row = await getProductRow(store.phone, productId);
    const patch = {};
    if (input.nameAr !== undefined) patch.name_ar = market.cleanProductName(input.nameAr);
    if (input.price !== undefined) patch.price = market.cleanPrice(input.price);
    if (input.department !== undefined) patch.department = market.cleanDepartment(input.department);
    const department = patch.department || (row.department === 'home_goods' ? 'home_goods' : 'food_items');
    if (input.expiresOn !== undefined) patch.expires_on = cleanOptionalExpiry(input.expiresOn, department);
    // المنزلية بلا صلاحية.
    if (department === 'home_goods' && row.expires_on) patch.expires_on = null;
    if (input.isActive !== undefined) patch.is_active = input.isActive !== false;
    if (input.barcode !== undefined) {
      const barcode = market.cleanBarcode(input.barcode);
      if (!barcode) throw new KashierError('اكتب الباركود.');
      if (barcode !== row.barcode) await market.assertBarcodeFreeInStore(store, barcode, row.id);
      patch.barcode = barcode;
    }
    if (!Object.keys(patch).length) return mapProduct(row);
    patch.updated_at = new Date().toISOString();
    const { data, error } = await db().from('kashier_partner_products').update(patch).eq('id', row.id).select().maybeSingle();
    if (error) {
      if (error.code === '23505') throw new KashierError('هذا الباركود مسجّل لمنتج آخر.', 409);
      throw dbError(error);
    }
    return mapProduct(data);
  });
}

/**
 * يغيّر كمية منتج المساهم بأمان مع البيع المتزامن.
 * @param {(current:number) => number} nextOf الكمية الجديدة من الحالية (ترمي إن لم تجز)
 */
async function changeStock(storePhone, productId, nextOf) {
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const row = await getProductRow(storePhone, productId);
    const current = Number(row.stock_quantity || 0);
    const next = nextOf(current, row);
    const { data, error } = await db()
      .from('kashier_partner_products')
      .update({ stock_quantity: next, updated_at: new Date().toISOString() })
      .eq('id', row.id)
      .eq('stock_quantity', current)
      .select()
      .maybeSingle();
    if (error) throw dbError(error);
    if (data) return { row: data, from: current, to: next };
  }
  throw new KashierError('المنتج يتغيّر الآن. حاول مجدداً.', 409);
}

/** استلام كمية إضافية من المساهم (in) أو إرجاع بضاعة له (out). */
async function movePartnerStock(merchantPhone, productId, input = {}, actor = market.actorOf(null)) {
  const store = await market.requirePosStore(merchantPhone);
  const kind = input.kind === 'out' ? 'out' : input.kind === 'in' ? 'in' : null;
  if (!kind) throw new KashierError('نوع الحركة غير صحيح.');
  const qty = market.cleanQuantity(input.quantity, { min: 1 });
  const { row } = await changeStock(store.phone, productId, (current) => {
    if (kind === 'out' && qty > current) throw new KashierError(`الكمية الموجودة ${current} فقط.`);
    const next = kind === 'in' ? current + qty : current - qty;
    if (next > 1_000_000) throw new KashierError('الكمية كبيرة جداً.');
    return next;
  });
  await addMove(store.phone, row, kind, qty, actor);
  return mapProduct(row);
}

async function listMoves(merchantPhone, partnerId) {
  const store = await market.requirePosStore(merchantPhone);
  const partner = await getPartner(store.phone, partnerId);
  const rows = await run(
    db()
      .from('kashier_partner_moves')
      .select('*')
      .eq('merchant_phone', store.phone)
      .eq('partner_id', partner.id)
      .order('created_at', { ascending: false })
      .limit(300),
  );
  return (rows || []).map((m) => ({
    id: String(m.id),
    productId: String(m.product_id),
    productName: String(m.product_name || ''),
    kind: m.kind === 'out' ? 'out' : 'in',
    qty: Number(m.qty || 0),
    createdByName: String(m.created_by_name || ''),
    createdAt: String(m.created_at || ''),
  }));
}

// ── البيع: بنود المساهمين من كل فاتورة ─────────────────────────────────────

/**
 * يحفظ بنود منتجات المساهمين من البيع (مرة واحدة لكل بيع حتى لو أُعيد إرساله).
 * @param {{id:string, staffId:string|null, cashierName:string, createdAt:string, items:Array}} sale
 */
async function recordSaleLines(merchantPhone, sale) {
  // سطر واحد لكل منتج في البيع (المعرّف الفريد: البيع + المنتج).
  const merged = new Map();
  for (const l of (sale.items || []).filter((x) => x.partnerId)) {
    const prev = merged.get(l.productId);
    if (prev && prev.unitPrice === l.unitPrice) prev.qty += l.qty;
    else if (!prev) merged.set(l.productId, { ...l });
    else throw new KashierError('منتج مكرر بسعرين في البيع.');
  }
  const lines = [...merged.values()];
  if (!lines.length) return [];
  const store = await market.requirePosStore(merchantPhone);
  const rows = lines.map((l) => {
    const lineTotal = money(l.qty * l.unitPrice);
    const pct = Number(l.commissionPct || 0);
    return {
      merchant_phone: store.phone,
      partner_id: l.partnerId,
      product_id: l.productId,
      product_name: l.name,
      sale_id: sale.id,
      qty: l.qty,
      unit_price: money(l.unitPrice),
      line_total: lineTotal,
      commission_pct: pct,
      commission: commissionOf(lineTotal, pct),
      staff_id: sale.staffId || null,
      cashier_name: sale.cashierName || '',
      created_at: sale.createdAt || new Date().toISOString(),
    };
  });
  return run(
    db().from('kashier_partner_sales').upsert(rows, { onConflict: 'sale_id,product_id', ignoreDuplicates: true }).select(),
  );
}

/** ينقص كمية منتجات المساهمين المباعة. */
async function decrementSaleStock(merchantPhone, sale) {
  const store = await market.requirePosStore(merchantPhone);
  const updates = [];
  for (const l of (sale.items || []).filter((x) => x.partnerId)) {
    try {
      const r = await changeStock(store.phone, l.productId, (current) => Math.max(0, current - Number(l.qty || 0)));
      updates.push({ productId: l.productId, from: r.from, to: r.to, qty: l.qty });
    } catch (error) {
      console.error('kashier partner stock error:', error?.message || error);
    }
  }
  return updates;
}

// ── حساب المساهم والتسوية ──────────────────────────────────────────────────

function summarize(lines) {
  const byProduct = new Map();
  let qty = 0;
  let total = 0;
  let commission = 0;
  let firstAt = null;
  let lastAt = null;
  for (const l of lines) {
    const key = String(l.product_id);
    const item = byProduct.get(key) || { productId: key, name: String(l.product_name || ''), qty: 0, total: 0, commission: 0 };
    item.qty += Number(l.qty || 0);
    item.total += money(l.line_total);
    item.commission += money(l.commission);
    byProduct.set(key, item);
    qty += Number(l.qty || 0);
    total += money(l.line_total);
    commission += money(l.commission);
    const at = String(l.created_at || '');
    if (!firstAt || at < firstAt) firstAt = at;
    if (!lastAt || at > lastAt) lastAt = at;
  }
  const items = [...byProduct.values()]
    .map((i) => ({ ...i, net: i.total - i.commission }))
    .sort((a, b) => b.total - a.total);
  return { items, qty, total, commission, net: total - commission, firstAt, lastAt };
}

async function openLines(storePhone, partnerId, untilIso) {
  const out = [];
  for (let from = 0; from < 50_000; from += 1000) {
    let query = db()
      .from('kashier_partner_sales')
      .select('*')
      .eq('merchant_phone', storePhone)
      .eq('partner_id', partnerId)
      .is('settlement_id', null);
    if (untilIso) query = query.lte('created_at', untilIso);
    const rows = await run(query.order('created_at', { ascending: true }).range(from, from + 999));
    out.push(...(rows || []));
    if (!rows || rows.length < 1000) break;
  }
  return out;
}

/** حساب المساهم منذ آخر تسوية: المنتجات المباعة والمجموع ونسبة الماركت والصافي له. */
async function partnerAccount(merchantPhone, partnerId) {
  const store = await market.requirePosStore(merchantPhone);
  const partner = await getPartner(store.phone, partnerId);
  const asOf = new Date().toISOString();
  const [lines, products, last] = await Promise.all([
    openLines(store.phone, partner.id, asOf),
    run(
      db()
        .from('kashier_partner_products')
        .select('*')
        .eq('merchant_phone', store.phone)
        .eq('partner_id', partner.id)
        .order('created_at', { ascending: false }),
    ),
    run(
      db()
        .from('kashier_partner_settlements')
        .select('created_at')
        .eq('merchant_phone', store.phone)
        .eq('partner_id', partner.id)
        .order('created_at', { ascending: false })
        .limit(1),
    ),
  ]);
  const summary = summarize(lines);
  return {
    partner: mapPartner(partner),
    asOf,
    since: last?.[0]?.created_at ? String(last[0].created_at) : null,
    ...summary,
    stock: (products || []).filter((p) => p.is_active !== false).map((p) => ({
      productId: String(p.id),
      name: String(p.name_ar || ''),
      price: money(p.price),
      qty: Number(p.stock_quantity || 0),
    })),
  };
}

function mapSettlement(row, partnerName) {
  return {
    id: String(row.id),
    partnerId: String(row.partner_id),
    partnerName: partnerName ?? '',
    fromAt: row.from_at ? String(row.from_at) : null,
    toAt: String(row.to_at || ''),
    qty: Number(row.qty || 0),
    total: money(row.sales_total),
    commission: money(row.commission_total),
    net: money(row.net),
    items: Array.isArray(row.items) ? row.items : [],
    note: String(row.note || ''),
    createdByName: String(row.created_by_name || ''),
    createdAt: String(row.created_at || ''),
  };
}

/**
 * تسوية الحساب: يُحفظ كشف ثابت بما بِيع حتى `asOf` (وقت عرض الحساب للمدير)
 * ويبدأ حساب جديد من الصفر.
 */
async function settlePartner(merchantPhone, partnerId, input = {}, actor = market.actorOf(null)) {
  const store = await market.requirePosStore(merchantPhone);
  const partner = await getPartner(store.phone, partnerId);
  const asOf = typeof input.asOf === 'string' && !Number.isNaN(Date.parse(input.asOf)) ? new Date(input.asOf).toISOString() : null;
  if (!asOf) throw new KashierError('حدّث الحساب ثم سوّه.');
  if (Date.parse(asOf) > Date.now() + 60_000) throw new KashierError('وقت الحساب غير صحيح.');
  return withLock(`${store.phone}|${partner.id}`, async () => {
    const lines = await openLines(store.phone, partner.id, asOf);
    if (!lines.length) throw new KashierError('لا مبيعات للتسوية.');
    const summary = summarize(lines);
    // المبلغ الذي رآه المدير يجب أن يطابق (لم يُسوَّ من جهاز آخر).
    if (input.expectedTotal !== undefined && Number(input.expectedTotal) !== summary.total) {
      throw new KashierError('تغيّر الحساب. حدّثه وراجعه ثم سوّه.', 409);
    }
    const { data: settlement, error } = await db()
      .from('kashier_partner_settlements')
      .insert({
        merchant_phone: store.phone,
        partner_id: partner.id,
        from_at: summary.firstAt,
        to_at: asOf,
        qty: summary.qty,
        sales_total: summary.total,
        commission_total: summary.commission,
        net: summary.net,
        items: summary.items,
        note: cleanNote(input.note),
        created_by_name: actor?.name || 'المدير',
      })
      .select()
      .maybeSingle();
    if (error) throw dbError(error);
    const ids = lines.map((l) => l.id);
    for (let i = 0; i < ids.length; i += 200) {
      await run(
        db()
          .from('kashier_partner_sales')
          .update({ settlement_id: settlement.id })
          .in('id', ids.slice(i, i + 200))
          .is('settlement_id', null),
      );
    }
    return mapSettlement(settlement, partner.name);
  });
}

async function listSettlements(merchantPhone, partnerId) {
  const store = await market.requirePosStore(merchantPhone);
  const partner = await getPartner(store.phone, partnerId);
  const rows = await run(
    db()
      .from('kashier_partner_settlements')
      .select('*')
      .eq('merchant_phone', store.phone)
      .eq('partner_id', partner.id)
      .order('created_at', { ascending: false })
      .limit(200),
  );
  return (rows || []).map((r) => mapSettlement(r, partner.name));
}

async function getSettlement(merchantPhone, settlementId) {
  const store = await market.requirePosStore(merchantPhone);
  const rows = await run(
    db()
      .from('kashier_partner_settlements')
      .select('*')
      .eq('merchant_phone', store.phone)
      .eq('id', String(settlementId || ''))
      .limit(1),
  );
  if (!rows?.[0]) throw new KashierError('الكشف غير موجود.', 404);
  const partner = await getPartner(store.phone, rows[0].partner_id);
  return mapSettlement(rows[0], partner.name);
}

module.exports = {
  listPartners,
  createPartner,
  updatePartner,
  listPartnerProducts,
  createPartnerProduct,
  updatePartnerProduct,
  movePartnerStock,
  listMoves,
  posProducts,
  posProductCount,
  saleProducts,
  recordSaleLines,
  decrementSaleStock,
  partnerAccount,
  settlePartner,
  listSettlements,
  getSettlement,
  commissionOf,
  fmt,
};
