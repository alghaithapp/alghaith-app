/**
 * متاجر «التسوق من الخارج».
 *
 * - المتجر: ملف واحد لكل زبون، يُنشأ دون موافقة الإدارة.
 * - المنتجات: كل منتج يُراجع من الإدارة قبل ظهوره.
 * - البيع والتواصل عبر واتساب/الهاتف فقط؛ لا سلة ولا طلبات ولا مندب.
 *
 * جميع العمليات تتم عبر service role، والتطبيق لا يتصل بقاعدة البيانات مباشرة.
 */

const {
  createCipheriv,
  createDecipheriv,
  createHash,
  randomBytes,
  randomInt,
  randomUUID,
  timingSafeEqual,
} = require('crypto');

const {
  nowIso,
  phonesOverlap,
  resolvePhoneKey,
  selectSingle,
  selectMany,
  saveRow,
  updateRow,
  deleteRow,
  parseOptionalBoolean,
} = require('./common');
const { ensureAppUser, assertAdminAccess } = require('./users');
const {
  normalizeProductImagePayload,
  serializeProductRowForClient,
} = require('../services/image_refs');

const CUSTOMER_GLOBAL_STORE_TABLE = 'customer_global_stores';
const CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE = 'customer_global_store_products';
const CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE =
  'customer_global_store_phone_verifications';
const CATEGORY = 'global_shopping';
const SUB_CATEGORY = 'global_abroad';
const PHONE_VERIFICATION_TTL_MS = 15 * 60 * 1000;
const PHONE_VERIFICATION_MAX_ATTEMPTS = 5;
const PHONE_VERIFICATION_CODE_LENGTH = 6;

function verificationEncryptionKey() {
  const secret = String(
    process.env.GLOBAL_STORE_VERIFICATION_SECRET || process.env.SESSION_SECRET || ''
  ).trim();
  // SESSION_SECRET موجود في الإنتاج. fallback مفيد للتطوير فقط.
  return createHash('sha256')
    .update(secret || 'alghaith-local-global-store-verification')
    .digest();
}

