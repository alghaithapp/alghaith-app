/**
 * نشر/تحديث صيدلية من حساب الزبون — مستقل عن حساب التاجر.
 *
 * يحفظ في customer_pharmacy_profiles (+ مرآة اختيارية لـ merchant_profiles
 * حتى تظهر في قائمة الصحة والجمال / موافقات الإدارة الحالية).
 */

const {
  resolvePhoneKey,
  normalizeObject,
  nowIso,
  selectSingle,
  selectMany,
  saveRow,
} = require('./common');
const { ensureAppUser } = require('./users');
const { normalizeMerchantImageField } = require('../services/image_refs');

const BEAUTY_SERVICE_ID = 'beauty';
const PHARMACY_SUB = 'صيدلية';
const MIRROR =
  String(process.env.CUSTOMER_PHARMACIES_MIRROR_MERCHANT || '1').trim() !== '0';

function pharmacyIdForPhone(phone) {
  return `pharmacy::${String(phone || '').trim()}`;
}

function serializeCustomerPharmacy(profile = {}) {
  const source = normalizeObject(profile) || {};
  const storeName = String(
    source.store_name || source.storeName || '',
  ).trim();
  return {
    phone: String(source.owner_phone || source.phone || '').trim(),
    id: source.id || null,
    store_name: storeName,
    storeName,
    description: String(source.description || '').trim(),
    address: String(source.address || '').trim(),
    whatsapp: String(source.whatsapp || '').trim(),
    clinic_phone: String(
      source.clinic_phone || source.clinicPhone || '',
    ).trim(),
    clinicPhone: String(
      source.clinic_phone || source.clinicPhone || '',
    ).trim(),
    open_time: String(source.open_time || source.openTime || '').trim(),
    close_time: String(source.close_time || source.closeTime || '').trim(),
    cover_image_url:
      String(source.cover_image_url || source.coverImageUrl || '').trim() ||
      null,
    logo_image_url:
      String(source.logo_image_url || source.logoImageUrl || '').trim() || null,
    profile_image_base64:
      String(
        source.profile_image_base64 || source.profileImageBase64 || '',
      ).trim() || null,
    is_open: source.is_open !== false,
    is_approved: Boolean(source.is_approved),
    approval_status:
      String(source.approval_status || 'pending').trim() || 'pending',
    is_frozen: Boolean(source.is_frozen),
    latitude: source.latitude ?? null,
    longitude: source.longitude ?? null,
    service_sub_category: PHARMACY_SUB,
    serviceSubCategory: PHARMACY_SUB,
    primary_service_id: BEAUTY_SERVICE_ID,
    service_ids: [BEAUTY_SERVICE_ID],
  };
}

async function getCustomerPharmacyProfile(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const id = pharmacyIdForPhone(phoneKey);
  try {
    const byId = await selectSingle('customer_pharmacy_profiles', 'id', id);
    if (byId) return byId;
    const byPhone = await selectMany(
      'customer_pharmacy_profiles',
      [{ method: 'eq', column: 'owner_phone', value: phoneKey }],
      null,
      1,
    );
    return byPhone[0] || null;
  } catch (error) {
    if (/relation|does not exist|42P01/i.test(String(error?.message || ''))) {
      return null;
    }
    throw error;
  }
}

async function upsertCustomerPharmacyProfile(phoneKey, payload) {
  const id = pharmacyIdForPhone(phoneKey);
  const row = {
    id,
    owner_phone: phoneKey,
    store_name: payload.store_name,
    description: payload.description || '',
    address: payload.address || '',
    whatsapp: payload.whatsapp || phoneKey,
    clinic_phone: payload.clinic_phone || payload.whatsapp || phoneKey,
    open_time: payload.open_time || '',
    close_time: payload.close_time || '',
    latitude: payload.latitude ?? null,
    longitude: payload.longitude ?? null,
    cover_image_url: payload.cover_image_url || null,
    logo_image_url: payload.logo_image_url || null,
    profile_image_base64: payload.profile_image_base64 || null,
    is_open: payload.is_open !== false,
    is_approved: Boolean(payload.is_approved),
    approval_status: payload.approval_status || 'pending',
    is_frozen: Boolean(payload.is_frozen),
    legacy_phone: phoneKey,
    migrated_from: 'merchant_profiles',
    updated_at: nowIso(),
    created_at: payload.created_at || nowIso(),
  };
  const saved = await saveRow('customer_pharmacy_profiles', row, 'id');
  return saved || row;
}

