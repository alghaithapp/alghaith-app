/**
 * قسم «مواد غذائية» في التسوق مخصص لماركت الغيث وحده: متجر برنامج الكاشير الذي
 * يدير طلباته بنفسه (pos_enabled + pos_config.selfManagedOrders). باقي متاجر
 * المواد الغذائية لا تظهر في هذا القسم.
 */
const { assertSupabaseAdmin, getPhoneVariants } = require('./common');

const GROCERY_MARKET_SUB_CATEGORY = 'food_items';
const CACHE_MS = 60_000;

let cached = { at: 0, phones: null };

function isMarketProfile(row) {
  if (!row || row.pos_enabled !== true) return false;
  const config = row.pos_config && typeof row.pos_config === 'object' ? row.pos_config : {};
  return config.selfManagedOrders === true;
}

/** كل صيغ أرقام متاجر الماركت (لمطابقة الرقم أياً كانت صيغته في القائمة). */
async function listMarketStorePhones() {
  if (cached.phones && Date.now() - cached.at < CACHE_MS) return cached.phones;
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_profiles')
    .select('phone, pos_enabled, pos_config')
    .eq('pos_enabled', true);
  if (error) throw new Error(error.message);
  const phones = new Set();
  for (const row of data || []) {
    if (!isMarketProfile(row)) continue;
    for (const variant of getPhoneVariants(row.phone)) {
      if (variant) phones.add(String(variant).trim());
    }
  }
  cached = { at: Date.now(), phones };
  return phones;
}

function storePhone(store) {
  return String(
    store?.phone || store?.merchantPhone || store?.profile?.phone || store?.profile?.Phone || ''
  ).trim();
}

/** يبقي متاجر الماركت فقط. */
function onlyMarketStores(stores, marketPhones) {
  if (!Array.isArray(stores)) return [];
  return stores.filter((store) => marketPhones.has(storePhone(store)));
}

function isGroceryMarketSection(subCategoryId) {
  return String(subCategoryId || '').trim() === GROCERY_MARKET_SUB_CATEGORY;
}

function resetMarketPhonesCache() {
  cached = { at: 0, phones: null };
}

module.exports = {
  GROCERY_MARKET_SUB_CATEGORY,
  isMarketProfile,
  listMarketStorePhones,
  onlyMarketStores,
  isGroceryMarketSection,
  resetMarketPhonesCache,
};