function encryptVerificationCode(code) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', verificationEncryptionKey(), iv);
  const encrypted = Buffer.concat([cipher.update(String(code), 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return [iv, tag, encrypted].map((part) => part.toString('base64url')).join('.');
}

function decryptVerificationCode(value) {
  try {
    const [ivRaw, tagRaw, encryptedRaw] = String(value || '').split('.');
    if (!ivRaw || !tagRaw || !encryptedRaw) return '';
    const decipher = createDecipheriv(
      'aes-256-gcm',
      verificationEncryptionKey(),
      Buffer.from(ivRaw, 'base64url')
    );
    decipher.setAuthTag(Buffer.from(tagRaw, 'base64url'));
    return Buffer.concat([
      decipher.update(Buffer.from(encryptedRaw, 'base64url')),
      decipher.final(),
    ]).toString('utf8');
  } catch (_) {
    return '';
  }
}

function generateVerificationCode() {
  const max = 10 ** PHONE_VERIFICATION_CODE_LENGTH;
  return String(randomInt(0, max)).padStart(PHONE_VERIFICATION_CODE_LENGTH, '0');
}

function codesMatch(expected, actual) {
  const left = Buffer.from(String(expected || ''), 'utf8');
  const right = Buffer.from(String(actual || ''), 'utf8');
  return left.length === right.length && timingSafeEqual(left, right);
}

function isPhoneVerified(store) {
  return store?.phone_verification_status === 'verified' || Boolean(store?.phone_verified_at);
}

function readStorePhone(data = {}, key, fallback) {
  return String(data[key] ?? fallback ?? '').trim().replace(/\s+/g, '');
}

function normalizeStoreImages(data = {}) {
  const cover = String(
    data.cover_image_url ?? data.coverImageUrl ?? data.cover_image ?? data.coverImage ?? ''
  ).trim();
  const logo = String(
    data.logo_image_url ?? data.logoImageUrl ?? data.logo_image ?? data.logoImage ?? ''
  ).trim();
  return {
    cover_image_url: cover,
    logo_image_url: logo,
  };
}

function serializeGlobalStoreForClient(row) {
  if (!row) return null;
  return {
    ...row,
    id: row.id,
    ownerPhone: row.owner_phone,
    storeName: row.store_name,
    storeNameEn: row.store_name_en,
    descriptionEn: row.description_en,
    coverImageUrl: row.cover_image_url,
    logoImageUrl: row.logo_image_url,
    profileImageBase64: row.profile_image_base64,
    isOpen: row.is_open,
    isFrozen: row.is_frozen,
    isVerified: row.is_verified,
    phoneVerificationStatus: row.phone_verification_status || 'pending',
    phoneVerifiedAt: row.phone_verified_at,
    productCount: Number(row.product_count ?? row.productCount ?? 0),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function productContentChanged(existing, data = {}) {
  if (!existing) return true;
  const fields = [
    ['name_ar', 'nameAr'],
    ['name_en', 'nameEn'],
    ['description_ar', 'descriptionAr'],
    ['description_en', 'descriptionEn'],
    ['price', 'price'],
    ['image', 'image'],
    ['image_url', 'imageUrl'],
    ['image_base64', 'imageBase64'],
  ];
  return fields.some(([snake, camel]) => {
    const next = data[snake] ?? data[camel];
    if (next === undefined) return false;
    return String(next ?? '').trim() !== String(existing[snake] ?? '').trim();
  });
}

function attachStoreToProduct(row, store) {
  if (!row) return null;
  const contactPhone = String(store?.whatsapp || store?.phone || '').trim();
  return {
    ...serializeProductRowForClient(row),
    storeId: row.store_id,
    ownerPhone: row.owner_phone,
    isApproved: row.is_approved,
    approvalStatus: row.approval_status,
    rejectionMessageAr: row.rejection_message_ar,
    // استخدم snake_case ليتوافق مع محوّل ListItem الموجود في التطبيق.
    merchant_phone: store?.phone || store?.owner_phone || '',
    merchant_store_name: store?.store_name || '',
    merchant_address: store?.address || '',
    merchant_whatsapp: contactPhone,
    merchant_customer_whatsapp: contactPhone,
    merchant_show_phone_to_customers: true,
    merchant_show_whatsapp_to_customers: true,
    merchant_is_open: store?.is_open !== false,
    merchant_is_frozen: store?.is_frozen === true,
    merchant_phone_key: store?.owner_phone || '',
  };
}

async function getStoreOrThrow(
  storeId,
  { allowFrozen = false, requireVerified = false } = {}
) {
  const id = String(storeId || '').trim();
  if (!id) throw new Error('معرف المتجر مطلوب.');
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'id', id);
  if (
    !store ||
    (!allowFrozen && store.is_frozen === true) ||
    (requireVerified && !isPhoneVerified(store))
  ) {
    throw new Error('المتجر غير متاح.');
  }
  return store;
}

async function getStoresByIds(storeIds) {
  const ids = [...new Set((storeIds || []).map((id) => String(id || '').trim()).filter(Boolean))];
  if (ids.length === 0) return new Map();

  const stores = [];
  for (let index = 0; index < ids.length; index += 50) {
    const chunk = ids.slice(index, index + 50);
    const rows = await selectMany(
      CUSTOMER_GLOBAL_STORE_TABLE,
      [{ method: 'in', column: 'id', value: chunk }],
      null,
      chunk.length
    );
    stores.push(...rows);
  }
  return new Map(stores.map((store) => [store.id, store]));
}

async function saveCustomerGlobalStore(phone, data = {}) {
  const ownerPhone = await resolvePhoneKey(phone);
  await ensureAppUser(ownerPhone, data);

  const storeName = String(data.store_name ?? data.storeName ?? '').trim();
  if (!storeName) throw new Error('أدخل اسم المتجر.');

  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'owner_phone', ownerPhone);
  if (store?.is_frozen === true) {
    throw new Error('متجرك موقوف حالياً. تواصل مع الدعم.');
  }

  const images = normalizeStoreImages(data);
  const contactPhone = readStorePhone(data, 'phone', ownerPhone);
  const whatsapp = readStorePhone(data, 'whatsapp', contactPhone || ownerPhone);
  if (!whatsapp) throw new Error('أدخل رقم واتساب للتواصل.');

  const contactChanged =
    !store ||
    String(store.whatsapp || '').replace(/\s+/g, '') !== whatsapp ||
    String(store.phone || '').replace(/\s+/g, '') !== contactPhone;
  const payload = {
    id: store?.id || `global-store-${randomUUID()}`,
    owner_phone: ownerPhone,
    store_name: storeName,
    store_name_en: String(data.store_name_en ?? data.storeNameEn ?? '').trim(),
    description: String(data.description ?? '').trim(),
    description_en: String(data.description_en ?? data.descriptionEn ?? '').trim(),
    address: String(data.address ?? '').trim(),
    whatsapp,
    phone: contactPhone || ownerPhone,
    phone_verification_status: contactChanged
      ? 'pending'
      : store?.phone_verification_status || 'pending',
    phone_verified_at: contactChanged ? null : store?.phone_verified_at || null,
    ...images,
    latitude: data.latitude == null || data.latitude === ''
      ? null
      : Number(data.latitude),
    longitude: data.longitude == null || data.longitude === ''
      ? null
      : Number(data.longitude),
    is_open: parseOptionalBoolean(data.is_open ?? data.isOpen) ?? true,
    is_frozen: false,
    is_verified: store?.is_verified === true,
    updated_at: nowIso(),
    ...(store ? {} : { created_at: nowIso() }),
  };

  const saved = store
    ? await updateRow(CUSTOMER_GLOBAL_STORE_TABLE, 'id', store.id, payload)
    : await saveRow(CUSTOMER_GLOBAL_STORE_TABLE, payload, 'id');
  return serializeGlobalStoreForClient(saved);
}

async function getCustomerGlobalStore(phone) {
  const ownerPhone = await resolvePhoneKey(phone);
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'owner_phone', ownerPhone);
  if (!store) return null;
  const products = await selectMany(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    [
      { method: 'eq', column: 'store_id', value: store.id },
      { method: 'eq', column: 'is_approved', value: true },
      { method: 'eq', column: 'is_available', value: true },
    ]
  );
  return serializeGlobalStoreForClient({
    ...store,
    product_count: products.length,
  });
}

async function getCustomerGlobalStoreById(storeId) {
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'id', String(storeId || '').trim());
  if (!store || store.is_frozen === true || !isPhoneVerified(store)) return null;
  return serializeGlobalStoreForClient(store);
}

