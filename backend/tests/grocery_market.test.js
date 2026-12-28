/** قسم «مواد غذائية» يعرض ماركت الغيث وحده. */
const test = require('node:test');
const assert = require('node:assert/strict');
const {
  isMarketProfile,
  onlyMarketStores,
  isGroceryMarketSection,
  hasPicturedProduct,
} = require('../supabase_repo/grocery_market');

test('market visibility requires a pictured storefront product', () => {
  assert.equal(hasPicturedProduct(null), false);
  assert.equal(hasPicturedProduct({ products: [] }), false);
  assert.equal(hasPicturedProduct({ products: [{ image: '', image_url: ' ' }] }), false);
  assert.equal(hasPicturedProduct({ products: [{ image: 'https://example.com/item.png', image_url: ' ' }] }), true);
  assert.equal(hasPicturedProduct({ products: [{ image_url: 'https://example.com/item.png' }] }), true);
});

test('market store = POS store that manages its own orders', () => {
  assert.equal(isMarketProfile({ pos_enabled: true, pos_config: { selfManagedOrders: true } }), true);
  assert.equal(isMarketProfile({ pos_enabled: true, pos_config: { grocery: {} } }), false);
  assert.equal(isMarketProfile({ pos_enabled: false, pos_config: { selfManagedOrders: true } }), false);
  assert.equal(isMarketProfile({ pos_enabled: true, pos_config: null }), false);
});

test('only the food items section is reserved for the market', () => {
  assert.equal(isGroceryMarketSection('food_items'), true);
  assert.equal(isGroceryMarketSection(' food_items '), true);
  assert.equal(isGroceryMarketSection('home_goods'), false);
  assert.equal(isGroceryMarketSection(''), false);
});

test('other grocery stores are filtered out, whatever the phone field', () => {
  const market = new Set(['+9647700000001', '07700000001']);
  const stores = [
    { phone: '+9647700000001', storeName: 'الغيث' },
    { profile: { phone: '+9647711111111' }, storeName: 'متجر آخر' },
    { merchantPhone: '07700000001' },
    { storeName: 'بلا رقم' },
  ];
  const kept = onlyMarketStores(stores, market);
  assert.equal(kept.length, 2);
  assert.deepEqual(kept.map((s) => s.storeName || 'm'), ['الغيث', 'm']);
  assert.deepEqual(onlyMarketStores(null, market), []);
});

// ── واجهة «مواد غذائية» ──
const { buildStorefront, readSections, readDelivery } = require('../supabase_repo/grocery_market');

const TODAY = '2026-12-04';
const baseStore = {
  stockAlerts: { defaultAt: 5, byProduct: {} },
  expiry: { warnDays: 10, byProduct: {} },
  offers: {},
  config: { appName: 'ماركت الغيث', storefront: { deliveryMin: 30, deliveryMax: 45 } },
};

test('sections are read in order and invalid ones dropped', () => {
  const sections = readSections([
    { id: 'b', nameAr: 'ألبان', sortOrder: 1 },
    { id: 'a', name_ar: 'خضار', sort_order: 0 },
    { id: '', nameAr: 'بلا معرّف' },
    { id: 'a', nameAr: 'مكرر' },
  ]);
  assert.deepEqual(sections.map((s) => s.id), ['a', 'b']);
  assert.equal(readSections(null).length, 0);
});

test('each market department shows only its own sections', () => {
  const profile = {
    product_sections: [
      { id: 'a', nameAr: 'ألبان', sortOrder: 0 },
      { id: 'b', nameAr: 'منظفات', sortOrder: 1, department: 'home_goods' },
      { id: 'c', nameAr: 'معلبات', sortOrder: 2, department: 'food_items' },
    ],
  };
  const food = buildStorefront({ profile, products: [], store: baseStore, today: TODAY });
  assert.equal(food.department, 'food_items');
  assert.deepEqual(food.sections.map((s) => s.id), ['a', 'c']);
  const home = buildStorefront({ profile, products: [], store: baseStore, today: TODAY, department: 'home_goods' });
  assert.deepEqual(home.sections.map((s) => s.id), ['b']);
  assert.equal(readSections(profile.product_sections)[0].department, 'food_items');
});

