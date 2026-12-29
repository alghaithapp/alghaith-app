'use strict';
const test = require('node:test');
const assert = require('node:assert');

// قاعدة بيانات وهمية في الذاكرة تدعم ما تستعمله قوائم الشراء والكاشير.
const tables = {};
let nextId = 1;
const DEFAULTS = {
  kashier_purchases: { status: 'open', payment_type: 'cash', total: 0, paid: 0, due_date: null, closed_at: null },
};
function fakeQuery(name) {
  const rows = () => (tables[name] ||= []);
  const filters = [];
  let mode = 'select';
  let payload = null;
  let single = false;
  let limit = Infinity;
  let order = null;
  let offset = 0;
  let countHead = false;
  const q = {
    select(_cols, opts = {}) { countHead = opts.count === 'exact' && opts.head === true; return q; },
    eq(c, v) { filters.push((r) => r[c] === v); return q; },
    neq(c, v) { filters.push((r) => r[c] !== v); return q; },
    is(c, v) { filters.push((r) => (r[c] ?? null) === v); return q; },
    ilike(c, v) { filters.push((r) => String(r[c] || '').toLowerCase() === String(v).toLowerCase()); return q; },
    gte(c, v) { filters.push((r) => String(r[c]) >= v); return q; },
    lte(c, v) { filters.push((r) => r[c] !== undefined && r[c] !== null && String(r[c]) <= v); return q; },
    lt(c, v) { filters.push((r) => String(r[c]) < v); return q; },
    gt(c, v) { filters.push((r) => r[c] !== undefined && r[c] !== null && String(r[c]) > v); return q; },
    in(c, v) { filters.push((r) => v.includes(r[c])); return q; },
    contains(c, v) {
      const want = typeof v === 'string' ? JSON.parse(v) : v;
      const has = (a, b) =>
        Array.isArray(b)
          ? Array.isArray(a) && b.every((x) => a.some((y) => has(y, x)))
          : b && typeof b === 'object'
            ? Boolean(a) && Object.keys(b).every((k) => has(a[k], b[k]))
            : a === b;
      filters.push((r) => has(r[c], want));
      return q;
    },
    order(c, o = {}) { order = [c, o.ascending !== false]; return q; },
    limit(n) { limit = n; return q; },
    range(a, b) { offset = a; limit = b - a + 1; return q; },
    insert(p) { mode = 'insert'; payload = p; return q; },
    update(p) { mode = 'update'; payload = p; return q; },
    delete() { mode = 'delete'; return q; },
    maybeSingle() { single = true; return q; },
    then(resolve, reject) { return Promise.resolve().then(run).then(resolve, reject); },
  };
  function run() {
    if (mode === 'insert') {
      const stamp = new Date(Date.now() + nextId).toISOString();
      const row = { ...(DEFAULTS[name] || {}), id: payload.id || `id${nextId++}`, created_at: stamp, ...payload };
      rows().push(row);
      return { data: single ? row : [row], error: null };
    }
    let matched = rows().filter((r) => filters.every((f) => f(r)));
    if (countHead && mode === 'select') return { data: null, count: matched.length, error: null };
    if (mode === 'delete') {
      tables[name] = rows().filter((r) => !matched.includes(r));
      return { data: matched, error: null };
    }
    if (mode === 'update') {
      matched.forEach((r) => Object.assign(r, payload));
      return { data: single ? matched[0] || null : matched, error: null };
    }
    if (order) {
      const [c, asc] = order;
      matched = [...matched].sort((a, b) => (String(a[c]) < String(b[c]) ? -1 : 1) * (asc ? 1 : -1));
    }
    matched = matched.slice(offset, offset + limit);
    return { data: single ? matched[0] || null : matched, error: null };
  }
  return q;
}

const common = require('../supabase_repo/common');
common.resolvePhoneKey = async (p) => String(p);
common.assertSupabaseAdmin = () => ({ from: fakeQuery });
const market = require('../supabase_repo/kashier_market');
const purchases = require('../supabase_repo/kashier_purchases');

const EXP = new Date(Date.now() + 60 * 86_400_000).toISOString().slice(0, 10);
const MANAGER = market.actorOf(null);
const WORKER = { key: 'st1', name: 'سالم', role: 'stock' };

let storeNo = 10;
/** متجر جديد لكل اختبار (ذاكرة المتجر المؤقتة لا تختلط). */
function freshStore() {
  for (const k of Object.keys(tables)) delete tables[k];
  const phone = `+96477000001${storeNo++}`;
  tables.merchant_profiles = [{ phone, store_name: 'الغيث', pos_enabled: true, pos_config: { selfManagedOrders: true } }];
  tables.merchant_products = [];
  return phone;
}
const saveProduct = async (phone, data) => {
  const row = { id: `np${nextId++}`, phone, created_at: new Date().toISOString(), ...data };
  tables.merchant_products.push(row);
  return row;
};

test('قائمة شراء: تاجر جديد، قسم نقداً وقسم آجل، ومنتج جديد يدخل المخزون فوراً', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(
    STORE,
    { supplierName: 'شركة النور', invoiceNo: 'A-17', paymentType: 'partial', paidAmount: 3000 },
    WORKER,
  );
  assert.equal(p.supplierName, 'شركة النور');
  assert.equal(p.status, 'open');
  assert.deepEqual([p.paid, p.payments.length], [3000, 1]);

  const r = await purchases.addPurchaseItem(
    STORE,
    p.id,
    { newProduct: { nameAr: 'زيت' }, quantity: 10, costPrice: 1000, retailPct: 20, wholesalePct: 10, expiresOn: EXP, lowStockAt: 5 },
    WORKER,
    saveProduct,
  );
  assert.deepEqual([r.product.price, r.product.wholesalePrice, r.product.stockQuantity], [1250, 1100, 10]);
  assert.equal(r.total, 10000);
  const full = await purchases.getPurchase(STORE, p.id);
  assert.deepEqual([full.total, full.remaining, full.items.length], [10000, 7000, 1]);

  // نفس التاجر باسم مختلف الحالة لا يتكرر.
  const again = await purchases.createPurchase(STORE, { supplierName: 'شركة  النور' }, WORKER);
  assert.equal(again.supplierId, p.supplierId);
  await assert.rejects(purchases.createPurchase(STORE, { supplierName: 'x', paymentType: 'partial' }, WORKER), /اسم التاجر|المبلغ/);
  await assert.rejects(
    purchases.createPurchase(STORE, { supplierName: 'غد', invoiceDate: '2099-01-01' }, WORKER),
    /بعد اليوم/,
  );
  const suppliers = await purchases.listSuppliers(STORE);
  assert.equal(suppliers.length, 1);
  assert.deepEqual([suppliers[0].purchases, suppliers[0].total, suppliers[0].remaining], [2, 10000, 7000]);
});

test('تغيّر سعر الشراء: تنبيه، ثم القديم بسعره والجديد بعد نفاده', async () => {
  const STORE = freshStore();
  const first = await purchases.createPurchase(STORE, { supplierName: 'أحمد' }, MANAGER);
  const { product } = await purchases.addPurchaseItem(
    STORE,
    first.id,
    { newProduct: { nameAr: 'سكر' }, quantity: 10, costPrice: 1000, retailPct: 20, expiresOn: EXP },
    MANAGER,
    saveProduct,
  );
  const second = await purchases.createPurchase(STORE, { supplierName: 'محمود' }, MANAGER);
  const item = { productId: product.id, quantity: 5, costPrice: 1200, retailPct: 20, expiresOn: EXP };

  const check = await purchases.priceCheck(STORE, product.id, 1200);
  assert.equal(check.changed, true);
  assert.equal(check.last.supplierName, 'أحمد');
  assert.equal(check.diffPct, 20);
  await assert.rejects(purchases.addPurchaseItem(STORE, second.id, item, MANAGER), (e) => {
    assert.equal(e.status, 409);
    assert.equal(e.code, 'price_changed');
    assert.equal(e.details.last.unitCost, 1000);
    return true;
  });
  assert.equal(tables.merchant_products[0].stock_quantity, 10, 'لا تدخل كمية قبل الاختيار');

  const layered = await purchases.addPurchaseItem(STORE, second.id, { ...item, priceMode: 'layered' }, MANAGER);
  assert.equal(layered.priceMode, 'layered');
  assert.equal(layered.product.price, 1250, 'القطع القديمة بسعرها');
  assert.equal(layered.product.stockQuantity, 15);
  assert.deepEqual([layered.product.nextPrice.retail, layered.product.nextPrice.oldQtyLeft], [1500, 10]);

  // دفعة أخرى بنفس السعر الجديد تُضاف للمؤجَّل بلا سؤال.
  const more = await purchases.addPurchaseItem(STORE, second.id, { ...item, quantity: 3 }, MANAGER);
  assert.equal(more.priceMode, 'layered');
  assert.deepEqual([more.product.stockQuantity, more.product.nextPrice.oldQtyLeft], [18, 10]);

  // بيعت القطع القديمة كلها: يتحوّل للسعر الجديد مع إشعار.
  tables.merchant_products[0].stock_quantity = 8;
  assert.equal(await market.switchDuePrices(await market.getStore(STORE)), true);
  const after = await market.getStoreProduct(STORE, product.id);
  assert.deepEqual([after.price, after.costPrice, after.nextPrice], [1500, 1200, undefined]);
  const notices = await market.listNotices(STORE, null);
  assert.ok(notices.items.some((n) => /نفدت الكمية القديمة/.test(n.text)));
});

