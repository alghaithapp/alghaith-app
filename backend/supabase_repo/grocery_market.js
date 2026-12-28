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

/** منتج «مواد غذائية» لمتجر غير ماركت الغيث — لا يظهر في الكتالوج والبحث. */
function isOtherGroceryProduct(row, marketPhones) {
  if (!isGroceryMarketSection(row?.sub_category ?? row?.subCategory)) return false;
  const phone = String(row?.phone || row?.merchant_phone || row?.merchantPhone || '').trim();
  return !marketPhones.has(phone);
}

function resetMarketPhonesCache() {
  cached = { at: 0, phones: null };
}

// ── واجهة «مواد غذائية»: أقسام وعروض ومخزون حي من الكاشير ─────────────────

/** أقصى رقم يُعرض فيه للزبون «باقي N». */
const LOW_STOCK_SHOWN_MAX = 10;

function plainObject(value) {
  return value && typeof value === 'object' && !Array.isArray(value) ? value : {};
}

/** فئات المتجر مرتبة: [{id, nameAr, department, sortOrder}] (department: food_items | home_goods). */
function readSections(raw) {
  const out = [];
  const seen = new Set();
  for (const item of Array.isArray(raw) ? raw : []) {
    const id = String(item?.id || '').trim();
    const nameAr = String(item?.name_ar || item?.nameAr || '').trim();
    if (!id || !nameAr || seen.has(id)) continue;
    seen.add(id);
    const order = Number(item?.sort_order ?? item?.sortOrder);
    const department = String(item?.department || '') === 'home_goods' ? 'home_goods' : 'food_items';
    out.push({ id, nameAr, department, sortOrder: Number.isFinite(order) ? order : out.length });
  }
  return out.sort((a, b) => a.sortOrder - b.sortOrder || a.nameAr.localeCompare(b.nameAr));
}

/** وقت التوصيل المحفوظ في pos_config.storefront (بالدقائق) أو null. */
function readDelivery(config) {
  const raw = plainObject(plainObject(config).storefront);
  const min = Number.parseInt(String(raw.deliveryMin ?? ''), 10);
  const max = Number.parseInt(String(raw.deliveryMax ?? ''), 10);
  if (!(min >= 1 && min <= 600)) return null;
  return { min, max: max >= min && max <= 600 ? max : min };
}

/**
 * يجهّز منتج الواجهة: سعر قبل الخصم ونسبته، والمخزون الصالح للبيع
 * (بعد طرح الكمية المنتهية الصلاحية)، و«باقي N»، و«نفد».
 * يعيد null للمنتج الذي انتهت صلاحية كل كميته، وللمنتج المباع بالوزن.
 */
function storefrontProduct(row, store, today) {
  const posConfig = require('./kashier_pos_config');
  const id = String(row?.id || '');
  // البيع بالوزن (ميزان الكاشير) لا يناسب الطلب بالقطعة من التطبيق.
  if (store?.scale?.byProduct?.[id]) return null;
  const price = Number(row?.price || 0);
  const out = { ...row };

  let listPrice = null;
  let discountPercent = 0;
  const offer = store?.offers?.[id];
  if (offer && !posConfig.offerEnded(offer, today) && Number(offer.basePrice) > price && price > 0) {
    listPrice = Number(offer.basePrice);
    discountPercent = Math.max(1, Math.round(((listPrice - price) * 100) / listPrice));
  }

  const rawStock = row?.stock_quantity ?? row?.stockQuantity;
  const stock = rawStock === null || rawStock === undefined || rawStock === '' ? null : Math.max(0, Number(rawStock) || 0);
  let expiredQty = 0;
  const batches = store?.expiry?.byProduct?.[id];
  if (batches?.length) {
    const info = posConfig.expiryInfo(batches, stock, store.expiry.warnDays, today);
    for (const b of info?.batches || []) if (b.daysLeft < 0) expiredQty += b.qty;
  }
  const sellable = stock === null ? null : Math.max(0, stock - expiredQty);
  if (expiredQty > 0 && sellable !== null && sellable <= 0) return null;

  const soldOut = row?.is_available === false || (sellable !== null && sellable <= 0);
  const alerts = store?.stockAlerts;
  const alertAt = Number(alerts?.byProduct?.[id] ?? alerts?.defaultAt ?? 5);
  const lowAt = Math.min(LOW_STOCK_SHOWN_MAX, Math.max(1, alertAt));
  const lowStock = !soldOut && sellable !== null && sellable <= lowAt;

  if (sellable !== null) {
    out.stock_quantity = sellable;
    out.stockQuantity = sellable;
  }
  out.storefront = {
    listPrice,
    discountPercent,
    stockLeft: sellable,
    lowStock,
    soldOut,
  };
  return out;
}

