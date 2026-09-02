/**
 * نشر/تحديث مطعم (أو كوفي/مرطبات) من حساب الزبون — قسم «مطاعم ومرطبات».
 *
 * يحفظ عبر نفس مسار التجار (merchant_profiles + merchant_service_profiles
 * بغرض restaurant) بحيث تظهر المنشأة في قائمة المطاعم الحالية وتعمل
 * كمتجر كامل (منيو/سلة/طلبات/توصيل) بعد موافقة الإدارة.
 *
 * القاعدة الذهبية: لا يُحذف restaurant من service_ids، ولا تُمس المنتجات،
 * ولا يُعاد تعيين موافقة حساب مطعم موجود عند تعديل بياناته.
 */

const {
  resolvePhoneKey,
  normalizeObject,
} = require('./common');
const { ensureAppUser } = require('./users');
const {
  getMerchantProfile,
  saveMerchantProfile,
} = require('./merchants');
const {
  getMerchantServiceProfile,
} = require('./merchant_service_profiles');
const { normalizeMerchantImageField } = require('../services/image_refs');

const RESTAURANT_SERVICE_ID = 'restaurant';

// أنواع المنشآت المقبولة — المرطبات أُدمجت في كوفيات.
const ALLOWED_VENUES = new Set(['مطاعم', 'كوفيات']);
const RESTAURANT_CUISINES = new Set(['مشويات', 'وجبات سريعة']);

function normalizeVenue(raw) {
  const value = String(raw ?? '').trim();
  if (value === 'مطاعم') return 'مطاعم';
  if (value === 'كوفيات' || value === 'مرطبات') return 'كوفيات';
  return '';
}

function restaurantContentChanged(existing, data) {
  if (!existing) return true;
  const fields = [
    ['store_name', 'storeName'],
    ['description', 'description'],
    ['address', 'address'],
    ['restaurant_category', 'restaurantCategory'],
    ['service_sub_category', 'serviceSubCategory'],
    ['whatsapp', 'whatsapp'],
    ['open_time', 'openTime'],
    ['close_time', 'closeTime'],
    ['cover_image_url', 'coverImageUrl'],
    ['logo_image_url', 'logoImageUrl'],
    ['latitude', 'latitude'],
    ['longitude', 'longitude'],
  ];
  for (const [snake, camel] of fields) {
    const next = data[camel] ?? data[snake];
    if (next === undefined) continue;
    const prev = existing[snake] ?? existing[camel];
    if (String(next ?? '').trim() !== String(prev ?? '').trim()) return true;
  }
  return false;
}

/** يحوّل وصف الملف (من merchant_profiles أو merchant_service_profiles) لشكل موحّد. */
function serializeCustomerRestaurant(profile, serviceRow = {}) {
  const source = normalizeObject(serviceRow) || normalizeObject(profile) || {};
  const storeName = String(
    source.store_name || source.storeName || profile?.store_name || '',
  ).trim();
  return {
    phone: String(source.phone || profile?.phone || '').trim(),
    store_name: storeName,
    storeName,
    description: String(
      source.description || source.description_ar || profile?.description || '',
    ).trim(),
    restaurant_category:
      String(
        source.restaurant_category ||
          source.restaurantCategory ||
          profile?.restaurant_category ||
          '',
      ).trim() || 'مطاعم',
    restaurantCategory:
      String(
        source.restaurant_category ||
          source.restaurantCategory ||
          profile?.restaurant_category ||
          '',
      ).trim() || 'مطاعم',
    service_sub_category: String(
      source.service_sub_category ||
        source.serviceSubCategory ||
        profile?.service_sub_category ||
        '',
    ).trim(),
    address: String(source.address || profile?.address || '').trim(),
    latitude: Number(source.latitude ?? profile?.latitude ?? 0) || null,
    longitude: Number(source.longitude ?? profile?.longitude ?? 0) || null,
    whatsapp: String(source.whatsapp || profile?.whatsapp || '').trim(),
    open_time: String(source.open_time || source.openTime || profile?.open_time || '').trim(),
    close_time: String(source.close_time || source.closeTime || profile?.close_time || '').trim(),
    cover_image_url:
      String(
        source.cover_image_url ||
          source.coverImageUrl ||
          profile?.cover_image_url ||
          '',
      ).trim() || null,
    logo_image_url:
      String(
        source.logo_image_url ||
          source.logoImageUrl ||
          profile?.logo_image_url ||
          '',
      ).trim() || null,
    profile_image_base64:
      String(
        source.profile_image_base64 ||
          source.profileImageBase64 ||
          profile?.profile_image_base64 ||
          '',
      ).trim() || null,
    is_open: source.is_open !== false,
    is_approved: Boolean(source.is_approved ?? profile?.is_approved),
    approval_status:
      String(
        source.approval_status ||
          source.approvalStatus ||
          profile?.approval_status ||
          'pending',
      ).trim() || 'pending',
    is_frozen: Boolean(source.is_frozen ?? profile?.is_frozen),
  };
}

