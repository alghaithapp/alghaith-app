'use strict';
const test = require('node:test');
const assert = require('node:assert');
const express = require('express');

// مستودعات وهمية — نختبر ربط المسارات والصلاحيات فقط.
const STORE = '+9647700000027';
let orders;
const orderOpts = [];
const ordersRepo = require('../supabase_repo/orders');
ordersRepo.getMerchantIncomingOrders = async (_phone, opts) => {
  orderOpts.push(opts);
  return orders.map((o) => ({ ...o, order_payload: { ...o.order_payload } }));
};
ordersRepo.updateIncomingOrderStatus = async (_phone, id, updates, opts) => {
  orderOpts.push(opts);
  const row = orders.find((o) => o.id === id);
  await new Promise((r) => setTimeout(r, 5));
  row.status_key = updates.statusKey;
  row.order_payload = { ...row.order_payload, ...updates };
  return { ...row };
};
const merchantsRepo = require('../supabase_repo/merchants');
merchantsRepo.getMerchantProducts = async () => [{ id: 'p1', name_ar: 'رز', price: 2000, stock_quantity: 5 }];
merchantsRepo.decrementStockForPosSale = async () => ({ skipped: false, updates: [] });

const market = require('../supabase_repo/kashier_market');
const sales = [];
Object.assign(market, {
  getStore: async () => ({ phone: STORE, posEnabled: true, selfManaged: true, storeName: 'الغيث' }),
  requirePosStore: async () => ({
    phone: STORE,
    posEnabled: true,
    selfManaged: true,
    storeName: 'الغيث',
    stockAlerts: { defaultAt: 5, byProduct: {} },
    expiry: { warnDays: 10, byProduct: {} },
  }),
  saveStockAlerts: async (_p, { defaultAt, expiryWarnDays }) => ({
    defaultAt: Number(defaultAt ?? 5),
    byProduct: {},
    expiryWarnDays: Number(expiryWarnDays ?? 10),
  }),
  setExpiryBatches: async (_p, id, batches) => ({ id, batches }),
  setOffer: async (_p, id, body) => ({ id, offer: body }),
  endOffer: async (_p, id) => ({ id }),
  listNotices: async (_p, staff) => ({ items: [], who: staff ? staff.staffId : 'manager' }),
  markNoticesSeen: async () => ({ seenAt: 'now' }),
  assertStaffTokenValid: async ({ staffId }) => {
    if (staffId === 'gone') throw new market.KashierError('انتهت جلسة الموظف. سجّل الدخول مجدداً.', 401);
  },
  listStaff: async () => [
    { id: 'a', displayName: 'علي', isActive: true },
    { id: 's', displayName: 'سارة', isActive: true },
  ],
  createStaff: async (_p, body) => ({ id: 'n', ...body }),
  listStoreProducts: async () => [{ id: 'p1', nameAr: 'رز', price: 2000, stockQuantity: 5, barcode: '111' }],
  listStoreProductsByIds: async () => [{ id: 'p1', nameAr: 'رز', price: 2000, stockQuantity: 5, barcode: '111' }],
  createProduct: async (_p, body) => ({ id: 'new', ...body }),
  receiveStock: async (_p, id, qty) => ({ product: { id }, added: Number(qty) }),
  updateProduct: async (_p, id, body) => ({ id, ...body }),
  recordSale: async (_p, staff, body, products) => {
    const { total } = market.priceSale(body.items, products);
    const sale = { id: 'x', total, staffId: staff?.staffId || null, items: [] };
    sales.push(sale);
    return { sale, duplicate: false };
  },
});
const router = require('../routes/kashier');

const app = express();
app.use(express.json());
app.use((req, _res, next) => {
  req.authPhone = STORE;
  const who = req.headers['x-who'];
  req.kashierStaff = who === 'manager'
    ? null
    : {
        staffId: who,
        displayName: who === 'a' ? 'علي' : who === 'k' ? 'كريم' : 'سارة',
        role: who === 'k' ? 'stock' : 'cashier',
        department: 'both',
        iat: 1,
      };
  next();
});
app.use('/kashier', router);

