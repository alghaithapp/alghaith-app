/** قسم «مواد غذائية» يعرض ماركت الغيث وحده. */
const test = require('node:test');
const assert = require('node:assert/strict');
const {
  isMarketProfile,
  onlyMarketStores,
  isGroceryMarketSection,
} = require('../supabase_repo/grocery_market');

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