function isLegacyPharmacyProfile(profile = {}) {
  const primary = String(profile.primary_service_id || '').trim();
  const sub = String(profile.service_sub_category || '').trim();
  const ids = Array.isArray(profile.service_ids)
    ? profile.service_ids.map((id) => String(id).trim())
    : [];
  if (primary === 'pharmacy' || ids.includes('pharmacy')) return true;
  return primary === BEAUTY_SERVICE_ID && sub === PHARMACY_SUB;
}

async function saveCustomerPharmacy(phone, data = {}) {
  const phoneKey = await resolvePhoneKey(phone);
  await ensureAppUser(phoneKey, data);

  const name = String(
    data.name ?? data.store_name ?? data.storeName ?? '',
  ).trim();
  if (!name) throw new Error('أدخل اسم الصيدلية.');

  const address = String(data.address ?? '').trim();
  if (!address) throw new Error('أدخل عنوان الصيدلية.');

  const existing = (await getCustomerPharmacyProfile(phoneKey)) || {};

  let legacy = {};
  if (!existing.id) {
    try {
      const { getMerchantProfile } = require('./merchants');
      const profile = (await getMerchantProfile(phoneKey)) || {};
      if (isLegacyPharmacyProfile(profile)) {
        legacy = profile;
      }
    } catch (_) {}
  }

  const base = existing.id ? existing : legacy;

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
      data.profileImageBase64 ??
      data.profile_image_base64 ??
      '',
  ).trim();
  const coverRef = normalizeMerchantImageField(coverRaw);
  const logoRef = normalizeMerchantImageField(logoRaw);

  const description = String(
    data.description ?? base.description ?? '',
  ).trim();

  const wasApproved =
    base.is_approved === true ||
    String(base.approval_status || '').trim() === 'approved';

  const whatsapp = String(data.whatsapp ?? phoneKey).trim();
  const clinicPhone = String(
    data.clinicPhone ?? data.clinic_phone ?? whatsapp,
  ).trim();

  const payload = {
    store_name: name,
    description,
    address,
    whatsapp,
    clinic_phone: clinicPhone,
    open_time: String(
      data.openTime ?? data.open_time ?? base.open_time ?? '',
    ).trim(),
    close_time: String(
      data.closeTime ?? data.close_time ?? base.close_time ?? '',
    ).trim(),
    latitude: data.latitude ?? data.lat ?? base.latitude ?? null,
    longitude: data.longitude ?? data.lng ?? base.longitude ?? null,
    is_open: data.isOpen ?? data.is_open ?? true,
    is_approved: wasApproved ? true : false,
    approval_status: wasApproved ? 'approved' : 'pending',
    is_frozen: Boolean(base.is_frozen),
    created_at: base.created_at || nowIso(),
  };

  if (coverRef.url) payload.cover_image_url = coverRef.url;
  else if (base.cover_image_url) payload.cover_image_url = base.cover_image_url;
  if (logoRef.url) payload.logo_image_url = logoRef.url;
  else if (base.logo_image_url) payload.logo_image_url = base.logo_image_url;
  else if (base.profile_image_base64) {
    payload.profile_image_base64 = base.profile_image_base64;
  }

  let saved;
  try {
    saved = await upsertCustomerPharmacyProfile(phoneKey, payload);
  } catch (error) {
    if (/relation|does not exist|42P01/i.test(String(error?.message || ''))) {
      throw new Error(
        'جدول صيدليات الزبون غير مفعّل بعد. طبّق ترحيل supabase/20260903_customer_pharmacy_profiles.sql',
      );
    }
    throw error;
  }

  if (MIRROR) {
    try {
      const { saveMerchantProfile, getMerchantProfile } = require('./merchants');
      const existingProfile = (await getMerchantProfile(phoneKey)) || {};
      const serviceIdsRaw = Array.isArray(existingProfile.service_ids)
        ? existingProfile.service_ids
            .map((id) => String(id).trim())
            .filter(Boolean)
        : [];
      const nextServiceIds = serviceIdsRaw.includes(BEAUTY_SERVICE_ID)
        ? serviceIdsRaw
        : [...serviceIdsRaw, BEAUTY_SERVICE_ID];
      await saveMerchantProfile(phoneKey, {
        store_name: name,
        description,
        address,
        service_sub_category: PHARMACY_SUB,
        whatsapp,
        clinic_phone: clinicPhone,
        open_time: payload.open_time,
        close_time: payload.close_time,
        latitude: payload.latitude,
        longitude: payload.longitude,
        cover_image_url: payload.cover_image_url,
        logo_image_url: payload.logo_image_url,
        is_open: payload.is_open,
        service_ids: nextServiceIds,
        allowCustomerPharmacy: true,
        ...(existingProfile.primary_service_id
          ? {}
          : {
              primary_service_id: BEAUTY_SERVICE_ID,
              active_service_id: BEAUTY_SERVICE_ID,
            }),
      });
    } catch (error) {
      console.warn('pharmacy merchant mirror skipped:', error?.message || error);
    }
  }

  try {
    const { invalidateCache, invalidateCachePrefix } = require('../lib/response_cache');
    await Promise.all([
      invalidateCachePrefix('marketplace:service-stores:'),
      invalidateCachePrefix('marketplace:shopping-stores:'),
      invalidateCache('marketplace:stats'),
    ]);
  } catch (_) {}

  return serializeCustomerPharmacy(saved);
}