let base;
let server;
test.before(async () => {
  server = app.listen(0, '127.0.0.1');
  await new Promise((r) => server.once('listening', r));
  base = `http://127.0.0.1:${server.address().port}`;
});
test.after(() => server.close());

async function call(who, method, path, body) {
  const res = await fetch(base + path, {
    method,
    headers: { 'content-type': 'application/json', 'x-who': who },
    body: body ? JSON.stringify(body) : undefined,
  });
  return { status: res.status, body: await res.json() };
}

test.beforeEach(() => {
  orders = [
    { id: 'o1', status_key: 'pending', order_payload: { statusKey: 'pending', price: 9000 } },
    { id: 'o2', status_key: 'pending', order_payload: { statusKey: 'pending', price: 3000 } },
  ];
  orderOpts.length = 0;
});

test('قبول متزامن: علي يأخذ الطلب وسارة ترفض بـ409 ولا تراه', async () => {
  const [a, s] = await Promise.all([
    call('a', 'PUT', '/kashier/orders/o1/status', { statusKey: 'accepted' }),
    call('s', 'PUT', '/kashier/orders/o1/status', { statusKey: 'accepted' }),
  ]);
  assert.equal(a.status, 200);
  assert.equal(a.body.handledBy.name, 'علي');
  assert.equal(a.body.payload, undefined);
  assert.equal(s.status, 409);
  assert.match(s.body.message, /علي/);
  assert.ok(orderOpts.every((o) => o.selfManaged === true));

  const saraList = await call('s', 'GET', '/kashier/orders');
  assert.deepEqual(saraList.body.map((o) => o.id), ['o2']);
  const aliList = await call('a', 'GET', '/kashier/orders');
  assert.deepEqual(aliList.body.map((o) => o.id).sort(), ['o1', 'o2']);

  assert.equal((await call('s', 'PUT', '/kashier/orders/o1/status', { statusKey: 'delivering' })).status, 403);
  assert.equal((await call('a', 'PUT', '/kashier/orders/o1/status', { statusKey: 'delivering' })).status, 200);
  assert.equal((await call('a', 'PUT', '/kashier/orders/o1/status', { statusKey: 'completed' })).status, 400);
});

test('المدير يرى كل الطلبات وينقل طلباً قبل تجهيزه فقط', async () => {
  await call('a', 'PUT', '/kashier/orders/o1/status', { statusKey: 'accepted' });
  const list = await call('manager', 'GET', '/kashier/orders');
  assert.equal(list.body.length, 2);
  const moved = await call('manager', 'POST', '/kashier/orders/o1/assign', { staffId: 's' });
  assert.equal(moved.status, 200);
  assert.equal(moved.body.handledBy.name, 'سارة');
  assert.equal((await call('a', 'POST', '/kashier/orders/o1/assign', { staffId: 'a' })).status, 403);
  assert.equal((await call('manager', 'POST', '/kashier/orders/o2/assign', { staffId: 'zzz' })).status, 400);
  await call('s', 'PUT', '/kashier/orders/o1/status', { statusKey: 'delivering' });
  assert.equal((await call('manager', 'POST', '/kashier/orders/o1/assign', { staffId: 'a' })).status, 409);
});

test('الموظف لا يدير الموظفين ولا المنتجات، والمدير يستطيع', async () => {
  assert.equal((await call('a', 'GET', '/kashier/staff')).status, 403);
  assert.equal((await call('a', 'POST', '/kashier/staff', { username: 'x' })).status, 403);
  assert.equal((await call('a', 'PUT', '/kashier/products/p1', { price: 1 })).status, 403);
  assert.equal((await call('manager', 'GET', '/kashier/staff')).body.length, 2);
  assert.equal((await call('manager', 'POST', '/kashier/staff', { username: 'new' })).status, 200);
  const me = await call('a', 'GET', '/kashier/me');
  assert.equal(me.body.role, 'cashier');
  assert.equal((await call('manager', 'GET', '/kashier/me')).body.role, 'manager');
});