/**
 * يبني واجهة الماركت من الملف والمنتجات وإعدادات الكاشير:
 * المنتجات المتوفرة أولاً ثم النافدة، والمنتهية الصلاحية كلها مخفية.
 */
function buildStorefront({ profile, products, store, today, department = GROCERY_MARKET_SUB_CATEGORY }) {
  const items = [];
  for (const row of Array.isArray(products) ? products : []) {
    const item = storefrontProduct(row, store, today);
    if (item) items.push(item);
  }
  const available = items.filter((p) => !p.storefront.soldOut);
  const soldOut = items.filter((p) => p.storefront.soldOut);
  const config = plainObject(store?.config);
  const name = String(config.appName || store?.appName || profile?.store_name || profile?.storeName || '').trim();
  return {
    profile,
    department,
    sections: readSections(profile?.product_sections ?? profile?.productSections)
      .filter((s) => s.department === department)
      .map(({ id, nameAr, sortOrder }) => ({ id, nameAr, sortOrder })),
    products: [...available, ...soldOut],
    storefront: {
      name,
      logo: String(profile?.logo_image_url || profile?.logoImageUrl || ''),
      isOpen: profile?.is_open !== false && profile?.isOpen !== false,
      delivery: readDelivery(config),
    },
  };
}

/** ملف ماركت الغيث المعتمد (أول متجر كاشير يدير طلباته بنفسه). */
async function findMarketProfileRow() {
  const merchants = require('./merchants');
  const phones = await listMarketStorePhones();
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_profiles')
    .select('phone, pos_enabled, pos_config')
    .eq('pos_enabled', true);
  if (error) throw new Error(error.message);
  for (const row of data || []) {
    if (!isMarketProfile(row) || !phones.has(String(row.phone).trim())) continue;
    const profile = await merchants.getMerchantProfile(row.phone);
    if (profile) return profile;
  }
  return null;
}

const MARKET_DEPARTMENTS = new Set(['food_items', 'home_goods']);

function cleanMarketDepartment(raw) {
  const value = String(raw || '').trim();
  return MARKET_DEPARTMENTS.has(value) ? value : GROCERY_MARKET_SUB_CATEGORY;
}

/** هل يوجد صنف ظاهر للزبون مع صورة فعلية في واجهة القسم؟ */
function hasPicturedProduct(storefront) {
  return (storefront?.products || []).some(product =>
    [product.image_url, product.image].some(image => Boolean(String(image || '').trim()))
  );
}

/** واجهة قسم من أقسام هايبر ماركت الغيث (الغذائية أو المنزلية) في طلب واحد (null إن لم يوجد متجر). */
async function loadGroceryStorefront(rawDepartment) {
  const department = cleanMarketDepartment(rawDepartment);
  const merchants = require('./merchants');
  const market = require('./kashier_market');
  const { serializeMerchantProfileForClient } = require('../services/image_refs');
  const raw = await findMarketProfileRow();
  if (!raw) return null;
  if (merchants.isMerchantFrozen?.(raw)) return null;
  if (merchants.isMerchantApproved && !merchants.isMerchantApproved(raw)) return null;
  const [products, store] = await Promise.all([
    merchants.listStoreProductsForCustomer({
      merchantPhone: raw.phone,
      productCategory: 'product',
      subCategoryId: department,
      marketplaceCategory: 'product',
      ignoreOpen: true,
      includeSoldOut: true,
    }),
    market.getStore(raw.phone),
  ]);
  const withContacts = merchants.withMerchantCustomerContacts
    ? merchants.withMerchantCustomerContacts(raw)
    : raw;
  return buildStorefront({
    profile: serializeMerchantProfileForClient(withContacts),
    products,
    store,
    today: market.baghdadToday(),
    department,
  });
}

module.exports = {
  hasPicturedProduct,
  GROCERY_MARKET_SUB_CATEGORY,
  cleanMarketDepartment,
  isMarketProfile,
  listMarketStorePhones,
  onlyMarketStores,
  isGroceryMarketSection,
  isOtherGroceryProduct,
  resetMarketPhonesCache,
  readSections,
  readDelivery,
  storefrontProduct,
  buildStorefront,
  loadGroceryStorefront,
};