async function listCustomerGlobalStores(options = {}) {
  const limit = Math.min(Math.max(Number(options.limit) || 60, 1), 100);
  const offset = Math.max(Number(options.offset) || 0, 0);
  const stores = await selectMany(
    CUSTOMER_GLOBAL_STORE_TABLE,
    [
      { method: 'eq', column: 'is_frozen', value: false },
      { method: 'eq', column: 'phone_verification_status', value: 'verified' },
    ],
    { column: 'created_at', ascending: false },
    limit,
    offset
  );
  if (stores.length === 0) return [];

  const products = await selectMany(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    [
      { method: 'in', column: 'store_id', value: stores.map((store) => store.id) },
      { method: 'eq', column: 'is_approved', value: true },
      { method: 'eq', column: 'is_available', value: true },
    ],
    null,
    stores.length * 200
  );
  const counts = products.reduce((result, product) => {
    result[product.store_id] = (result[product.store_id] || 0) + 1;
    return result;
  }, {});
  return stores.map((store) =>
    serializeGlobalStoreForClient({ ...store, product_count: counts[store.id] || 0 })
  );
}

async function saveCustomerGlobalStoreProduct(phone, data = {}) {
  const ownerPhone = await resolvePhoneKey(phone);
  await ensureAppUser(ownerPhone, data);

  const store = await getStoreOrThrow(data.store_id ?? data.storeId, { allowFrozen: true });
  if (!phonesOverlap(store.owner_phone, ownerPhone)) {
    throw new Error('غير مصرح بإضافة منتجات لهذا المتجر.');
  }
  if (store.is_frozen === true) {
    throw new Error('متجرك موقوف حالياً. تواصل مع الدعم.');
  }
  if (!isPhoneVerified(store)) {
    throw new Error('يجب توثيق رقم المتجر قبل إضافة المنتجات.');
  }

  const nameAr = String(data.name_ar ?? data.nameAr ?? '').trim();
  if (!nameAr) throw new Error('أدخل اسم المنتج.');

  const productId = String(data.id ?? '').trim();
  const existing = productId
    ? await selectSingle(CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE, 'id', productId)
    : null;
  if (existing && !phonesOverlap(existing.owner_phone, ownerPhone)) {
    throw new Error('غير مصرح بتعديل هذا المنتج.');
  }
  if (existing && existing.store_id !== store.id) {
    throw new Error('المنتج لا ينتمي إلى هذا المتجر.');
  }

  const rawPrice = String(data.price ?? '0').replace(/,/g, '').trim();
  const price = Number.parseInt(rawPrice || '0', 10);
  if (!Number.isFinite(price) || price < 0) {
    throw new Error('أدخل سعراً صحيحاً.');
  }

  const contentChanged = !existing || productContentChanged(existing, data);
  const payload = {
    id: existing?.id || `global-product-${randomUUID()}`,
    store_id: store.id,
    owner_phone: ownerPhone,
    name_ar: nameAr,
    name_en: String(data.name_en ?? data.nameEn ?? '').trim(),
    description_ar: String(data.description_ar ?? data.descriptionAr ?? '').trim(),
    description_en: String(data.description_en ?? data.descriptionEn ?? '').trim(),
    price,
    category: CATEGORY,
    sub_category: SUB_CATEGORY,
    is_available: parseOptionalBoolean(data.is_available ?? data.isAvailable) ?? true,
    stock_quantity: data.stock_quantity ?? data.stockQuantity ?? null,
    ...normalizeProductImagePayload(data),
    ...(contentChanged
      ? {
          is_approved: false,
          approval_status: 'pending',
          rejection_message_ar: null,
          rejected_at: null,
        }
      : {}),
    updated_at: nowIso(),
    ...(existing ? {} : { created_at: nowIso() }),
  };

  const saved = existing
    ? await updateRow(CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE, 'id', existing.id, payload)
    : await saveRow(CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE, payload, 'id');
  return attachStoreToProduct(saved, store);
}