test('سعر موحّد الآن، وحذف صنف يرجع الكمية ويلغي السعر المؤجّل', async () => {
  const STORE = freshStore();
  const first = await purchases.createPurchase(STORE, { supplierName: 'أحمد' }, MANAGER);
  const { product } = await purchases.addPurchaseItem(
    STORE,
    first.id,
    { newProduct: { nameAr: 'شاي' }, quantity: 4, costPrice: 2000, retailPct: 25, expiresOn: EXP },
    MANAGER,
    saveProduct,
  );
  assert.equal(product.price, 2500);
  const unified = await purchases.addPurchaseItem(
    STORE,
    first.id,
    { productId: product.id, quantity: 2, costPrice: 2400, retailPct: 25, expiresOn: EXP, priceMode: 'unified' },
    MANAGER,
  );
  assert.deepEqual([unified.product.price, unified.product.stockQuantity], [3000, 6]);

  const layered = await purchases.addPurchaseItem(
    STORE,
    first.id,
    { productId: product.id, quantity: 5, costPrice: 2800, retailPct: 25, expiresOn: EXP, priceMode: 'layered' },
    MANAGER,
  );
  assert.ok(layered.product.nextPrice);
  const removed = await purchases.removePurchaseItem(STORE, first.id, layered.item.id, { password: '1984' }, MANAGER);
  assert.equal(removed.items.length, 2);
  assert.equal(removed.total, 4 * 2000 + 2 * 2400);
  const back = await market.getStoreProduct(STORE, product.id);
  assert.deepEqual([back.stockQuantity, back.price, back.nextPrice], [6, 3000, undefined]);

  // القائمة المنتهية لا تقبل أصنافاً جديدة، ويحتاج حذف صنف قديم إلى كلمة المرور.
  await purchases.setPurchaseStatus(STORE, first.id, 'closed');
  await assert.rejects(
    purchases.addPurchaseItem(STORE, first.id, { productId: product.id, quantity: 1, costPrice: 2400, retailPct: 25, expiresOn: EXP }, MANAGER),
    /منتهية/,
  );
  await assert.rejects(purchases.removePurchaseItem(STORE, first.id, unified.item.id), (e) => e.status === 403 && e.code === 'PURCHASE_DELETE_PASSWORD');
  await assert.rejects(purchases.removePurchaseItem(STORE, first.id, unified.item.id, { password: '1111' }, MANAGER), /غير صحيحة/);
  assert.equal((await purchases.getPurchase(STORE, first.id)).items.length, 2);
  assert.equal((await market.getStoreProduct(STORE, product.id)).stockQuantity, 6);
  const corrected = await purchases.removePurchaseItem(STORE, first.id, unified.item.id, { password: '1984' }, MANAGER);
  assert.equal(corrected.status, 'closed');
  assert.equal(corrected.items.length, 1);
  assert.equal(corrected.total, 8000);
  assert.equal((await market.getStoreProduct(STORE, product.id)).stockQuantity, 4);
});

test('التسديد: دفعات القائمة الآجلة وتنبيه موعد التسديد', async () => {
  const STORE = freshStore();
  const today = market.baghdadToday();
  const soon = new Date(`${today}T00:00:00Z`);
  soon.setUTCDate(soon.getUTCDate() + 2);
  const p = await purchases.createPurchase(
    STORE,
    { supplierName: 'التاجر', paymentType: 'credit', dueDate: soon.toISOString().slice(0, 10) },
    MANAGER,
  );
  await purchases.addPurchaseItem(
    STORE,
    p.id,
    { newProduct: { nameAr: 'رز' }, quantity: 10, costPrice: 1000, retailPct: 20, expiresOn: EXP },
    MANAGER,
    saveProduct,
  );
  let due = await purchases.duePayments(STORE);
  assert.equal(due.length, 1);
  assert.deepEqual([due[0].remaining, due[0].daysLeft, due[0].supplierName], [10000, 2, 'التاجر']);

  await assert.rejects(purchases.addPayment(STORE, p.id, { amount: 20000 }, MANAGER), /أكبر من المتبقي/);
  const paid = await purchases.addPayment(STORE, p.id, { amount: 4000 }, MANAGER);
  assert.deepEqual([paid.paid, paid.remaining, paid.payments.length], [4000, 6000, 1]);
  await purchases.addPayment(STORE, p.id, { amount: 6000 }, MANAGER);
  due = await purchases.duePayments(STORE);
  assert.equal(due.length, 0, 'المسدّدة لا تنبّه');

  // بلا موعد: لا تنبيه. والنقدية لا تقبل دفعات.
  const noDue = await purchases.createPurchase(STORE, { supplierName: 'التاجر', paymentType: 'credit' }, MANAGER);
  assert.equal(noDue.dueDate, null);
  const cash = await purchases.createPurchase(STORE, { supplierName: 'التاجر' }, MANAGER);
  await assert.rejects(purchases.addPayment(STORE, cash.id, { amount: 1 }, MANAGER), /نقداً/);
  await assert.rejects(
    purchases.createPurchase(STORE, { supplierName: 'التاجر', paymentType: 'credit', dueDate: '2000-01-01' }, MANAGER),
    /قبل تاريخ القائمة/,
  );
});

test('حذف صنف من قائمة منتهية مسددة يحفظ الدفعات ويحدّث المخزون والمجموع', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(STORE, { supplierName: 'التاجر', paymentType: 'credit' }, MANAGER);
  const { product, item } = await purchases.addPurchaseItem(
    STORE, p.id, { newProduct: { nameAr: 'رز' }, quantity: 5, costPrice: 1000, retailPct: 20, expiresOn: EXP }, MANAGER, saveProduct,
  );
  await purchases.addPayment(STORE, p.id, { amount: 3000 }, MANAGER);
  await purchases.setPurchaseStatus(STORE, p.id, 'closed');
  const corrected = await purchases.removePurchaseItem(STORE, p.id, item.id, { password: '1984' }, MANAGER);
  assert.deepEqual([corrected.status, corrected.total, corrected.paid, corrected.remaining, corrected.payments.length], ['closed', 0, 3000, 0, 1]);
  assert.equal((await market.getStoreProduct(STORE, product.id)).stockQuantity, 0);
});

test('عدة دفعات بسعر مؤجَّل: حذف أي صنف ينقص قطعه فقط، والحذف المكرر لا يرجع الكمية مرتين', async () => {
  const STORE = freshStore();
  const p0 = await purchases.createPurchase(STORE, { supplierName: 'أ' + 'حمد' }, MANAGER);
  const { product } = await purchases.addPurchaseItem(
    STORE,
    p0.id,
    { newProduct: { nameAr: 'عدس' }, quantity: 10, costPrice: 1000, retailPct: 20, expiresOn: EXP },
    MANAGER,
    saveProduct,
  );
  const item = { productId: product.id, quantity: 5, costPrice: 1200, retailPct: 20, expiresOn: EXP };
  const p1 = await purchases.createPurchase(STORE, { supplierName: 'محمود' }, MANAGER);
  const a = await purchases.addPurchaseItem(STORE, p1.id, { ...item, priceMode: 'layered' }, MANAGER);
  const p2 = await purchases.createPurchase(STORE, { supplierName: 'محمود' }, MANAGER);
  const b = await purchases.addPurchaseItem(STORE, p2.id, item, MANAGER);
  assert.deepEqual([b.product.stockQuantity, b.product.nextPrice.oldQtyLeft], [20, 10]);

  await purchases.removePurchaseItem(STORE, p1.id, a.item.id, { password: '1984' }, MANAGER);
  let now = await market.getStoreProduct(STORE, product.id);
  assert.deepEqual([now.stockQuantity, now.nextPrice.oldQtyLeft, now.price], [15, 10, 1250]);
  await assert.rejects(purchases.removePurchaseItem(STORE, p1.id, a.item.id, { password: '1984' }, MANAGER), /غير موجود|حُذف/);
  now = await market.getStoreProduct(STORE, product.id);
  assert.equal(now.stockQuantity, 15);

  // سعر ثالث مختلف لا يُؤجَّل فوق المؤجَّل.
  await assert.rejects(
    purchases.addPurchaseItem(STORE, p2.id, { ...item, costPrice: 1400, priceMode: 'layered' }, MANAGER),
    /سعر موحّد/,
  );
  assert.equal((await purchases.priceCheck(STORE, product.id, 1400)).canLayer, false);

  await purchases.removePurchaseItem(STORE, p2.id, b.item.id, { password: '1984' }, MANAGER);
  now = await market.getStoreProduct(STORE, product.id);
  assert.deepEqual([now.stockQuantity, now.nextPrice], [10, undefined]);
});

test('تاريخ صلاحية ماضٍ لا يغيّر السعر، واسم تاجر فيه % لا يطابق غيره', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(STORE, { supplierName: 'النور' }, MANAGER);
  const { product } = await purchases.addPurchaseItem(
    STORE,
    p.id,
    { newProduct: { nameAr: 'ملح' }, quantity: 4, costPrice: 400, retailPct: 25, expiresOn: EXP },
    MANAGER,
    saveProduct,
  );
  await assert.rejects(
    purchases.addPurchaseItem(
      STORE,
      p.id,
      { productId: product.id, quantity: 2, costPrice: 800, retailPct: 25, expiresOn: '2020-01-01', priceMode: 'unified' },
      MANAGER,
    ),
    /مضى/,
  );
  assert.equal((await market.getStoreProduct(STORE, product.id)).price, product.price);
  const other = await purchases.createPurchase(STORE, { supplierName: 'الن%' }, MANAGER);
  assert.notEqual(other.supplierId, p.supplierId);
});

test('قائمة مرّ على آخر إضافة فيها 30 دقيقة: الإضافة بكلمة المرور فقط', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(STORE, { supplierName: 'تاجر القفل' }, WORKER);
  const item = (nameAr, extra = {}) => ({
    newProduct: { nameAr, subCategory: 'home_goods' }, quantity: 1, costPrice: 1000, retailPct: 20, ...extra,
  });
  // قائمة جديدة: بلا كلمة مرور.
  await purchases.addPurchaseItem(STORE, p.id, item('أول'), WORKER, saveProduct);
  // تمرّ المدة على القائمة وأصنافها.
  const old = new Date(Date.now() - purchases.PURCHASE_LOCK_MS - 60_000).toISOString();
  tables.kashier_purchases.forEach((r) => { r.created_at = old; });
  tables.kashier_purchase_items.forEach((r) => { r.created_at = old; });
  await assert.rejects(purchases.addPurchaseItem(STORE, p.id, item('ثاني'), WORKER, saveProduct), (e) => e.code === 'PURCHASE_LOCKED' && e.status === 403);
  await assert.rejects(purchases.addPurchaseItem(STORE, p.id, item('ثاني', { password: '1111' }), WORKER, saveProduct), /غير صحيحة/);
  const ok = await purchases.addPurchaseItem(STORE, p.id, item('ثاني', { password: '1984' }), WORKER, saveProduct);
  assert.equal(ok.product.nameAr, 'ثاني');
  // بعد الإضافة تُفتح من جديد للمدة نفسها.
  await purchases.addPurchaseItem(STORE, p.id, item('ثالث'), WORKER, saveProduct);
});