async function getMyCustomerPharmacy(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const row = await getCustomerPharmacyProfile(phoneKey);
  if (row) return serializeCustomerPharmacy(row);

  try {
    const { getMerchantProfile } = require('./merchants');
    const profile = (await getMerchantProfile(phoneKey)) || {};
    if (!isLegacyPharmacyProfile(profile)) return null;
    return serializeCustomerPharmacy({ ...profile, owner_phone: phoneKey });
  } catch (_) {
    return null;
  }
}

async function listCustomerPharmacyStores({ compact = false } = {}) {
  try {
    const rows = await selectMany(
      'customer_pharmacy_profiles',
      [
        { method: 'eq', column: 'is_open', value: true },
        { method: 'eq', column: 'is_frozen', value: false },
      ],
      { column: 'updated_at', ascending: false },
      2000,
    );
    return (rows || [])
      .filter((row) => {
        // الظهور العام بعد الموافقة فقط (مرآة التاجر تُفلتر أيضاً).
        return (
          row.is_approved === true ||
          String(row.approval_status || '').trim() === 'approved'
        );
      })
      .map((row) => {
        const serialized = serializeCustomerPharmacy(row);
        const profile = {
          phone: serialized.phone,
          store_name: serialized.store_name,
          storeName: serialized.storeName,
          description: serialized.description,
          address: serialized.address,
          whatsapp: serialized.whatsapp,
          clinic_phone: serialized.clinic_phone,
          open_time: serialized.open_time,
          close_time: serialized.close_time,
          cover_image_url: serialized.cover_image_url,
          logo_image_url: serialized.logo_image_url,
          profile_image_base64: serialized.profile_image_base64,
          is_open: serialized.is_open,
          is_approved: serialized.is_approved,
          approval_status: serialized.approval_status,
          is_frozen: serialized.is_frozen,
          latitude: serialized.latitude,
          longitude: serialized.longitude,
          primary_service_id: BEAUTY_SERVICE_ID,
          service_ids: [BEAUTY_SERVICE_ID],
          service_sub_category: PHARMACY_SUB,
          serviceSubCategory: PHARMACY_SUB,
          source: 'customer_pharmacy',
        };
        return {
          profile,
          products: [],
          productCount: 0,
          hasRestaurantProducts: false,
          compact: Boolean(compact),
          source: 'customer_pharmacy',
          phone: serialized.phone,
          storeName: serialized.storeName,
          isOpen: serialized.is_open,
          coverImageUrl: serialized.cover_image_url,
          logoImageUrl: serialized.logo_image_url,
          address: serialized.address,
          latitude: serialized.latitude,
          longitude: serialized.longitude,
        };
      });
  } catch (error) {
    if (/relation|does not exist|42P01/i.test(String(error?.message || ''))) {
      return [];
    }
    throw error;
  }
}

module.exports = {
  BEAUTY_SERVICE_ID,
  PHARMACY_SUB,
  serializeCustomerPharmacy,
  saveCustomerPharmacy,
  getMyCustomerPharmacy,
  listCustomerPharmacyStores,
  getCustomerPharmacyProfile,
};
