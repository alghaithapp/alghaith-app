/**
 * إعلانات التسوق من الخارج — موافقة أدمن ثم ظهور 7 أيام (تواصل فقط).
 */

const {
  nowIso,
  phonesOverlap,
  resolvePhoneKey,
  getPhoneVariants,
  selectSingle,
  selectMany,
  hasColumn,
} = require('./common');
const { ensureAppUser } = require('./users');
const {
  normalizeProductImagePayload,
  serializeProductRowForClient,
} = require('../services/image_refs');
const {
  saveCustomerListingRecord,
  getCustomerListingById,
  listCustomerListingsByDomain,
  deleteCustomerListing,
  mergeListingRows,
  updateCustomerListingApproval,
  DOMAINS,
} = require('./customer_listings');

const CUSTOMER_GLOBAL_SHOPPING_LISTING_MODE = 'customer_global_shopping';
const GLOBAL_SHOPPING_SUB_CATEGORY = 'global_abroad';
const GLOBAL_SHOPPING_LIVE_DAYS = 7;

function isCustomerGlobalShoppingRow(row) {
  if (!row) return false;
  const category = String(row.category || row.service_id || '').trim();
  if (category !== 'global_shopping') return false;
  return (
    String(row.listing_mode || row.listingMode || '').trim() ===
    CUSTOMER_GLOBAL_SHOPPING_LISTING_MODE
  );
}

function globalShoppingLiveUntilIso(fromDate = new Date()) {
  const base = fromDate instanceof Date ? fromDate : new Date(fromDate);
  const ms = Number.isNaN(base.getTime()) ? Date.now() : base.getTime();
  return new Date(ms + GLOBAL_SHOPPING_LIVE_DAYS * 24 * 60 * 60 * 1000).toISOString();
}

function globalShoppingListingContentChanged(existing, data) {
  if (!existing) return true;
  const fields = [
    ['name_ar', 'nameAr'],
    ['name_en', 'nameEn'],
    ['description_ar', 'descriptionAr'],
    ['description_en', 'descriptionEn'],
    ['price', 'price'],
    ['image', 'image'],
    ['image_url', 'imageUrl'],
  ];
  for (const [snake, camel] of fields) {
    const next = data[snake] ?? data[camel];
    if (next === undefined) continue;
    const prev = existing[snake] ?? existing[camel];
    if (String(next ?? '').trim() !== String(prev ?? '').trim()) return true;
  }
  return false;
}