test('قائمة شراء: منتج بالوزن يُشترى بالكيلو ويُخزَّن بالغرام', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(STORE, { supplierName: 'علوة الخضار' }, MANAGER);
  const r = await purchases.addPurchaseItem(
    STORE,
    p.id,
    { newProduct: { nameAr: 'طماطم', subCategory: 'home_goods', scaleCode: '12' }, quantity: 5, costPrice: 1000, retailPct: 50 },
    MANAGER,
    saveProduct,
  );
  assert.deepEqual([r.product.scaleCode, r.product.stockQuantity, r.total], ['00012', 5000, 5000]);
  // رقم الميزان لا يتكرر.
  await assert.rejects(
    purchases.addPurchaseItem(STORE, p.id, { newProduct: { nameAr: 'خيار', subCategory: 'home_goods', scaleCode: '00012' }, quantity: 1, costPrice: 500, retailPct: 50 }, MANAGER, saveProduct),
    /مستعمل/,
  );
  // استلام إضافي لنفس المنتج: 2 كغم.
  const more = await purchases.addPurchaseItem(STORE, p.id, { productId: r.product.id, quantity: 2, costPrice: 1000, retailPct: 50 }, MANAGER, saveProduct);
  assert.equal(more.product.stockQuantity, 7000);
  // تغيير النوع والمخزون غير صفر مرفوض.
  await assert.rejects(market.setScaleCode(STORE, r.product.id, ''), /صفّر مخزون/);
  // حذف الصنف يُرجع الكيلوات بالغرام.
  await purchases.removePurchaseItem(STORE, p.id, more.item.id, { password: '1984' }, MANAGER);
  assert.equal((await market.getStoreProduct(STORE, r.product.id)).stockQuantity, 5000);
});

test('إدخال ذكي: المنتج يدخل المخزون ويبقى الباركود فارغاً حتى تعيينه', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(STORE, { supplierName: 'تاجر الإدخال الذكي' }, MANAGER);
  const { product, item } = await purchases.addPurchaseItem(STORE, p.id, {
    newProduct: { nameAr: 'صنف من صورة القائمة', subCategory: 'home_goods', deferBarcode: true },
    quantity: 24, costPrice: 1000, retailPct: 25, wholesalePct: 15,
  }, MANAGER, saveProduct);
  assert.equal(product.barcode, '');
  assert.equal(item.barcode, '');
  assert.equal(product.stockQuantity, 24);
  const generated = await market.generateFreeBarcode(await market.getStore(STORE));
  const updated = await market.updateProduct(STORE, product.id, { barcode: generated }, MANAGER);
  assert.equal(updated.barcode, generated);
  assert.equal(updated.stockQuantity, 24);
});

test('الإدخال الذكي يؤجل الصلاحية للدفعة الجديدة ثم يسجلها من المنتج', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(STORE, { supplierName: 'تاجر الصلاحية المؤجلة' }, MANAGER);
  const base = { newProduct: { nameAr: 'بسكويت', subCategory: 'food_items', deferBarcode: true }, quantity: 10, costPrice: 1000, retailPct: 15 };
  await assert.rejects(purchases.addPurchaseItem(STORE, p.id, base, MANAGER, saveProduct));
  const first = await purchases.addPurchaseItem(STORE, p.id, { ...base, deferExpiry: true }, MANAGER, saveProduct);
  assert.equal(first.item.expiresOn, null);
  assert.equal(first.product.stockQuantity, 10);
  assert.equal(first.product.expiry, undefined);
  const dated = await market.setExpiryBatches(STORE, first.product.id, [{ on: EXP, qty: 10 }]);
  assert.equal(dated.expiry.batches[0].qty, 10);
  const second = await purchases.addPurchaseItem(STORE, p.id, { productId: first.product.id, quantity: 5, costPrice: 1000, retailPct: 15, deferExpiry: true }, MANAGER);
  assert.equal(second.item.expiresOn, null);
  assert.equal(second.product.stockQuantity, 15);
  assert.equal(second.product.expiry.batches[0].qty, 10);
  const completed = await market.setExpiryBatches(STORE, first.product.id, [{ on: EXP, qty: 15 }]);
  assert.equal(completed.expiry.batches[0].qty, 15);
});

test('قائمة بالدولار: الكلفة تُحوَّل للدينار بسعر الصرف، والدَّين والتسديد بالدولار', async () => {
  const STORE = freshStore();
  await assert.rejects(
    purchases.createPurchase(STORE, { supplierName: 'المستورد', currency: 'USD' }, MANAGER),
    /سعر صرف/,
  );
  const p = await purchases.createPurchase(
    STORE,
    { supplierName: 'المستورد', currency: 'USD', exchangeRate: 1500, paymentType: 'partial', paidAmount: 2.5 },
    MANAGER,
  );
  assert.deepEqual([p.currency, p.exchangeRate, p.paid], ['USD', 1500, 2.5]);
  // سعر الصرف يتغيّر ما دامت القائمة فارغة.
  const edited = await purchases.updatePurchase(STORE, p.id, { exchangeRate: 1480 });
  assert.equal(edited.exchangeRate, 1480);
  await purchases.updatePurchase(STORE, p.id, { exchangeRate: 1500 });

  const r = await purchases.addPurchaseItem(
    STORE,
    p.id,
    { newProduct: { nameAr: 'شوكولاتة' }, quantity: 4, costUsd: 2.75, costPrice: 1, retailPct: 20, expiresOn: EXP },
    MANAGER,
    saveProduct,
  );
  // 2.75 × 1500 = 4125 دينار، والمفرد 4950 ← 5000.
  assert.deepEqual([r.item.unitCost, r.item.unitCostUsd, r.product.price], [4125, 2.75, 5000]);
  assert.equal(r.total, 11);
  const full = await purchases.getPurchase(STORE, p.id);
  assert.deepEqual([full.total, full.totalIqd, full.remaining], [11, 16500, 8.5]);
  await assert.rejects(purchases.updatePurchase(STORE, p.id, { exchangeRate: 1400 }), /بعد إضافة أصناف/);
  await assert.rejects(
    purchases.addPurchaseItem(STORE, p.id, { newProduct: { nameAr: 'بسكت' }, quantity: 1, retailPct: 20, expiresOn: EXP }, MANAGER, saveProduct),
    /بالدولار/,
  );

  await assert.rejects(purchases.addPayment(STORE, p.id, { amount: 9 }, MANAGER), /\$8\.5/);
  const paid = await purchases.addPayment(STORE, p.id, { amount: 3.25 }, MANAGER);
  assert.deepEqual([paid.paid, paid.remaining], [5.75, 5.25]);

  const [supplier] = await purchases.listSuppliers(STORE);
  assert.deepEqual([supplier.total, supplier.totalUsd, supplier.remainingUsd, supplier.paidUsd], [0, 11, 5.25, 5.75]);
});

test('حذف منتج أُضيف بالخطأ: من المنتجات والقائمة المفتوحة والإعدادات، ولا يُحذف المبيع ولا ما في قائمة منتهية', async () => {
  const STORE = freshStore();
  const list = await purchases.createPurchase(STORE, { supplierName: 'الكفيل' }, MANAGER);
  const add = (nameAr, barcode) =>
    purchases.addPurchaseItem(
      STORE,
      list.id,
      { newProduct: { nameAr, barcode }, quantity: 4, costPrice: 1000, retailPct: 25, expiresOn: EXP, lowStockAt: 2 },
      MANAGER,
      saveProduct,
    );
  const good = (await add('زبادي', '6260561255149')).product;
  const wrong = (await add('زبادي مكرر', '260561255149')).product;
  const sold = (await add('لبن', '111222333')).product;
  const ordered = (await add('جبن', '111222444')).product;

  const res = await purchases.deleteProduct(STORE, wrong.id, MANAGER);
  assert.deepEqual(res, { deleted: true, id: wrong.id, purchaseIds: [list.id] });
  const after = await purchases.getPurchase(STORE, list.id);
  assert.deepEqual([after.items.length, after.total], [3, 12000]);
  assert.ok(after.items.every((i) => i.productId !== wrong.id));
  assert.equal(tables.merchant_products.some((p) => p.id === wrong.id), false);
  const config = tables.merchant_profiles[0].pos_config;
  assert.equal(config.productDeletionRevision, 1);
  for (const key of ['stockAlerts', 'expiry', 'pricing']) {
    assert.equal(wrong.id in config[key].byProduct, false, key);
    assert.equal(good.id in config[key].byProduct, true, key);
  }
  await assert.rejects(purchases.deleteProduct(STORE, wrong.id, MANAGER), /غير موجود/);

  tables.kashier_pos_sales = [{ id: 's1', merchant_phone: STORE, items: [{ productId: sold.id, qty: 1 }] }];
  await assert.rejects(purchases.deleteProduct(STORE, sold.id, MANAGER), /بيع من قبل/);
  tables.customer_orders = [{ id: 'o1', merchant_phone: STORE, order_payload: { lineItems: [{ productId: ordered.id }] } }];
  await assert.rejects(purchases.deleteProduct(STORE, ordered.id, MANAGER), /بيع من قبل/);
  await purchases.setPurchaseStatus(STORE, list.id, 'closed');
  await assert.rejects(purchases.deleteProduct(STORE, good.id, MANAGER), /قائمة منتهية/);
  assert.equal((await purchases.getPurchase(STORE, list.id)).items.length, 3);
  assert.equal(tables.merchant_products.length, 3);
});

test('حذف قائمة الشراء يتطلب كلمة المرور وأن تكون فارغة', async () => {
  const STORE = freshStore();
  const purchase = await purchases.createPurchase(STORE, { supplierName:'تاجر تجربة الحذف' }, MANAGER);
  const entry = await purchases.addPurchaseItem(STORE, purchase.id, {newProduct:{nameAr:'تجربة حذف',subCategory:'home_goods'},quantity:8,costPrice:1000,retailPct:15}, MANAGER, saveProduct);
  await assert.rejects(purchases.deletePurchase(STORE,purchase.id,{password:'wrong'},MANAGER),/كلمة المرور/);
  assert.equal((await market.getStoreProduct(STORE,entry.product.id)).stockQuantity,8);
  await assert.rejects(purchases.deletePurchase(STORE,purchase.id,{password:'1984'},MANAGER), {code:'PURCHASE_NOT_EMPTY'});
  assert.equal((await market.getStoreProduct(STORE,entry.product.id)).stockQuantity,8);
  assert.equal((await purchases.getPurchase(STORE,purchase.id)).items.length,1);
  await purchases.removePurchaseItem(STORE,purchase.id,entry.item.id,{password:'1984'},MANAGER);
  await purchases.deletePurchase(STORE,purchase.id,{password:'1984'},MANAGER);
  assert.equal((await market.getStoreProduct(STORE,entry.product.id)).stockQuantity,0);
  await assert.rejects(purchases.getPurchase(STORE,purchase.id));
});