async function saveCustomerRestaurant(phone, data = {}) {
  const phoneKey = await resolvePhoneKey(phone);
  await ensureAppUser(phoneKey, data);

  const name = String(
    data.name ?? data.store_name ?? data.storeName ?? '',
  ).trim();
  if (!name) throw new Error('أدخل اسم المطعم أو المنشأة.');

  const venue = normalizeVenue(data.restaurantCategory ?? data.restaurant_category);
  if (!venue) {
    throw new Error('اختر نوع المنشأة (مطاعم أو كوفيات).');
  }

  let cuisine = String(
    data.restaurantCuisine ??
      data.restaurant_cuisine ??
      data.serviceSubCategory ??
      data.service_sub_category ??
      '',
  ).trim();
  if (venue === 'مطاعم') {
    if (cuisine && !RESTAURANT_CUISINES.has(cuisine)) {
      throw new Error('اختر تخصص المطبخ (مشويات أو وجبات سريعة).');
    }
  } else {
    cuisine = '';
  }

  const address = String(data.address ?? '').trim();
  if (!address) throw new Error('أدخل عنوان المنشأة.');

  const existingProfile = (await getMerchantProfile(phoneKey)) || {};
  const existingServiceRow =
    (await getMerchantServiceProfile(phoneKey, RESTAURANT_SERVICE_ID, '')) || {};
  const existing = {
    ...existingProfile,
    ...existingServiceRow,
  };

  const coverRaw = String(
    data.coverImageBase64 ??
      data.cover_image_base64 ??
      data.coverImageUrl ??
      data.cover_image_url ??
      '',
  ).trim();
  const logoRaw = String(
    data.logoImageBase64 ??
      data.logo_image_base64 ??
      data.logoImageUrl ??
      data.logo_image_url ??
      '',
  ).trim();
  const coverRef = normalizeMerchantImageField(coverRaw);
  const logoRef = normalizeMerchantImageField(logoRaw);

  // منع كسر موافقة حساب مطعم موجود: عند التعديل نحافظ على حالة الموافقة
  // الحالية، ولا نعيد ضبط الحسابات المعتمدة إلى pending.
  //
  // ملاحظة معمارية: قائمة المطاعم (listMerchantStoresByService) تعرض أي
  // متجر restaurant معتمد + له منتجات معتمدة؛ «restaurant» ليست ضمن
  // خدمات موافقة الحساب (ACCOUNT_APPROVAL_SERVICES) فلا تُفرض موافقة
  // حساب عليها — الظهور في القائمة يحدث عند توفر منتج معتمد (موافقة منتجات).

  const description = String(
    data.description ?? existing.description ?? '',
  ).trim();

  const payload = {
    store_name: name,
    storeName: name,
    name,
    description,
    primary_service_id: RESTAURANT_SERVICE_ID,
    primaryServiceId: RESTAURANT_SERVICE_ID,
    active_service_id: RESTAURANT_SERVICE_ID,
    activeServiceId: RESTAURANT_SERVICE_ID,
    restaurant_category: venue,
    restaurantCategory: venue,
    restaurant_cuisine: cuisine || null,
    restaurantCuisine: cuisine || null,
    service_sub_category: cuisine || null,
    serviceSubCategory: cuisine || null,
    address,
    latitude: data.latitude ?? data.lat ?? existing.latitude ?? null,
    longitude: data.longitude ?? data.lng ?? existing.longitude ?? null,
    whatsapp: String(data.whatsapp ?? phoneKey).trim(),
    open_time: String(data.openTime ?? data.open_time ?? existing.open_time ?? '').trim(),
    close_time: String(data.closeTime ?? data.close_time ?? existing.close_time ?? '').trim(),
    is_open: data.isOpen ?? data.is_open ?? true,
    allowCustomerRestaurant: true,
  };

  if (coverRef.url) payload.cover_image_url = coverRef.url;
  if (logoRef.url) payload.logo_image_url = logoRef.url;

  const serviceIdsRaw = Array.isArray(existing.service_ids)
    ? existing.service_ids.map((id) => String(id).trim()).filter(Boolean)
    : [];
  const currentIds = serviceIdsRaw.length > 0
    ? serviceIdsRaw
    : [String(existing.primary_service_id || '').trim()].filter(Boolean);
  const nextServiceIds = currentIds.includes(RESTAURANT_SERVICE_ID)
    ? currentIds
    : [...currentIds, RESTAURANT_SERVICE_ID];
  payload.service_ids = nextServiceIds;
  payload.serviceIds = nextServiceIds;

  const saved = await saveMerchantProfile(phoneKey, payload);

  const { invalidateCache, invalidateCachePrefix } = require('../lib/response_cache');
  try {
    await Promise.all([
      invalidateCachePrefix('marketplace:shopping-stores:'),
      invalidateCachePrefix('marketplace:restaurant-stores:'),
      invalidateCache('marketplace:stats'),
    ]);
  } catch (_) {
    // ignore
  }

  const freshProfile = (await getMerchantProfile(phoneKey)) || saved || {};
  const freshServiceRow =
    (await getMerchantServiceProfile(phoneKey, RESTAURANT_SERVICE_ID, '')) || {};
  return serializeCustomerRestaurant(freshProfile, freshServiceRow);
}

async function getMyCustomerRestaurant(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const profile = (await getMerchantProfile(phoneKey)) || {};
  const serviceRow =
    (await getMerchantServiceProfile(phoneKey, RESTAURANT_SERVICE_ID, '')) || {};

  const serviceIds = Array.isArray(profile.service_ids)
    ? profile.service_ids.map(String)
    : [];
  const hasRestaurant =
    serviceIds.includes(RESTAURANT_SERVICE_ID) ||
    String(profile.primary_service_id || '').trim() === RESTAURANT_SERVICE_ID;

  if (!hasRestaurant || !profile) {
    return null;
  }
  return serializeCustomerRestaurant(profile, serviceRow);
}

module.exports = {
  RESTAURANT_SERVICE_ID,
  ALLOWED_VENUES,
  RESTAURANT_CUISINES,
  normalizeVenue,
  saveCustomerRestaurant,
  getMyCustomerRestaurant,
  serializeCustomerRestaurant,
};
