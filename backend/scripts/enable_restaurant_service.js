/**
 * تفعيل خدمة "مطعم" لتاجر فؤاد (+9647702843487) في ملف الحساب الرئيسي.
 *
 * المطاعم تُدار من حساب الزبون (لذلك تبقى في قائمة الإخفاء في واجهة التاجر)،
 * لكن ملف الحساب يجب أن يحمل service_id = restaurant ليعمل المسار.
 *
 * الاستخدام:
 *   railway run -- node scripts/enable_restaurant_service.js +9647702843487           (dry-run)
 *   railway run -- node scripts/enable_restaurant_service.js +9647702843487 --apply
 */
const { assertSupabaseAdmin, getPhoneVariants } = require('../supabase_repo/common');
const {
  getMerchantProfile,
  getMerchantProfileForClient,
  saveMerchantProfile,
} = require('../supabase_repo/merchants');

const PHONE = process.argv[2] || '+9647702843487';
const APPLY = process.argv.includes('--apply');

(async () => {
  const s = assertSupabaseAdmin();
  const variants = getPhoneVariants(PHONE);

  const before = await getMerchantProfile(PHONE);
  if (!before) throw new Error('merchant profile not found');

  // نأخذ صف المطعم من merchant_service_profiles (إن وُجد) كمرجع
  const { data: spRows } = await s
    .from('merchant_service_profiles')
    .select('*')
    .in('phone', variants)
    .eq('service_id', 'restaurant');
  const ref = (spRows || [])[0] || null;

  const currentIds = Array.isArray(before.service_ids)
    ? before.service_ids.map((v) => String(v).trim()).filter(Boolean)
    : [];
  const nextIds = [...new Set([...currentIds, 'restaurant'])];

  const serviceEnabled = {
    ...(before.service_enabled && typeof before.service_enabled === 'object'
      ? before.service_enabled
      : {}),
    restaurant: true,
  };

  const patch = {
    _adminModerationBypass: true,
    primary_service_id: 'restaurant',
    primaryServiceId: 'restaurant',
    active_service_id: 'restaurant',
    activeServiceId: 'restaurant',
    service_ids: nextIds,
    serviceIds: nextIds,
    service_enabled: serviceEnabled,
    serviceEnabled,
    // نُبقي تصنيف المطعم كما هو في مرجع الخدمة
    service_sub_category: before.service_sub_category || ref?.service_sub_category || 'وجبات سريعة',
    serviceSubCategory: before.service_sub_category || ref?.service_sub_category || 'وجبات سريعة',
    restaurant_category: before.restaurant_category || ref?.restaurant_category || 'مطاعم',
    restaurantCategory: before.restaurant_category || ref?.restaurant_category || 'مطاعم',
  };

  console.log('=== قبل ===');
  console.log(JSON.stringify({
    store_name: before.store_name,
    primary_service_id: before.primary_service_id,
    active_service_id: before.active_service_id,
    service_ids: currentIds,
    service_enabled: before.service_enabled,
    restaurant_category: before.restaurant_category,
    has_restaurant_service_row: !!ref,
  }, null, 2));

  console.log('\n=== سيُطبَّق ===');
  console.log(JSON.stringify({
    primary_service_id: patch.primary_service_id,
    active_service_id: patch.active_service_id,
    service_ids: patch.service_ids,
    service_enabled: patch.service_enabled,
  }, null, 2));

  if (!APPLY) {
    console.log('\n(DRY-RUN) لم تُطبَّق تغييرات. أضف --apply.');
    return;
  }

  await saveMerchantProfile(PHONE, patch);

  const after = await getMerchantProfile(PHONE);
  const client = await getMerchantProfileForClient(PHONE);

  console.log('\n=== بعد ===');
  console.log(JSON.stringify({
    primary_service_id: after.primary_service_id,
    active_service_id: after.active_service_id,
    service_ids: after.service_ids,
    service_enabled: after.service_enabled,
    restaurant_category: after.restaurant_category,
    is_approved: after.is_approved,
    is_bazaar_member: after.is_bazaar_member,
  }, null, 2));

  console.log('\n=== العميل (ما يراه التطبيق) ===');
  console.log(JSON.stringify({
    active_service_id: client?.active_service_id,
    service_ids: client?.service_ids,
  }, null, 2));

  const ok =
    Array.isArray(after.service_ids) && after.service_ids.includes('restaurant');
  console.log(`\n${ok ? '✔ REPAIR_OK' : '✖ REPAIR_FAILED'}: restaurant في service_ids = ${ok}`);
  if (!ok) process.exit(1);
})().catch((error) => {
  console.error('REPAIR_FAILED:', error?.message || error);
  process.exit(1);
});