test('استكمال الصلاحية من قائمة التاجر يحفظ تاريخ الدفعة ويرجعها عند الحذف', async () => {
  const STORE=freshStore();
  const list=await purchases.createPurchase(STORE,{supplierName:'تجربة صلاحية القائمة'},MANAGER);
  const entry=await purchases.addPurchaseItem(STORE,list.id,{newProduct:{nameAr:'بسكويت',subCategory:'food_items',deferBarcode:true},quantity:6,costPrice:1000,retailPct:15,deferExpiry:true},MANAGER,saveProduct);
  const updated=await purchases.completePurchaseItemExpiry(STORE,list.id,entry.item.id,{expiresOn:EXP});
  assert.equal(updated.items[0].expiresOn,EXP);
  assert.equal((await market.getStoreProduct(STORE,entry.product.id)).expiry.batches[0].qty,6);
  await purchases.removePurchaseItem(STORE,list.id,entry.item.id,{password:'1984'},MANAGER);
  await purchases.deletePurchase(STORE,list.id,{password:'1984'},MANAGER);
  assert.equal((await market.getStoreProduct(STORE,entry.product.id)).stockQuantity,0);
});


test('يقرب سعر الشراء الكسري للدينار ويحتفظ بنسب ربح المفرد والجملة العشرية', async () => {
  const STORE = freshStore();
  const p = await purchases.createPurchase(STORE, {supplierName:'تاجر الكسور'}, MANAGER);
  const entry = await purchases.addPurchaseItem(STORE,p.id,{
    newProduct:{nameAr:'منتج سعر كسري',subCategory:'home_goods'},quantity:6,costPrice:1750.6,retailPct:12.5,wholesalePct:7.5,
  },MANAGER,saveProduct);
  assert.equal(entry.item.unitCost,1751);
  assert.equal(entry.item.lineTotal,10506);
  const saved = await market.getStoreProduct(STORE,entry.product.id);
  assert.equal(saved.costPrice,1751);
  assert.equal(saved.retailPct,12.5);
  assert.equal(saved.wholesalePct,7.5);
  assert.equal(saved.price,2000);
  assert.equal(saved.wholesalePrice,1882);
});

test('تفاصيل سطر الشراء تحفظ الكراتين والوحدة والملاحظات مع ثبات المخزون والمجموع', async () => {
  const store = freshStore();
  const purchase = await purchases.createPurchase(store, { supplierName: 'تاجر', paymentType: 'cash' }, MANAGER);
  const added = await purchases.addPurchaseItem(store, purchase.id, {
    newProduct: { nameAr: 'اختبار', subCategory: 'home_goods' }, quantity: 24, costPrice: 1000, retailPct: 15
  }, MANAGER, saveProduct);
  const details = { cartons: 2, unit: 'قطعة', notes: '12 في الكارتون' };
  const saved = await purchases.updatePurchaseItemDetails(store, purchase.id, added.item.id, details);
  assert.deepEqual({ cartons: saved.items[0].cartons, unit: saved.items[0].unit, notes: saved.items[0].notes }, details);
  assert.equal(saved.total, 24000);
  assert.equal(saved.items[0].qty, 24);
  assert.equal((await market.getStoreProduct(store, added.product.id)).stockQuantity, 24);
  await assert.rejects(purchases.updatePurchaseItemDetails(store, purchase.id, added.item.id, { ...details, cartons: -1, password: '1984' }));
});

test('تصحيح سطر شراء دون كلمة مرور: الاسم والباركود والكمية والأسعار والدين', async () => {
  const store = freshStore();
  const p = await purchases.createPurchase(store, { supplierName: 'تاجر اختبار', paymentType: 'credit' }, MANAGER);
  const added = await purchases.addPurchaseItem(store, p.id, {
    newProduct: { nameAr: 'بسكويت', subCategory: 'home_goods' }, quantity: 24, costPrice: 1000, retailPct: 15
  }, MANAGER, saveProduct);
  const patch = { productName: 'بسكويت جديد', barcode: '123456789', qty: 20, unitCost: 1200, retailPrice: 1500, wholesalePrice: 1400, cartons: 2, unit: 'قطعة', notes: 'مراجعة' };
  assert.equal((await purchases.authorizePurchaseEdit(store, p.id)).authorized, true);
  const updated = await purchases.updatePurchaseItemDetails(store, p.id, added.item.id, patch);
  assert.equal(updated.total, 24000);
  assert.equal(updated.remaining, 24000);
  assert.equal(updated.items[0].qty, 20);
  assert.equal(updated.items[0].unitCost, 1200);
  const product = await market.getStoreProduct(store, added.product.id);
  assert.equal(product.stockQuantity, 20);
  assert.equal(product.nameAr, patch.productName);
  assert.equal(product.barcode, patch.barcode);
  assert.equal(product.price, 1500);
  assert.equal(product.wholesalePrice, 1400);
  assert.equal(product.costPrice, 1200);
  const repeat = await purchases.updatePurchaseItemDetails(store, p.id, added.item.id, patch);
  assert.equal(repeat.items[0].qty, 20);
  assert.equal((await market.getStoreProduct(store, added.product.id)).stockQuantity, 20);
});

test('تصحيح كمية وصلاحية دفعة غذائية يحدّث المخزون وتاريخ الدفعة', async () => {
  const store = freshStore();
  const purchase = await purchases.createPurchase(store, { supplierName: 'تاجر', paymentType: 'cash' }, MANAGER);
  const added = await purchases.addPurchaseItem(store, purchase.id, {
    newProduct: { nameAr: 'حليب', subCategory: 'food_items' }, quantity: 12, costPrice: 1000, retailPct: 15, expiresOn: EXP
  }, MANAGER, saveProduct);
  const newExpiry = new Date(Date.now() + 90 * 86400000).toISOString().slice(0, 10);
  const saved = await purchases.updatePurchaseItemDetails(store, purchase.id, added.item.id, { password: '1984', qty: 10, expiresOn: newExpiry });
  assert.equal(saved.total, 10000);
  assert.equal(saved.items[0].expiresOn, newExpiry);
  const product = await market.getStoreProduct(store, added.product.id);
  assert.equal(product.stockQuantity, 10);
  assert.deepEqual(product.expiry.batches.map(({ on, qty }) => ({ on, qty })), [{ on: newExpiry, qty: 10 }]);
});

test('تعديل التاجر محمي بكلمة المرور ويبقي قوائمه وحساباته مرتبطة', async () => {
  const store = freshStore();
  const first = await purchases.createPurchase(store, { supplierName: 'تاجر قديم', paymentType: 'credit' }, MANAGER);
  await purchases.createPurchase(store, { supplierName: 'تاجر آخر', paymentType: 'cash' }, MANAGER);
  await purchases.addPurchaseItem(store, first.id, {
    newProduct: { nameAr: 'بسكويت', subCategory: 'home_goods' }, quantity: 3, costPrice: 1000, retailPct: 15
  }, MANAGER, saveProduct);
  await assert.rejects(purchases.authorizeSupplierEdit(store, first.supplierId, { password: '1234' }), /كلمة المرور/);
  await assert.rejects(purchases.updateSupplier(store, first.supplierId, { name: 'اسم جديد' }), /كلمة المرور/);
  await assert.rejects(purchases.updateSupplier(store, first.supplierId, { name: 'تاجر آخر', password: '1984' }), /مسبقاً/);
  assert.equal((await purchases.authorizeSupplierEdit(store, first.supplierId, { password: '1984' })).authorized, true);
  const updated = await purchases.updateSupplier(store, first.supplierId, { name: 'اسم جديد', phone: '07701234567', password: '1984' });
  assert.equal(updated.id, first.supplierId);
  assert.equal(updated.phone, '07701234567');
  const purchase = await purchases.getPurchase(store, first.id);
  assert.equal(purchase.supplierName, 'اسم جديد');
  assert.equal(purchase.total, 3000);
  assert.equal(purchase.remaining, 3000);
  const supplier = (await purchases.listSuppliers(store)).find((row) => row.id === first.supplierId);
  assert.equal(supplier.purchases, 1);
});

test('إنشاء قائمة من صفحة التاجر يتطلب إنهاء القائمة المفتوحة لنفس التاجر', async () => {
  const store = freshStore();
  const first = await purchases.createPurchase(store, { supplierName: 'تاجر', paymentType: 'cash' }, MANAGER);
  const input = { supplierId: first.supplierId, paymentType: 'cash', requireNoOpenSupplierPurchase: true };
  await assert.rejects(purchases.createPurchase(store, input, MANAGER), /قائمة مفتوحة/);
  await purchases.setPurchaseStatus(store, first.id, 'closed');
  const second = await purchases.createPurchase(store, input, MANAGER);
  assert.equal(second.supplierId, first.supplierId);
  assert.notEqual(second.id, first.id);
});

test('تحرير جدول المنتجات دون كلمة مرور يحفظ الأسعار المباشرة والكمية', async () => {
  const store = freshStore();
  const p = await purchases.createPurchase(store, { supplierName: 'تاجر', paymentType: 'cash' }, MANAGER);
  const { product } = await purchases.addPurchaseItem(store, p.id, {
    newProduct: { nameAr: 'بسكويت', subCategory: 'home_goods' }, quantity: 6, costPrice: 1000, retailPct: 15
  }, MANAGER, saveProduct);
  assert.equal((await purchases.authorizeCatalogEdit(store, product.id)).authorized, true);
  const saved = await purchases.updateCatalogGrid(store, product.id, { nameAr: 'جديد', price: 1150, costPrice: 1000, wholesalePrice: 1100, stockQuantity: 8, expectedStockQuantity: 6 }, MANAGER);
  assert.equal(saved.nameAr, 'جديد');
  assert.equal(saved.price, 1150);
  assert.equal(saved.wholesalePrice, 1100);
  assert.equal(saved.stockQuantity, 8);
  await assert.rejects(purchases.updateCatalogGrid(store, product.id, { password: '1984', stockQuantity: 9, expectedStockQuantity: 6 }, MANAGER), /تغير مخزون/);
});