async function saveCustomerGlobalShoppingListing(phone, data = {}) {
  const phoneKey = await resolvePhoneKey(phone);
  const appUser = await ensureAppUser(phoneKey, data);

  const nameAr = String(data.name_ar ?? data.nameAr ?? '').trim();
  if (!nameAr) {
    throw new Error('أدخل عنوان الإعلان.');
  }

  const productId =
    data.id && String(data.id).trim().length > 0
      ? String(data.id).trim()
      : String(Date.now());

  let existing = null;
  if (productId) {
    const fromNew = await getCustomerListingById(productId);
    existing = fromNew
      ? { ...fromNew, phone: fromNew.owner_phone || fromNew.phone }
      : await selectSingle('merchant_products', 'id', productId);
  }
  if (existing) {
    if (!phonesOverlap(existing.phone || existing.owner_phone, phoneKey)) {
      throw new Error('Unauthorized global shopping listing update.');
    }
    if (
      String(existing.category || '').trim() &&
      String(existing.category || '').trim() !== 'global_shopping'
    ) {
      throw new Error('Not a global shopping listing.');
    }
  }

  const description = String(
    data.description_ar ??
      data.descriptionAr ??
      data.description_en ??
      data.descriptionEn ??
      '',
  ).trim();
  const priceRaw = data.price;
  const price = Number.parseInt(String(priceRaw ?? '0').replace(/,/g, ''), 10);
  const resolvedPrice = Number.isFinite(price) && price >= 0 ? price : 0;

  const publisherName = String(
    data.publisher_name ??
      data.publisherName ??
      data.display_name ??
      data.displayName ??
      '',
  ).trim();

  const contactPhone = String(
    data.contact_phone ?? data.contactPhone ?? phoneKey,
  )
    .trim()
    .replace(/\s+/g, '');
  const resolvedContact = contactPhone || phoneKey;

  const payload = {
    id: productId,
    phone: phoneKey,
    updated_at: nowIso(),
    category: 'global_shopping',
    name_ar: nameAr,
    name_en: String(data.name_en ?? data.nameEn ?? nameAr).trim() || nameAr,
    description_ar: description,
    description_en: description,
    price: resolvedPrice,
    is_available: true,
  };

  if (await hasColumn('merchant_products', 'merchant_user_id')) {
    payload.merchant_user_id = appUser?.id || null;
  }
  if (await hasColumn('merchant_products', 'service_id')) {
    payload.service_id = 'global_shopping';
  }
  if (await hasColumn('merchant_products', 'sub_category')) {
    payload.sub_category = GLOBAL_SHOPPING_SUB_CATEGORY;
  }
  if (await hasColumn('merchant_products', 'listing_mode')) {
    payload.listing_mode = CUSTOMER_GLOBAL_SHOPPING_LISTING_MODE;
  }
  if (await hasColumn('merchant_products', 'action_label_en')) {
    payload.action_label_en = resolvedContact;
  }
  if (await hasColumn('merchant_products', 'action_label_ar') && publisherName) {
    payload.action_label_ar = publisherName;
  }

  Object.assign(payload, normalizeProductImagePayload(data));
  if (existing && !String(payload.image || '').trim()) {
    payload.image = existing.image ?? existing.image_url ?? '';
  }

  if (await hasColumn('merchant_products', 'available_until')) {
    if (!existing || globalShoppingListingContentChanged(existing, data)) {
      payload.available_until = null;
    }
  }

  if (await hasColumn('merchant_products', 'is_approved')) {
    const contentChanged = globalShoppingListingContentChanged(existing, data);
    if (!existing || contentChanged) {
      payload.is_approved = false;
      if (await hasColumn('merchant_products', 'approval_status')) {
        payload.approval_status = 'pending';
      }
      if (await hasColumn('merchant_products', 'rejection_message_ar')) {
        payload.rejection_message_ar = null;
      }
      if (await hasColumn('merchant_products', 'rejected_at')) {
        payload.rejected_at = null;
      }
    }
  }

  if (!existing) {
    payload.created_at = nowIso();
  }

  const listingPayload = {
    ...payload,
    service_id: 'global_shopping',
    sub_category: GLOBAL_SHOPPING_SUB_CATEGORY,
    listing_mode: CUSTOMER_GLOBAL_SHOPPING_LISTING_MODE,
    action_label_en: resolvedContact,
    action_label_ar: publisherName || null,
    merchant_user_id: appUser?.id || null,
    available_until: payload.available_until ?? null,
  };

  const saved = await saveCustomerListingRecord(listingPayload, {
    domain: DOMAINS.global_shopping,
    ownerPhone: phoneKey,
    legacyId: productId,
  });
  if (!saved) throw new Error('Failed to save global shopping listing.');

  try {
    const { invalidateCachePrefix } = require('../lib/response_cache');
    await invalidateCachePrefix('marketplace:catalog-products:');
  } catch (_) {}

  return serializeProductRowForClient(saved);
}

async function listMyCustomerGlobalShoppingListings(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const variants = getPhoneVariants(phoneKey);
  const fromNew = await listCustomerListingsByDomain(DOMAINS.global_shopping, {
    ownerPhone: phoneKey,
    limit: 200,
  });
  const fromOld = await selectMany(
    'merchant_products',
    [
      { method: 'in', column: 'phone', value: variants },
      { method: 'eq', column: 'category', value: 'global_shopping' },
    ],
    { column: 'updated_at', ascending: false },
    200,
  );

  const nowMs = Date.now();
  return mergeListingRows(fromNew, fromOld || [])
    .filter((row) => isCustomerGlobalShoppingRow(row))
    .map((row) => {
      const serialized = serializeProductRowForClient(row);
      const untilRaw = row.available_until ?? row.availableUntil;
      let daysLeft = null;
      if (untilRaw) {
        const untilMs = new Date(untilRaw).getTime();
        if (!Number.isNaN(untilMs)) {
          daysLeft = Math.ceil((untilMs - nowMs) / (24 * 60 * 60 * 1000));
        }
      }
      return {
        ...serialized,
        listing_source: 'customer',
        days_left: daysLeft,
        contact_phone:
          String(row.action_label_en || '').trim() ||
          String(row.phone || row.owner_phone || '').trim(),
      };
    });
}

async function deleteCustomerGlobalShoppingListing(phone, listingId) {
  await deleteCustomerListing(listingId, phone);
  return { success: true, archivedLegacy: true };
}

async function applyGlobalShoppingApprovalWindow(existing, patch) {
  if (!existing || !patch) return patch;
  if (!isCustomerGlobalShoppingRow(existing)) return patch;
  patch.available_until = globalShoppingLiveUntilIso(new Date());
  await updateCustomerListingApproval(existing.id, {
    available_until: patch.available_until,
  });
  return patch;
}

module.exports = {
  CUSTOMER_GLOBAL_SHOPPING_LISTING_MODE,
  GLOBAL_SHOPPING_SUB_CATEGORY,
  GLOBAL_SHOPPING_LIVE_DAYS,
  isCustomerGlobalShoppingRow,
  globalShoppingLiveUntilIso,
  saveCustomerGlobalShoppingListing,
  listMyCustomerGlobalShoppingListings,
  deleteCustomerGlobalShoppingListing,
  applyGlobalShoppingApprovalWindow,
};