async function getCustomerGlobalStoreProduct(productId) {
  const product = await selectSingle(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    'id',
    String(productId || '').trim()
  );
  if (!product) return null;
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'id', product.store_id);
  return attachStoreToProduct(product, store);
}

async function listCustomerGlobalStoreProducts(storeId, options = {}) {
  const store = await getStoreOrThrow(storeId, {
    requireVerified: !options.ownerPhone,
  });
  const onlyApproved = options.onlyApproved !== false;
  const filters = [{ method: 'eq', column: 'store_id', value: store.id }];
  if (options.ownerPhone) {
    filters.push({
      method: 'eq',
      column: 'owner_phone',
      value: await resolvePhoneKey(options.ownerPhone),
    });
  }
  if (onlyApproved) {
    filters.push({ method: 'eq', column: 'is_approved', value: true });
    filters.push({ method: 'eq', column: 'is_available', value: true });
  }
  const rows = await selectMany(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    filters,
    { column: 'created_at', ascending: false },
    Math.min(Math.max(Number(options.limit) || 200, 1), 200)
  );
  return rows.map((row) => attachStoreToProduct(row, store));
}

async function listMyCustomerGlobalStoreProducts(phone, options = {}) {
  const ownerPhone = await resolvePhoneKey(phone);
  const filters = [{ method: 'eq', column: 'owner_phone', value: ownerPhone }];
  if (options.onlyApproved === true) {
    filters.push({ method: 'eq', column: 'is_approved', value: true });
    filters.push({ method: 'eq', column: 'is_available', value: true });
  }
  const rows = await selectMany(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    filters,
    { column: 'created_at', ascending: false },
    Math.min(Math.max(Number(options.limit) || 200, 1), 200)
  );
  const stores = await getStoresByIds(rows.map((row) => row.store_id));
  return rows.map((row) => attachStoreToProduct(row, stores.get(row.store_id)));
}