test('المحاسبة: القيد مزدوج متوازن، مشتريات وبيع واسترجاع وإتلاف ومصروف', () => {
  const a=require('../supabase_repo/kashier_accounting');
  const d='2026-01-10', at=d+'T10:00:00Z';
  const ledger=a.buildLedger({
    purchases:[{id:'p',supplier_id:'s',invoice_date:d,total:10000,total_iqd:10000,payment_type:'credit'}],
    items:[{purchase_id:'p',product_id:'a',unit_cost:1000,created_at:at}], suppliers:[{id:'s',name:'تاجر'}],
    payments:[{id:'pay',purchase_id:'p',amount:2000,paid_on:d}],
    sales:[{id:'sale',created_at:at,total:3000,items:[{productId:'a',unitPrice:1500,qty:2,costTotal:2000}],payment_method:'cash'}],
    returns:[{id:'r',created_at:at,product_id:'a',qty:1,amount:1500}],damage:[{id:'d',created_at:at,cost_total:1000}],
    staffDebts:[],settlements:[],products:[],orders:[]
  },{accounting:{returnCosts:{r:{value:1000}},entries:[a.manualEntry({id:'expense-0001',date:d,kind:'expense',category:'rent',amount:500,description:'إيجار'},MANAGER)]}});
  assert.ok(ledger.journal.every(e=>a.balanced(e.lines)));
  const report=a.summarize(ledger.journal);
  assert.equal(report.totalDebit,report.totalCredit);
  assert.equal(report.byId.suppliers,8000);
  assert.equal(report.byId.inventory,8000);
  assert.equal(report.byId.cash,-1000);
  assert.equal(report.profit,-1000);
  assert.equal(report.assets,report.liabilities+report.equity);
  assert.equal(ledger.issues.length,0);
});

test('المحاسبة: منع تكرار مصروف وعكسه بقيد مقابل مع حفظ سجل العملية', async () => {
  const a=require('../supabase_repo/kashier_accounting');
  const store=freshStore();
  const input={id:'expense-test-001',date:market.baghdadToday(),kind:'expense',category:'utilities',amount:150000,description:'كهرباء'};
  const first=await a.postEntry(store,input,MANAGER);
  const same=await a.postEntry(store,input,MANAGER);
  assert.equal(same.id,first.id);
  await assert.rejects(a.postEntry(store,{...input,amount:200000},MANAGER),/معرف العملية/);
  const reversal=await a.reverseEntry(store,{id:first.id,reason:'تصحيح',date:market.baghdadToday()},MANAGER);
  assert.equal(reversal.reverses,first.id);
  const records=tables.merchant_profiles[0].pos_config.accounting.entries;
  assert.equal(records.length,2);
  assert.equal(a.summarize(records).profit,0);
  assert.equal(a.summarize(records).byId.cash,0);
});

test('المحاسبة: منع قيد غير متوازن وحفظ رواتب وسلف الموظف',()=>{
  const a=require('../supabase_repo/kashier_accounting');
  const date=market.baghdadToday(),staff=[{id:'emp',displayName:'موظف'}];
  const base={id:'salary-test-0001',date,description:'راتب',staffId:'emp'};
  assert.throws(()=>a.manualEntry({...base,kind:'journal',lines:[{account:'cash',debit:1000},{account:'capital',credit:500}]},MANAGER,staff),/غير متوازن/);
  const entries=[a.manualEntry({...base,kind:'salaryAccrual',amount:500000},MANAGER,staff),a.manualEntry({...base,id:'advance-test-0001',kind:'advance',amount:100000},MANAGER,staff),a.manualEntry({...base,id:'offset-test-0001',kind:'salaryOffset',amount:100000},MANAGER,staff),a.manualEntry({...base,id:'payment-test-0001',kind:'salaryPayment',amount:400000},MANAGER,staff)];
  const r=a.summarize(entries);
  assert.equal(r.byId.payroll,0);assert.equal(r.byId.staffReceivable,0);assert.equal(r.byId.salary,500000);assert.equal(r.byId.cash,-500000);
});

test('نسب الربح في جدول المنتجات والقائمة تحسب السعر بالدينار وتبقي كلفة الشراء ثابتة', async () => {
  const store = freshStore();
  const p = await purchases.createPurchase(store, { supplierName: 'تاجر', paymentType: 'cash' }, MANAGER);
  const { product, item } = await purchases.addPurchaseItem(store, p.id, {
    newProduct: { nameAr: 'حليب', subCategory: 'home_goods' }, quantity: 6, costPrice: 1000, retailPct: 20
  }, MANAGER, saveProduct);
  const updated = await purchases.updatePurchaseItemDetails(store, p.id, item.id, { password: '1984', retailPct: 15, wholesalePct: 10 });
  assert.equal(updated.items[0].retailPrice,1150);
  assert.equal(updated.items[0].wholesalePrice,1100);
  assert.equal(updated.items[0].retailProfitPct,15);
  assert.equal(updated.items[0].wholesaleProfitPct,10);
  assert.equal(updated.total,6000);
  assert.equal((await market.getStoreProduct(store,product.id)).stockQuantity,6);
  const catalog = await purchases.updateCatalogGrid(store,product.id,{password:'1984',retailPct:17.5,wholesalePct:12.5},MANAGER);
  assert.equal(catalog.price,1175);
  assert.equal(catalog.wholesalePrice,1125);
  const cleared = await purchases.updateCatalogGrid(store,product.id,{password:'1984',wholesalePct:null},MANAGER);
  assert.equal(cleared.wholesalePrice,undefined);
  await assert.rejects(purchases.updateCatalogGrid(store,product.id,{password:'1984',retailPct:5,wholesalePct:10},MANAGER),/تحقق/);
});

test('طباعة كامل الدفعة تعتمد عدد آخر استلام وليس إجمالي المخزون',async()=>{
  const store=freshStore();
  const first=await purchases.createPurchase(store,{supplierName:'تاجر',paymentType:'cash'},MANAGER);
  const {product}=await purchases.addPurchaseItem(store,first.id,{newProduct:{nameAr:'بسكويت',subCategory:'home_goods'},quantity:30,costPrice:1000,retailPct:15},MANAGER,saveProduct);
  const second=await purchases.createPurchase(store,{supplierName:'تاجر',paymentType:'cash'},MANAGER);
  await purchases.addPurchaseItem(store,second.id,{productId:product.id,quantity:12,costPrice:1000,retailPct:15},MANAGER);
  const latest=await purchases.latestReceiptQuantity(store,product.id);
  assert.equal(latest.qty,12);
  assert.equal(latest.purchaseId,second.id);
  assert.equal((await market.getStoreProduct(store,product.id)).stockQuantity,42);
});

test('free merchandise adds 66 units without changing invoice or existing catalog pricing', async () => {
  const store = freshStore();
  const p = await purchases.createPurchase(store, { supplierName: 'Pepsi', invoiceNo: '105470', paymentType: 'credit' }, MANAGER);
  const existing = await purchases.addPurchaseItem(store, p.id, {
    newProduct: { nameAr: 'Sting 250 ml', subCategory: 'home_goods' },
    quantity: 1, costPrice: 259878, retailPct: 15, wholesalePct: 10,
  }, MANAGER, saveProduct);
  const existingBefore = await market.getStoreProduct(store, existing.product.id);
  tables.kashier_purchase_items[0].created_at = new Date(Date.now() - 31 * 60_000).toISOString();
  const free = { costPrice: 0, free: true, deferExpiry: true };
  await assert.rejects(purchases.addPurchaseItem(store,p.id,{...free,productId:existing.product.id,quantity:30},MANAGER,saveProduct), {code:'PURCHASE_LOCKED'});
  await assert.rejects(purchases.addPurchaseItem(store,p.id,{...free,productId:existing.product.id,quantity:30,password:'wrong'},MANAGER,saveProduct), {code:'PURCHASE_LOCKED'});
  const extra = await purchases.addPurchaseItem(store,p.id,{...free,productId:existing.product.id,quantity:30,retailPrice:500,password:'1984'},MANAGER,saveProduct);
  assert.equal(extra.item.unitCost,0);
  assert.equal(extra.item.lineTotal,0);
  assert.equal(extra.product.stockQuantity,31);
  assert.deepEqual([extra.product.costPrice,extra.product.price,extra.product.wholesalePrice],[existingBefore.costPrice,existingBefore.price,existingBefore.wholesalePrice]);
  const pepsi = await purchases.addPurchaseItem(store,p.id,{...free,newProduct:{nameAr:'Pepsi 750 ml',subCategory:'food_items',deferBarcode:true},quantity:12,retailPrice:750},MANAGER,saveProduct);
  const water = await purchases.addPurchaseItem(store,p.id,{...free,newProduct:{nameAr:'Aquafina 330 ml',subCategory:'food_items',deferBarcode:true},quantity:24,retailPrice:250},MANAGER,saveProduct);
  assert.equal(pepsi.product.costPrice,0);
  assert.equal((await market.getStoreProduct(store,pepsi.product.id)).costPrice,0);
  assert.equal(pepsi.product.price,750);
  assert.equal(water.product.price,250);
  const invoice = await purchases.getPurchase(store,p.id);
  assert.equal(invoice.total,259878);
  assert.equal(invoice.remaining,259878);
  assert.equal(invoice.items.filter(row=>row.unitCost===0).reduce((sum,row)=>sum+row.qty,0),66);
  assert.equal((await purchases.priceCheck(store,existing.product.id,259878)).changed,false);
  const edited = await purchases.updatePurchaseItemDetails(store,p.id,pepsi.item.id,{unitCost:0,qty:12,barcode:'2026001234567',retailPrice:750});
  assert.equal(edited.items.find(row=>row.id===pepsi.item.id).unitCost,0);
  assert.equal(edited.total,259878);
  await assert.rejects(purchases.addPurchaseItem(store,p.id,{...free,newProduct:{nameAr:'Invalid',subCategory:'home_goods'},quantity:1},MANAGER,saveProduct), /سعر بيع/);
});