test('إتلاف المنتجات وسجل الإتلاف للمدير فقط', async () => {
  const originalRecord = market.recordDamage;
  const originalList = market.listDamage;
  try {
    market.recordDamage = async (phone, productId, body, actor) => ({ phone, productId, ...body, actor: actor.role });
    market.listDamage = async (phone, query) => ({ phone, from: query.from, records: [] });
    const body = { id: 'damage-123', quantity: 2, reason: 'كسر أثناء النقل' };
    for (const who of ['a', 'k']) {
      assert.equal((await call(who, 'POST', '/kashier/products/p1/damage', body)).status, 403);
      assert.equal((await call(who, 'GET', '/kashier/damage')).status, 403);
    }
    const saved = await call('manager', 'POST', '/kashier/products/p1/damage', body);
    assert.equal(saved.status, 200);
    assert.deepEqual(saved.body, { phone: STORE, productId: 'p1', ...body, actor: 'manager' });
    const report = await call('manager', 'GET', '/kashier/damage?from=2026-12-20');
    assert.equal(report.status, 200);
    assert.equal(report.body.from, '2026-12-20');
  } finally {
    market.recordDamage = originalRecord;
    market.listDamage = originalList;
  }
});

test('البيع يُحسب بسعر المتجر ويُنسب للموظف، والموظف الموقوف يُرفض', async () => {
  const sale = await call('a', 'POST', '/kashier/sales', { items: [{ productId: 'p1', quantity: 2, unitPrice: 1 }], total: 2 });
  assert.equal(sale.status, 200);
  assert.equal(sale.body.total, 4000);
  assert.equal(sale.body.staffId, 'a');
  assert.equal((await call('gone', 'GET', '/kashier/orders')).status, 401);
});

test('موظف الإدخال يدخل المنتجات فقط، والكاشير لا يدخلها', async () => {
  assert.equal((await call('k', 'GET', '/kashier/me')).body.role, 'stock');
  assert.equal((await call('k', 'GET', '/kashier/products')).body[0].barcode, '111');
  assert.equal((await call('k', 'POST', '/kashier/products', { nameAr: 'شاي' })).status, 200);
  assert.equal((await call('k', 'POST', '/kashier/products/p1/receive', { quantity: 5 })).body.added, 5);
  assert.equal((await call('k', 'PUT', '/kashier/products/p1', { price: 3000 })).status, 200);
  for (const [method, path] of [
    ['GET', '/kashier/orders'],
    ['POST', '/kashier/sales'],
    ['GET', '/kashier/reports'],
    ['POST', '/kashier/shift/open'],
    ['GET', '/kashier/staff'],
    ['PUT', '/kashier/orders/o1/status'],
  ]) {
    assert.equal((await call('k', method, path, method === 'GET' ? undefined : {})).status, 403, `${method} ${path}`);
  }
  assert.equal((await call('a', 'POST', '/kashier/products', { nameAr: 'شاي' })).status, 403);
  assert.equal((await call('a', 'POST', '/kashier/products/p1/receive', { quantity: 5 })).status, 403);
  assert.equal((await call('manager', 'POST', '/kashier/products', { nameAr: 'شاي' })).status, 200);
  assert.equal((await call('manager', 'POST', '/kashier/products/p1/receive', { quantity: 2 })).status, 200);
  // حد تنبيه المخزون: يراه الجميع، ويغيّره المدير وموظف الإدخال فقط.
  assert.equal((await call('a', 'GET', '/kashier/stock-alerts')).body.defaultAt, 5);
  assert.equal((await call('k', 'PUT', '/kashier/stock-alerts', { defaultAt: 8 })).body.defaultAt, 8);
  assert.equal((await call('manager', 'PUT', '/kashier/stock-alerts', { defaultAt: 4 })).status, 200);
  assert.equal((await call('a', 'GET', '/kashier/stock-alerts')).body.expiryWarnDays, 10);
  assert.equal((await call('manager', 'PUT', '/kashier/stock-alerts', { expiryWarnDays: 7 })).body.expiryWarnDays, 7);
});