async function deleteCustomerGlobalStoreProduct(phone, productId) {
  const ownerPhone = await resolvePhoneKey(phone);
  const product = await selectSingle(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    'id',
    String(productId || '').trim()
  );
  if (!product) throw new Error('المنتج غير موجود.');
  if (!phonesOverlap(product.owner_phone, ownerPhone)) {
    throw new Error('غير مصرح بحذف هذا المنتج.');
  }
  await deleteRow(CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE, 'id', product.id);
  return { success: true };
}

async function createCustomerGlobalStorePhoneVerification(phone) {
  const ownerPhone = await resolvePhoneKey(phone);
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'owner_phone', ownerPhone);
  if (!store) throw new Error('أنشئ المتجر أولاً قبل طلب توثيق الرقم.');
  if (store.is_frozen === true) throw new Error('متجرك موقوف حالياً. تواصل مع الدعم.');

  const contactPhone = String(store.whatsapp || store.phone || '').trim();
  if (!contactPhone) throw new Error('أدخل رقم تواصل في المتجر أولاً.');

  const recentRequests = await selectMany(
    CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE,
    [{ method: 'eq', column: 'store_id', value: store.id }],
    { column: 'created_at', ascending: false },
    1
  );
  if (
    recentRequests[0]?.created_at &&
    Date.now() - new Date(recentRequests[0].created_at).getTime() < 60_000
  ) {
    throw new Error('انتظر دقيقة قبل طلب رمز جديد.');
  }

  const oldRequests = await selectMany(
    CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE,
    [
      { method: 'eq', column: 'store_id', value: store.id },
      { method: 'eq', column: 'status', value: 'pending' },
    ],
    null,
    20
  );
  for (const oldRequest of oldRequests) {
    await updateRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', oldRequest.id, {
      status: 'expired',
      updated_at: nowIso(),
    });
  }

  const code = generateVerificationCode();
  const expiresAt = new Date(Date.now() + PHONE_VERIFICATION_TTL_MS).toISOString();
  const request = {
    id: `global-store-phone-verification-${randomUUID()}`,
    store_id: store.id,
    phone: contactPhone,
    code_ciphertext: encryptVerificationCode(code),
    code_last4: code.slice(-4),
    status: 'pending',
    attempts: 0,
    expires_at: expiresAt,
    created_at: nowIso(),
    updated_at: nowIso(),
  };
  const saved = await saveRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, request, 'id');
  return {
    success: true,
    requestId: saved.id,
    phone: contactPhone,
    expiresAt,
    message: 'تم إنشاء طلب التوثيق. أرسل الكود من لوحة الإدارة إلى صاحب المتجر.',
  };
}