test('free merchandise in USD costs zero dollars and preserves supplier balance', async () => {
  const store = freshStore();
  const p = await purchases.createPurchase(store,{supplierName:'USD supplier',paymentType:'credit',currency:'USD',exchangeRate:1500},MANAGER);
  const result = await purchases.addPurchaseItem(store,p.id,{newProduct:{nameAr:'Gift',subCategory:'home_goods'},quantity:3,costUsd:0,retailPrice:500},MANAGER,saveProduct);
  assert.equal(result.item.unitCostUsd,0);
  assert.equal(result.item.unitCost,0);
  assert.equal(result.product.costPrice,0);
  assert.equal(result.total,0);
});

test('empty purchase deletion rejects recorded monetary payments', async () => {
  const store=freshStore();
  const purchase=await purchases.createPurchase(store,{supplierName:'Paid supplier',paymentType:'credit'},MANAGER);
  const entry=await purchases.addPurchaseItem(store,purchase.id,{newProduct:{nameAr:'Paid product',subCategory:'home_goods'},quantity:2,costPrice:1000,retailPct:15},MANAGER,saveProduct);
  await purchases.addPayment(store,purchase.id,{amount:1000},MANAGER);
  await purchases.removePurchaseItem(store,purchase.id,entry.item.id,{password:'1984'},MANAGER);
  await assert.rejects(purchases.deletePurchase(store,purchase.id,{password:'1984'},MANAGER),/دفعات مالية/);
  assert.equal((await purchases.getPurchase(store,purchase.id)).payments.length,1);
});

test('concurrent receipt cannot be silently removed by purchase deletion', async () => {
  const store=freshStore();
  const purchase=await purchases.createPurchase(store,{supplierName:'Concurrent supplier'},MANAGER);
  const receipt=purchases.addPurchaseItem(store,purchase.id,{newProduct:{nameAr:'Concurrent product',subCategory:'home_goods'},quantity:2,costPrice:1000,retailPct:15},MANAGER,saveProduct);
  const removal=purchases.deletePurchase(store,purchase.id,{password:'1984'},MANAGER);
  const entry=await receipt;
  await assert.rejects(removal,{code:'PURCHASE_NOT_EMPTY'});
  assert.equal((await purchases.getPurchase(store,purchase.id)).items.length,1);
  assert.equal((await market.getStoreProduct(store,entry.product.id)).stockQuantity,2);
});

test('one batch password approves twenty items, corrects invoice lines and prevents repeated execution', async () => {
  const store=freshStore();
  const purchase=await purchases.createPurchase(store,{supplierName:'Batch supplier',invoiceNo:'BATCH-20',paymentType:'credit'},MANAGER);
  const existing=await purchases.addPurchaseItem(store,purchase.id,{newProduct:{nameAr:'Existing merchandise',subCategory:'home_goods'},quantity:1,costPrice:1000,retailPct:15},MANAGER,saveProduct);
  const plan={purchaseId:purchase.id,expectedTotal:1000,operations:[
    {kind:'correct',itemId:existing.item.id,patch:{productName:'Corrected merchandise'}},
    ...Array.from({length:20},(_,i)=>({kind:'add',item:{newProduct:{nameAr:'Free item '+i,subCategory:'home_goods',deferBarcode:true},quantity:1,costPrice:0,retailPrice:500}}))
  ]};
  const review=await purchases.previewPurchaseBatch(store,plan);
  assert.equal(review.rows.length,21);assert.equal(review.total,1000);
  assert.equal((await purchases.getPurchase(store,purchase.id)).items.length,1);
  const approval={batchId:'batch-approval-123456789',revision:review.revision,plan,password:'wrong'};
  await assert.rejects(purchases.applyPurchaseBatch(store,approval,MANAGER,saveProduct),{code:'PURCHASE_EDIT_PASSWORD'});
  await assert.rejects(purchases.applyPurchaseBatch(store,{...approval,password:'1984'},WORKER,saveProduct),{status:403});
  approval.password='1984';
  const result=await purchases.applyPurchaseBatch(store,approval,MANAGER,saveProduct);
  assert.equal(result.status,'completed');assert.equal(result.results.length,21);assert.equal(result.actualTotal,1000);
  const saved=await purchases.getPurchase(store,purchase.id);
  assert.equal(saved.items.length,21);assert.equal(saved.total,1000);assert.equal(saved.items[0].productName,'Corrected merchandise');
  const retry=await purchases.applyPurchaseBatch(store,approval,MANAGER,saveProduct);
  assert.equal(retry.status,'completed');assert.equal((await purchases.getPurchase(store,purchase.id)).items.length,21);
  assert.equal((await purchases.getPurchaseBatch(store,approval.batchId)).status,'completed');
  assert(!JSON.stringify((await market.requirePosStore(store)).config.purchaseBatchApprovals).includes('1984'));
});

test('batch preview rejects deletion, sensitive fields, wrong totals and stale approval', async()=>{
  const store=freshStore();const purchase=await purchases.createPurchase(store,{supplierName:'Batch guard'},MANAGER);
  const plan={purchaseId:purchase.id,expectedTotal:1000,operations:[{kind:'add',item:{newProduct:{nameAr:'Batch product',subCategory:'home_goods'},quantity:1,costPrice:1000,retailPct:15}}]};
  await assert.rejects(purchases.previewPurchaseBatch(store,{...plan,operations:[{kind:'delete',itemId:'x'}]}),/الإضافة والتصحيح/);
  await assert.rejects(purchases.previewPurchaseBatch(store,{...plan,expectedTotal:1200}),/لا يطابق/);
  await assert.rejects(purchases.previewPurchaseBatch(store,{...plan,password:'1984'}),/غير مسموح/);
  const review=await purchases.previewPurchaseBatch(store,plan);
  await purchases.addPurchaseItem(store,purchase.id,{newProduct:{nameAr:'Another product',subCategory:'home_goods'},quantity:1,costPrice:500,retailPct:20},MANAGER,saveProduct);
  await assert.rejects(purchases.applyPurchaseBatch(store,{batchId:'stale-approval-1234567',revision:review.revision,plan,password:'1984'},MANAGER,saveProduct));
  assert.equal((await purchases.getPurchase(store,purchase.id)).items.length,1);
});

test('one approval creates a new credit invoice with all its rows',async()=>{
  const store=freshStore();
  const plan={purchase:{supplierName:'New batch supplier',invoiceNo:'NEW-42',paymentType:'credit',currency:'IQD'},expectedTotal:2000,operations:[
    {kind:'add',item:{newProduct:{nameAr:'Paid item',subCategory:'home_goods'},quantity:2,costPrice:1000,retailPct:15}},
    {kind:'add',item:{newProduct:{nameAr:'Free gift',subCategory:'home_goods'},quantity:3,costPrice:0,retailPrice:500}}
  ]};
  const review=await purchases.previewPurchaseBatch(store,plan);
  const result=await purchases.applyPurchaseBatch(store,{batchId:'new-purchase-approval123',revision:review.revision,plan,password:'1984'},MANAGER,saveProduct);
  assert.equal(result.status,'completed');assert.equal(result.results.length,2);assert.equal(result.actualTotal,2000);
  const list=await purchases.getPurchase(store,result.purchaseId);assert.equal(list.items.length,2);assert.equal(list.remaining,2000);
});

test('a partial batch does not retry completed or ambiguous rows',async()=>{
  const store=freshStore();
  const purchase=await purchases.createPurchase(store,{supplierName:'Partial test'},MANAGER);
  const plan={purchaseId:purchase.id,expectedTotal:2000,operations:[{kind:'add',item:{newProduct:{nameAr:'First item',subCategory:'home_goods'},quantity:1,costPrice:1000,retailPct:15}},{kind:'add',item:{newProduct:{nameAr:'Second item',subCategory:'home_goods'},quantity:1,costPrice:1000,retailPct:15}}]};
  const preview=await purchases.previewPurchaseBatch(store,plan);
  let calls=0;
  const flaky=async(phone,data)=>{calls++;if(calls===2)throw Error('simulated interruption');return saveProduct(phone,data);};
  const input={batchId:'partial-approval-123456',revision:preview.revision,plan,password:'1984'};
  const first=await purchases.applyPurchaseBatch(store,input,MANAGER,flaky);
  assert.equal(first.status,'review_required');assert.equal(first.results.length,1);assert.equal(first.currentOperation,2);
  const retry=await purchases.applyPurchaseBatch(store,input,MANAGER,flaky);
  assert.equal(retry.status,'review_required');assert.equal(calls,2);
  assert.equal((await purchases.getPurchase(store,purchase.id)).items.length,1);
});