test('حذف المنتج للمدير فقط', async () => {
  const purchases = require('../supabase_repo/kashier_purchases');
  const original = purchases.deleteProduct;
  const deleted = [];
  purchases.deleteProduct = async (_p, id, actor) => (deleted.push([id, actor.role]), { deleted: true, id });
  try {
    assert.equal((await call('a', 'DELETE', '/kashier/products/p1')).status, 403);
    assert.equal((await call('k', 'DELETE', '/kashier/products/p1')).status, 403);
    assert.equal((await call('manager', 'DELETE', '/kashier/products/p1')).body.deleted, true);
    assert.deepEqual(deleted, [['p1', 'manager']]);
  } finally {
    purchases.deleteProduct = original;
  }
});

test('الصلاحية للمدير وموظف الإدخال، والعروض للمدير فقط، والإشعارات للجميع', async () => {
  const batches = [{ on: '2027-01-01', qty: 3 }];
  assert.equal((await call('k', 'PUT', '/kashier/products/p1/expiry', { batches })).status, 200);
  assert.equal((await call('manager', 'PUT', '/kashier/products/p1/expiry', { batches })).status, 200);
  assert.equal((await call('a', 'PUT', '/kashier/products/p1/expiry', { batches })).status, 403);
  const offer = { kind: 'percent', value: 10 };
  assert.equal((await call('manager', 'POST', '/kashier/products/p1/offer', offer)).body.offer.value, 10);
  assert.equal((await call('manager', 'DELETE', '/kashier/products/p1/offer')).status, 200);
  for (const who of ['a', 'k']) {
    assert.equal((await call(who, 'POST', '/kashier/products/p1/offer', offer)).status, 403, who);
    assert.equal((await call(who, 'DELETE', '/kashier/products/p1/offer')).status, 403, who);
  }
  for (const who of ['manager', 'a', 'k']) {
    assert.equal((await call(who, 'GET', '/kashier/notices')).body.who, who);
    assert.equal((await call(who, 'POST', '/kashier/notices/seen', {})).status, 200, who);
  }
  assert.equal((await call('a', 'PUT', '/kashier/stock-alerts', { defaultAt: 1 })).status, 403);
});


test('cashier daily sales ignores requested staff and date and rejects other roles', async () => {
  const original = market.listSales;
  const calls = [];
  market.listSales = async (phone, options) => {
    calls.push({ phone, options });
    return [{ id: 'own-sale', staffId: options.staffId }];
  };
  try {
    const result = await call('a', 'GET', '/kashier/sales/today?staffId=s&from=2020-01-01');
    assert.equal(result.status, 200);
    assert.deepEqual(result.body, [{ id: 'own-sale', staffId: 'a' }]);
    assert.deepEqual(calls, [{ phone: STORE, options: { staffId: 'a', all: true } }]);
    assert.equal((await call('k', 'GET', '/kashier/sales/today')).status, 403);
    assert.equal((await call('manager', 'GET', '/kashier/sales/today')).status, 403);
  } finally {
    market.listSales = original;
  }
});


test('cashier history and earlier invoice detail remain scoped to authenticated employee', async()=>{
  const originals={listSales:market.listSales,getSale:market.getSale,getOpenStaffShift:market.getOpenStaffShift};
  market.listSales=async(phone,options)=>[{id:'older-sale',staffId:options.staffId,day:options.from}];
  market.getSale=async(phone,id)=>({id,staffId:'a',createdAt:new Date(Date.now()-60000).toISOString(),items:[],partnersTotal:0});
  market.getOpenStaffShift=async()=>({opened_at:new Date(Date.now()-3600000).toISOString()});
  try{
    const date=market.baghdadToday();
    const history=await call('a','GET',`/kashier/sales/history?date=${date}&staffId=s`);
    assert.equal(history.status,200);assert.equal(history.body[0].staffId,'a');assert.equal(history.body[0].day,date);
    assert.equal((await call('a','GET','/kashier/sales/older-sale/correction')).status,200);
    assert.equal((await call('s','GET','/kashier/sales/older-sale/correction')).status,403);
    market.getOpenStaffShift=async()=>({opened_at:new Date().toISOString()});
    assert.equal((await call('a','GET','/kashier/sales/older-sale/correction')).status,409);
  }finally{Object.assign(market,originals);}
});