async function verifyCustomerGlobalStorePhone(phone, code) {
  const ownerPhone = await resolvePhoneKey(phone);
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'owner_phone', ownerPhone);
  if (!store) throw new Error('المتجر غير موجود.');
  if (isPhoneVerified(store)) {
    return { success: true, alreadyVerified: true, store: serializeGlobalStoreForClient(store) };
  }

  const normalizedCode = String(code || '').replace(/\D/g, '');
  if (normalizedCode.length !== PHONE_VERIFICATION_CODE_LENGTH) {
    throw new Error('أدخل رمز التحقق المكوّن من 6 أرقام.');
  }

  const requests = await selectMany(
    CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE,
    [
      { method: 'eq', column: 'store_id', value: store.id },
      { method: 'eq', column: 'status', value: 'pending' },
    ],
    { column: 'created_at', ascending: false },
    1
  );
  const request = requests[0];
  if (!request) throw new Error('لا يوجد طلب توثيق. اطلب رمزاً جديداً.');

  if (new Date(request.expires_at).getTime() <= Date.now()) {
    await updateRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', request.id, {
      status: 'expired',
      updated_at: nowIso(),
    });
    throw new Error('انتهت صلاحية الرمز. اطلب رمزاً جديداً.');
  }
  if (Number(request.attempts || 0) >= PHONE_VERIFICATION_MAX_ATTEMPTS) {
    await updateRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', request.id, {
      status: 'expired',
      updated_at: nowIso(),
    });
    throw new Error('انتهت عدد المحاولات. اطلب رمزاً جديداً.');
  }

  const expectedCode = decryptVerificationCode(request.code_ciphertext);
  if (!expectedCode || !codesMatch(expectedCode, normalizedCode)) {
    const attempts = Number(request.attempts || 0) + 1;
    await updateRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', request.id, {
      attempts,
      status: attempts >= PHONE_VERIFICATION_MAX_ATTEMPTS ? 'expired' : 'pending',
      updated_at: nowIso(),
    });
    throw new Error(
      attempts >= PHONE_VERIFICATION_MAX_ATTEMPTS
        ? 'انتهت عدد المحاولات. اطلب رمزاً جديداً.'
        : 'الرمز غير صحيح. حاول مرة أخرى.'
    );
  }

  const verifiedAt = nowIso();
  await updateRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', request.id, {
    status: 'verified',
    verified_at: verifiedAt,
    updated_at: verifiedAt,
  });
  const updatedStore = await updateRow(CUSTOMER_GLOBAL_STORE_TABLE, 'id', store.id, {
    phone_verification_status: 'verified',
    phone_verified_at: verifiedAt,
    updated_at: verifiedAt,
  });
  return {
    success: true,
    message: 'تم توثيق رقم المتجر بنجاح.',
    store: serializeGlobalStoreForClient(updatedStore),
  };
}

function serializePhoneVerificationForAdmin(row, store) {
  return {
    id: row.id,
    storeId: row.store_id,
    storeName: store?.store_name || '',
    ownerPhone: store?.owner_phone || '',
    phone: row.phone,
    code: decryptVerificationCode(row.code_ciphertext),
    codeLast4: row.code_last4,
    status: row.status,
    attempts: Number(row.attempts || 0),
    maxAttempts: PHONE_VERIFICATION_MAX_ATTEMPTS,
    expiresAt: row.expires_at,
    sentAt: row.sent_at,
    createdAt: row.created_at,
  };
}

async function listPendingGlobalStorePhoneVerifications(adminPhone) {
  await assertAdminAccess(adminPhone);
  const rows = await selectMany(
    CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE,
    [{ method: 'eq', column: 'status', value: 'pending' }],
    { column: 'created_at', ascending: false },
    200
  );
  const stores = await getStoresByIds(rows.map((row) => row.store_id));
  return rows.map((row) => serializePhoneVerificationForAdmin(row, stores.get(row.store_id)));
}

async function markGlobalStorePhoneVerificationSent(adminPhone, requestId) {
  await assertAdminAccess(adminPhone);
  const id = String(requestId || '').trim();
  const request = await selectSingle(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', id);
  if (!request) throw new Error('طلب التوثيق غير موجود.');
  if (request.status !== 'pending') throw new Error('طلب التوثيق لم يعد معلّقاً.');
  const updated = await updateRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', id, {
    sent_at: nowIso(),
    updated_at: nowIso(),
  });
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'id', request.store_id);
  return serializePhoneVerificationForAdmin(updated, store);
}

// متاجر بانتظار توثيق الرقم — تظهر للأدمن فور تسجيلها،
// قبل أن يطلب صاحبها أي كود.
async function listUnverifiedGlobalStores(adminPhone) {
  await assertAdminAccess(adminPhone);
  const rows = await selectMany(
    CUSTOMER_GLOBAL_STORE_TABLE,
    [
      { method: 'or', value: 'is_frozen.is.null,is_frozen.eq.false' },
      { method: 'is', column: 'phone_verified_at', value: 'null' },
      {
        method: 'or',
        value:
          'phone_verification_status.is.null,phone_verification_status.neq.verified',
      },
    ],
    { column: 'created_at', ascending: false },
    200
  );
  return rows.map((store) => ({
    id: store.id,
    storeName: store.store_name,
    ownerPhone: store.owner_phone,
    whatsapp: store.whatsapp || '',
    phone: store.phone || '',
    verificationStatus: store.phone_verification_status || 'pending',
    createdAt: store.created_at,
  }));
}