test('one purchase batch creates a new product, receives an existing product and corrects quantity and prices on the same invoice',async()=>{
  const store=freshStore();
  const invoice=await purchases.createPurchase(store,{supplierName:'Mixed batch supplier',invoiceNo:'MIXED-001',paymentType:'credit'},MANAGER);
  const corrected=await purchases.addPurchaseItem(store,invoice.id,{newProduct:{nameAr:'First product',subCategory:'home_goods'},quantity:2,costPrice:400,retailPct:25},MANAGER,saveProduct);
  const existing=await purchases.addPurchaseItem(store,invoice.id,{newProduct:{nameAr:'Existing product',subCategory:'home_goods'},quantity:3,costPrice:200,retailPct:25,wholesalePct:10},MANAGER,saveProduct);
  const existingBefore=await market.getStoreProduct(store,existing.product.id);
  const plan={purchaseId:invoice.id,expectedTotal:5600,operations:[
    {kind:'correct',itemId:corrected.item.id,patch:{productName:'Corrected product',qty:4,unitCost:500,retailPrice:700,wholesalePrice:600,barcode:'2026000000123'}},
    {kind:'add',item:{productId:existing.product.id,quantity:2,costPrice:0,free:true}},
    {kind:'add',item:{newProduct:{nameAr:'New product',subCategory:'home_goods',deferBarcode:true},quantity:3,costPrice:1000,retailPct:15,wholesalePct:10}}
  ]};
  const preview=await purchases.previewPurchaseBatch(store,plan);
  assert.equal(preview.before,1400);
  assert.equal(preview.total,5600);
  assert.equal(preview.rows.length,3);
  const input={batchId:'mixed-batch-approval-2026',revision:preview.revision,plan,password:'wrong'};
  await assert.rejects(purchases.applyPurchaseBatch(store,input,MANAGER,saveProduct),{code:'PURCHASE_EDIT_PASSWORD'});
  assert.equal((await purchases.getPurchase(store,invoice.id)).total,1400);
  input.password='1984';
  const approved=await purchases.applyPurchaseBatch(store,input,MANAGER,saveProduct);
  assert.equal(approved.status,'completed');assert.equal(approved.results.length,3);assert.equal(approved.actualTotal,5600);
  const saved=await purchases.getPurchase(store,invoice.id);
  const correctedRow=saved.items.find(row=>row.id===corrected.item.id);
  assert.deepEqual([correctedRow.qty,correctedRow.unitCost,correctedRow.retailPrice,correctedRow.wholesalePrice],[4,500,700,600]);
  const correctedProduct=await market.getStoreProduct(store,corrected.product.id);
  assert.deepEqual([correctedProduct.stockQuantity,correctedProduct.nameAr,correctedProduct.price,correctedProduct.wholesalePrice,correctedProduct.barcode],[4,'Corrected product',700,600,'2026000000123']);
  const existingProduct=await market.getStoreProduct(store,existing.product.id);
  assert.deepEqual([existingProduct.stockQuantity,existingProduct.costPrice,existingProduct.price,existingProduct.wholesalePrice],[5,existingBefore.costPrice,existingBefore.price,existingBefore.wholesalePrice]);
  const newRow=saved.items.find(row=>row.productName==='New product');
  assert.equal((await market.getStoreProduct(store,newRow.productId)).stockQuantity,3);
  assert.equal(saved.total,5600);assert.equal(saved.remaining,5600);
  await purchases.applyPurchaseBatch(store,input,MANAGER,saveProduct);
  assert.equal((await purchases.getPurchase(store,invoice.id)).items.length,4);
  await assert.rejects(purchases.previewPurchaseBatch(store,{...plan,operations:[{kind:'sale',item:{}}]}));
  await assert.rejects(purchases.previewPurchaseBatch(store,{...plan,operations:[{kind:'correct',itemId:corrected.item.id,patch:{qty:4,paymentMethod:'cash'}}]}));
  await assert.rejects(purchases.deletePurchase(store,invoice.id,{password:'1984'},MANAGER),{code:'PURCHASE_NOT_EMPTY'});
});

test('supplier deletion requires confirmation, password, ownership and no linked purchases', async () => {
  const store = freshStore();
  tables.kashier_suppliers = [
    { id: 'empty', merchant_phone: store, name: 'Empty' },
    { id: 'linked', merchant_phone: store, name: 'Linked' },
    { id: 'foreign', merchant_phone: '+964999999', name: 'Foreign' },
  ];
  tables.kashier_purchases = [{ id: 'list', merchant_phone: store, supplier_id: 'linked', total: 100, paid: 0 }];
  assert.equal((await purchases.previewSupplierDeletion(store, 'empty')).eligible, true);
  assert.equal((await purchases.previewSupplierDeletion(store, 'linked')).eligible, false);
  const password = process.env.KASHIER_PURCHASE_PASSWORD || '1984';
  await assert.rejects(purchases.deleteSupplier(store, 'empty', { confirmed: true, password: 'wrong' }));
  await assert.rejects(purchases.deleteSupplier(store, 'empty', { password }));
  await assert.rejects(purchases.deleteSupplier(store, 'linked', { confirmed: true, password }));
  await assert.rejects(purchases.deleteSupplier(store, 'foreign', { confirmed: true, password }));
  assert.equal(tables.kashier_suppliers.length, 3);
  assert.equal((await purchases.deleteSupplier(store, 'empty', { confirmed: true, password })).deleted, true);
  assert.equal(tables.kashier_suppliers.length, 2);
  assert.equal(tables.kashier_purchases.length, 1);
  await assert.rejects(purchases.deleteSupplier(store, 'empty', { confirmed: true, password }));
});

test('purchase batch validates required sections before approval and allows deferred barcode', async () => {
  const store = freshStore();
  tables.merchant_profiles[0].product_sections = [
    { id: 'food-main', nameAr: 'غذائية', department: 'food_items' },
    { id: 'home-main', nameAr: 'منزلية', department: 'home_goods' },
  ];
  const invoice = await purchases.createPurchase(store, { supplierName: 'Test supplier' }, MANAGER);
  const newProduct = { nameAr: 'بامبرز عناية 1', subCategory: 'home_goods', deferBarcode: true };
  const plan = { purchaseId: invoice.id, expectedTotal: 59000, operations: [
    { kind: 'add', item: { newProduct, quantity: 4, costPrice: 14750, retailPct: 15, wholesalePct: 10 } },
  ] };
  await assert.rejects(purchases.previewPurchaseBatch(store, plan), error => {
    assert.equal(error.code, 'SECTION_REQUIRED');
    assert.equal(error.details.index, 1);
    assert.deepEqual(error.details.availableSections, [{ id: 'home-main', nameAr: 'منزلية' }]);
    return true;
  });
  assert.equal((await purchases.getPurchase(store, invoice.id)).items.length, 0);
  newProduct.sectionId = 'food-main';
  await assert.rejects(purchases.previewPurchaseBatch(store, plan), { code: 'SECTION_DEPARTMENT_MISMATCH' });
  newProduct.sectionId = 'home-main';
  const preview = await purchases.previewPurchaseBatch(store, plan);
  assert.equal(preview.rows[0].sectionId, 'home-main');
  const realisticSave = async (phone, data) => {
    assert.equal(data.section_id, 'home-main');
    assert.equal(data.barcode, null);
    return saveProduct(phone, data);
  };
  const result = await purchases.applyPurchaseBatch(store, {
    batchId: 'validated-section-123456', revision: preview.revision, plan, password: process.env.KASHIER_PURCHASE_PASSWORD || '1984',
  }, MANAGER, realisticSave);
  assert.equal(result.status, 'completed');
  const saved = await purchases.getPurchase(store, invoice.id);
  assert.equal(saved.total, 59000);
  assert.equal(saved.items[0].barcode, '');
  assert.equal(saved.items[0].qty, 4);
  assert.equal((await market.getStoreProduct(store, saved.items[0].productId)).stockQuantity, 4);
});

test('500 purchase operations use one background approval and cannot be applied twice', async () => {
  const store = freshStore();
  const invoice = await purchases.createPurchase(store, { supplierName: 'Large batch' }, MANAGER);
  const operations = Array.from({ length: 500 }, (_, index) => ({
    kind: 'add',
    item: {
      newProduct: { nameAr: 'Large item ' + (index + 1), subCategory: 'home_goods', deferBarcode: true },
      quantity: 1, costPrice: 1000, retailPct: 15,
    },
  }));
  const plan = { purchaseId: invoice.id, expectedTotal: 500000, operations };
  await assert.rejects(purchases.previewPurchaseBatch(store, { ...plan, expectedTotal: 501000, operations: [...operations, operations[0]] }), /500/);
  const preview = await purchases.previewPurchaseBatch(store, plan);
  assert.equal(preview.rows.length, 500);
  let releaseFirst;
  const firstGate = new Promise(resolve => { releaseFirst = resolve; });
  let saves = 0;
  const delayedSave = async (phone, data) => {
    if (++saves === 1) await firstGate;
    return saveProduct(phone, data);
  };
  const input = { batchId: 'large-approval-500-operations', revision: preview.revision, plan, password: process.env.KASHIER_PURCHASE_PASSWORD || '1984' };
  const started = await purchases.applyPurchaseBatch(store, input, MANAGER, delayedSave, { background: true });
  assert.equal(started.status, 'executing');
  const repeated = await purchases.applyPurchaseBatch(store, input, MANAGER, delayedSave, { background: true });
  assert.equal(repeated.id, started.id);
  releaseFirst();
  let done;
  for (let count = 0; count < 300; count++) {
    done = await purchases.getPurchaseBatch(store, input.batchId);
    if (done.status !== 'executing') break;
    await new Promise(resolve => setTimeout(resolve, 10));
  }
  assert.equal(done.status, 'completed');
  assert.equal(done.results.length, 500);
  assert.equal(saves, 500);
  assert.equal((await purchases.getPurchase(store, invoice.id)).total, 500000);
  const saved = await purchases.getPurchase(store, invoice.id);
  assert.equal(saved.items.length, 500);
  await purchases.applyPurchaseBatch(store, input, MANAGER, delayedSave, { background: true });
  assert.equal(saves, 500);
});

test('invoice totals and preview include more than 1000 stored purchase items', async () => {
  const store = freshStore();
  const invoice = await purchases.createPurchase(store, { supplierName: 'Paged invoice' }, MANAGER);
  tables.kashier_purchase_items = Array.from({ length: 1001 }, (_, index) => ({
    id: 'row' + String(index).padStart(4, '0'), purchase_id: invoice.id, merchant_phone: store,
    product_id: 'p' + index, product_name: 'Item ' + index, qty: 1, unit_cost: 100,
    created_at: new Date(Date.now() + index).toISOString(),
  }));
  tables.kashier_purchases.find(row => row.id === invoice.id).total = 100100;
  const full = await purchases.getPurchase(store, invoice.id);
  assert.equal(full.items.length, 1001);
  const preview = await purchases.previewPurchaseBatch(store, { purchaseId: invoice.id, expectedTotal: 100200,
    operations: [{ kind: 'add', item: { newProduct: { nameAr: 'Last item', subCategory: 'home_goods', deferBarcode: true }, quantity: 1, costPrice: 100, retailPct: 15 } }],
  });
  assert.equal(preview.before, 100100);
  const result = await purchases.applyPurchaseBatch(store, { batchId: 'paginated-approval-12345', revision: preview.revision, plan: { purchaseId: invoice.id, expectedTotal: 100200, operations: [{ kind: 'add', item: { newProduct: { nameAr: 'Last item', subCategory: 'home_goods', deferBarcode: true }, quantity: 1, costPrice: 100, retailPct: 15 } }] }, password: process.env.KASHIER_PURCHASE_PASSWORD || '1984' }, MANAGER, saveProduct);
  assert.equal(result.status, 'completed');
  assert.equal((await purchases.getPurchase(store, invoice.id)).items.length, 1002);
});