test('delivery time comes from pos_config.storefront', () => {
  assert.deepEqual(readDelivery({ storefront: { deliveryMin: 30, deliveryMax: 45 } }), { min: 30, max: 45 });
  assert.deepEqual(readDelivery({ storefront: { deliveryMin: 20, deliveryMax: 5 } }), { min: 20, max: 20 });
  assert.equal(readDelivery({}), null);
});

test('offers show the old price and percent; ended offers do not', () => {
  const store = {
    ...baseStore,
    offers: {
      1: { kind: 'percent', value: 20, basePrice: 5000, endsOn: null },
      2: { kind: 'amount', value: 500, basePrice: 2000, endsOn: '2026-12-01' },
    },
  };
  const out = buildStorefront({
    profile: { is_open: true },
    products: [
      { id: '1', price: 4000, stock_quantity: 50 },
      { id: '2', price: 1500, stock_quantity: 50 },
    ],
    store,
    today: TODAY,
  });
  const [a, b] = out.products;
  assert.equal(a.storefront.listPrice, 5000);
  assert.equal(a.storefront.discountPercent, 20);
  assert.equal(b.storefront.listPrice, null);
  assert.equal(out.storefront.name, 'ماركت الغيث');
  assert.deepEqual(out.storefront.delivery, { min: 30, max: 45 });
});

test('low stock, sold out last, expired quantity removed or hidden', () => {
  const store = {
    ...baseStore,
    expiry: {
      warnDays: 10,
      byProduct: {
        // كل الكمية منتهية → يختفي.
        3: [{ on: '2026-11-30', qty: 4 }],
        // 6 منتهية من 9 → يبقى 3 صالحة.
        4: [{ on: '2026-11-30', qty: 6 }, { on: '2027-03-01', qty: 3 }],
      },
    },
  };
  const out = buildStorefront({
    profile: { is_open: false },
    products: [
      { id: '1', price: 1000, stock_quantity: 0 },
      { id: '2', price: 1000, stock_quantity: 4 },
      { id: '3', price: 1000, stock_quantity: 4 },
      { id: '4', price: 1000, stock_quantity: 9 },
      { id: '5', price: 1000, stock_quantity: null },
    ],
    store,
    today: TODAY,
  });
  assert.deepEqual(out.products.map((p) => p.id), ['2', '4', '5', '1']);
  const byId = Object.fromEntries(out.products.map((p) => [p.id, p]));
  assert.equal(byId[2].storefront.lowStock, true);
  assert.equal(byId[2].storefront.stockLeft, 4);
  assert.equal(byId[4].storefront.stockLeft, 3);
  assert.equal(byId[4].stock_quantity, 3);
  assert.equal(byId[5].storefront.stockLeft, null);
  assert.equal(byId[5].storefront.lowStock, false);
  assert.equal(byId[1].storefront.soldOut, true);
  assert.equal(out.storefront.isOpen, false);
});

test('other stores food items are hidden from the catalog, market ones stay', () => {
  const { isOtherGroceryProduct } = require('../supabase_repo/grocery_market');
  const market = new Set(['+9647700000001']);
  assert.equal(isOtherGroceryProduct({ sub_category: 'food_items', phone: '+9647711111111' }, market), true);
  assert.equal(isOtherGroceryProduct({ sub_category: 'food_items', phone: '+9647700000001' }, market), false);
  assert.equal(isOtherGroceryProduct({ sub_category: 'home_goods', phone: '+9647711111111' }, market), false);
  assert.equal(isOtherGroceryProduct({ category: 'restaurant', phone: '+9647711111111' }, market), false);
});

test('products sold by weight are hidden from the app storefront', () => {
  const store = { ...baseStore, scale: { byProduct: { kg1: '00012' } } };
  const products = [
    { id: 'kg1', name_ar: 'طماطم', price: 1500, stock_quantity: 5000 },
    { id: 'u1', name_ar: 'خبز', price: 500, stock_quantity: 10 },
  ];
  const view = buildStorefront({ profile: {}, products, store, today: TODAY });
  assert.deepEqual(view.products.map((p) => p.id), ['u1']);
});