// توثيق مباشر بنقرة زر — بدون تبادل كود مع صاحب المتجر.
async function adminVerifyGlobalStorePhone(adminPhone, storeId) {
  await assertAdminAccess(adminPhone);
  const id = String(storeId || '').trim();
  const store = await selectSingle(CUSTOMER_GLOBAL_STORE_TABLE, 'id', id);
  if (!store) throw new Error('المتجر غير موجود.');
  const verifiedAt = nowIso();
  const updated = await updateRow(CUSTOMER_GLOBAL_STORE_TABLE, 'id', id, {
    phone_verification_status: 'verified',
    phone_verified_at: verifiedAt,
    updated_at: verifiedAt,
  });
  // أغلق أي طلبات كود معلّقة لهذا المتجر — لم تعد لازمة.
  const pending = await selectMany(
    CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE,
    [
      { method: 'eq', column: 'store_id', value: id },
      { method: 'eq', column: 'status', value: 'pending' },
    ]
  );
  for (const request of pending) {
    try {
      await updateRow(CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE, 'id', request.id, {
        status: 'verified',
        verified_at: verifiedAt,
        updated_at: verifiedAt,
      });
    } catch (_) {}
  }
  return serializeGlobalStoreForClient(updated);
}

async function listPendingGlobalStoreProducts(options = {}) {
  const rows = await selectMany(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    [
      { method: 'eq', column: 'approval_status', value: 'pending' },
      { method: 'eq', column: 'is_approved', value: false },
    ],
    { column: 'created_at', ascending: true },
    Math.min(Math.max(Number(options.limit) || 200, 1), 200)
  );
  const stores = await getStoresByIds(rows.map((row) => row.store_id));
  return rows.map((row) => attachStoreToProduct(row, stores.get(row.store_id)));
}

async function reviewCustomerGlobalStoreProduct(adminPhone, productId, approved, rejectionMessageAr = '') {
  await assertAdminAccess(adminPhone);
  const product = await selectSingle(
    CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
    'id',
    String(productId || '').trim()
  );
  if (!product) throw new Error('المنتج غير موجود.');

  const isApproved = approved === true;
  const updated = await updateRow(CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE, 'id', product.id, {
    is_approved: isApproved,
    approval_status: isApproved ? 'approved' : 'rejected',
    rejection_message_ar: isApproved ? null : String(rejectionMessageAr || '').trim() || 'تم الرفض من الإدارة.',
    rejected_at: isApproved ? null : nowIso(),
    updated_at: nowIso(),
  });
  return getCustomerGlobalStoreProduct(updated.id);
}

module.exports = {
  CUSTOMER_GLOBAL_STORE_TABLE,
  CUSTOMER_GLOBAL_STORE_PRODUCTS_TABLE,
  CUSTOMER_GLOBAL_STORE_VERIFICATIONS_TABLE,
  saveCustomerGlobalStore,
  getCustomerGlobalStore,
  getCustomerGlobalStoreById,
  listCustomerGlobalStores,
  saveCustomerGlobalStoreProduct,
  getCustomerGlobalStoreProduct,
  listCustomerGlobalStoreProducts,
  listMyCustomerGlobalStoreProducts,
  deleteCustomerGlobalStoreProduct,
  listPendingGlobalStoreProducts,
  createCustomerGlobalStorePhoneVerification,
  verifyCustomerGlobalStorePhone,
  listPendingGlobalStorePhoneVerifications,
  markGlobalStorePhoneVerificationSent,
  listUnverifiedGlobalStores,
  adminVerifyGlobalStorePhone,
  reviewCustomerGlobalStoreProduct,
};