test('manager direct batch accepts older open invoice without a password while preventing retry duplicates', async () => {
  const store=freshStore();
  const purchase=await purchases.createPurchase(store,{supplierName:'Direct batch'},MANAGER);
  const old=await purchases.addPurchaseItem(store,purchase.id,{newProduct:{nameAr:'Existing',subCategory:'home_goods'},quantity:1,costPrice:1000,retailPct:15},MANAGER,saveProduct);
  tables.kashier_purchase_items.find(row=>row.id===old.item.id).created_at='2026-01-01T00:00:00Z';
  const plan={purchaseId:purchase.id,expectedTotal:1000,operations:[
    {kind:'correct',itemId:old.item.id,patch:{productName:'Updated'}},
    {kind:'add',item:{newProduct:{nameAr:'Free item',subCategory:'home_goods',deferBarcode:true},quantity:2,costPrice:0,retailPrice:500}}
  ]};
  const review=await purchases.previewPurchaseBatch(store,plan);
  const request={batchId:'direct-batch-123456789',revision:review.revision,plan};
  await assert.rejects(purchases.applyPurchaseBatch(store,request,MANAGER,saveProduct),{status:403});
  await assert.rejects(purchases.applyPurchaseBatch(store,request,WORKER,saveProduct,{directManager:true}),{status:403});
  const result=await purchases.applyPurchaseBatch(store,request,MANAGER,saveProduct,{directManager:true});
  assert.equal(result.status,'completed');
  assert.equal(result.results.length,2);
  assert.equal((await purchases.getPurchase(store,purchase.id)).total,1000);
  await purchases.applyPurchaseBatch(store,request,MANAGER,saveProduct,{directManager:true});
  assert.equal((await purchases.getPurchase(store,purchase.id)).items.length,2);
});

test('preview temporary product merge validates physical count, barcode and keeps exact receipt cost', async()=>{
 const store=freshStore();
 const invoice=await purchases.createPurchase(store,{supplierName:'Merge test'},MANAGER);
 const pending=await purchases.addPurchaseItem(store,invoice.id,{newProduct:{nameAr:'Temporary',subCategory:'home_goods',deferBarcode:true},quantity:1,costPrice:16250,retailPct:15},MANAGER,saveProduct);
 const target=await purchases.addPurchaseItem(store,invoice.id,{newProduct:{nameAr:'Registered',subCategory:'home_goods',barcode:'4015400671336'},quantity:16,costPrice:938,retailPct:15},MANAGER,saveProduct);
 const plan={purchaseId:invoice.id,itemId:pending.item.id,targetProductId:target.product.id,barcode:'4015400671336',unitsPerSourceUnit:16,expectedFinalStock:32,unit:'كيس'};
 const result=await purchases.previewProductMerge(store,plan);
 assert.equal(result.stockAfter,32);assert.equal(result.unitCostIqd,1015.625);assert.equal(result.lineTotalIqd,16250);
 assert.equal((await purchases.getPurchase(store,invoice.id)).total,31258);
 await assert.rejects(purchases.previewProductMerge(store,{...plan,expectedFinalStock:33}),/الجرد/);
 await assert.rejects(purchases.previewProductMerge(store,{...plan,barcode:'6281008515121'}),/باركود/);
 await assert.rejects(purchases.applyProductMerge(store,{mergeId:'merge-approval-test-123456',revision:result.revision,plan},WORKER),{status:403});
 tables.kashier_pos_sales=[{id:'sale',merchant_phone:store,items:[{productId:pending.product.id,qty:1}]}];
 await assert.rejects(purchases.previewProductMerge(store,plan),/مبيعات/);
});
test('merged fractional purchase receipt preserves exact total during unrelated correction',async()=>{
 const store=freshStore();
 const invoice=await purchases.createPurchase(store,{supplierName:'Fractional merge'},MANAGER);
 const saved=await purchases.addPurchaseItem(store,invoice.id,{newProduct:{nameAr:'Registered',subCategory:'home_goods',barcode:'4015400671336'},quantity:16,costPrice:1016,retailPct:15},MANAGER,saveProduct);
 const row=tables.kashier_purchase_items.find(x=>x.id===saved.item.id);
 Object.assign(row,{unit_cost:1015.625,line_cost_iqd:16250,merge_data:{originalProductId:'temporary',originalUnitCost:16250,originalQty:1,unitsPerSourceUnit:16}});
 Object.assign(tables.kashier_purchases.find(x=>x.id===invoice.id),{total:16250,total_iqd:16250});
 const full=await purchases.getPurchase(store,invoice.id);assert.equal(full.items[0].unitCost,1015.625);assert.equal(full.items[0].lineTotal,16250);
 const plan={purchaseId:invoice.id,expectedTotal:16250,operations:[{kind:'correct',itemId:row.id,patch:{unit:'كيس'}}]};
 const preview=await purchases.previewPurchaseBatch(store,plan);assert.equal(preview.total,16250);
 const edited=await purchases.updatePurchaseItemDetails(store,invoice.id,row.id,{unit:'كيس'},MANAGER);
 assert.equal(edited.total,16250);assert.equal(edited.items[0].unitCost,1015.625);assert.equal(edited.items[0].lineTotal,16250);
});

test('reconcile two stopped zero-result purchase batches without touching stock or allowing replay', async()=>{
 const store=freshStore();
 const p=await purchases.createPurchase(store,{supplierName:'Blocked fixture'},MANAGER);
 const source=await purchases.addPurchaseItem(store,p.id,{newProduct:{nameAr:'Temporary',subCategory:'home_goods',deferBarcode:true},quantity:16,costPrice:1172,retailPct:15},MANAGER,saveProduct);
 const target=await purchases.addPurchaseItem(store,p.id,{newProduct:{nameAr:'Original',subCategory:'home_goods',barcode:'6281008515121'},quantity:16,costPrice:1187,retailPct:15},MANAGER,saveProduct);
 const checkpoint={status:'review_required',purchaseId:p.id,totalOperations:1,results:[],currentOperation:1,startedAt:'2026-01-26T09:36:22.000Z',finishedAt:'2026-01-26T09:36:29.000Z'};
 const old='first-blocked-123456',second='second-blocked-123456';
 const firstOperation={kind:'add',item:{quantity:4,newProduct:{nameAr:'Missing'}}};
 const secondOperation={kind:'correct',itemId:source.item.id,patch:{barcode:'6281008515121',productName:'Corrected'}};
 await market.updatePosConfig(store,config=>{config.purchaseBatchApprovals={
  [old]:{...checkpoint,id:old,revision:'revision-one',totalOperations:185,error:'تعذر تأكيد تنفيذ العملية. تحقق من القائمة قبل إعادة أي طلب.'},
  [second]:{...checkpoint,id:second,revision:'revision-two',error:'هذا الباركود مسجّل لمنتج آخر: Original',firstOperation:secondOperation}
 };});
 tables.merchant_products.find(x=>x.id===source.product.id).updated_at='2026-01-01T00:00:00.000Z';
 const data={purchaseId:p.id,batches:[{batchId:old,revision:'revision-one',firstOperation},{batchId:second,revision:'revision-two',firstOperation:secondOperation}]};
 const original=JSON.stringify({products:tables.merchant_products,items:tables.kashier_purchase_items,purchases:tables.kashier_purchases});
 await assert.rejects(purchases.reconcilePurchaseBatches(store,data,WORKER),{status:403});
 const done=await purchases.reconcilePurchaseBatches(store,data,MANAGER);
 assert.equal(done.results.length,2);assert(done.results.every(x=>x.status==='reconciled'));
 assert.equal(JSON.stringify({products:tables.merchant_products,items:tables.kashier_purchase_items,purchases:tables.kashier_purchases}),original);
 assert.equal((await purchases.getPurchaseBatch(store,old)).status,'reconciled');
 assert.equal((await purchases.getPurchaseBatch(store,second)).resolution.verified,true);
 const replay=await purchases.applyPurchaseBatch(store,{batchId:old,revision:'revision-one',plan:{operations:[firstOperation]}},MANAGER,saveProduct,{directManager:true});
 assert.equal(replay.status,'reconciled');
 assert.equal((await purchases.reconcilePurchaseBatches(store,data,MANAGER)).results.length,2);
});

test('barcode-only direct purchase correction preserves stock, retail, wholesale and invoice total', async()=>{
 const store=freshStore(),invoice=await purchases.createPurchase(store,{supplierName:'Barcode verification'},MANAGER);
 const inserted=await purchases.addPurchaseItem(store,invoice.id,{newProduct:{nameAr:'Temporary item',subCategory:'home_goods',deferBarcode:true},quantity:16,costPrice:1172,retailPct:15,wholesalePct:10},MANAGER,saveProduct);
 const before=await market.getStoreProduct(store,inserted.product.id);
 const original=await purchases.getPurchase(store,invoice.id);
 const plan={purchaseId:invoice.id,expectedTotal:original.total,operations:[{kind:'correct',itemId:inserted.item.id,patch:{barcode:'2098765412349'}}]};
 const preview=await purchases.previewPurchaseBatch(store,plan);
 assert.equal(preview.rows[0].qty,16);assert.equal(preview.total,original.total);
 const request={batchId:'barcode-only-verify-123456',revision:preview.revision,plan};
 const result=await purchases.applyPurchaseBatch(store,request,MANAGER,saveProduct,{directManager:true});
 assert.equal(result.status,'completed');
 const after=await market.getStoreProduct(store,inserted.product.id);
 const receipt=await purchases.getPurchase(store,invoice.id);
 assert.equal(after.barcode,plan.operations[0].patch.barcode);
 assert.equal(receipt.items[0].barcode,after.barcode);
 assert.deepEqual([after.stockQuantity,after.price,after.wholesalePrice,after.costPrice],[before.stockQuantity,before.price,before.wholesalePrice,before.costPrice]);
 assert.equal(receipt.total,original.total);assert.equal(receipt.items.length,original.items.length);
 await purchases.applyPurchaseBatch(store,request,MANAGER,saveProduct,{directManager:true});
 assert.equal((await market.getStoreProduct(store,inserted.product.id)).stockQuantity,before.stockQuantity);
 assert.equal((await purchases.getPurchase(store,invoice.id)).items.length,original.items.length);
});
