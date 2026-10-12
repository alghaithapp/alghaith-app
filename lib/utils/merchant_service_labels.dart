class MerchantServiceLabels {
  final String storeLabelAr;
  final String storeLabelEn;
  final String accountTitleAr;
  final String accountTitleEn;
  final String dashboardGreetingAr;
  final String dashboardGreetingEn;
  final String dashboardIntroAr;
  final String dashboardIntroEn;
  final String productsTitleAr;
  final String productsTitleEn;
  final String addItemAr;
  final String addItemEn;
  final String editItemAr;
  final String editItemEn;
  final String itemSingularAr;
  final String itemSingularEn;
  final String itemPluralAr;
  final String itemPluralEn;
  final String actionLabelAr;
  final String actionLabelEn;
  final String searchPlaceholderAr;
  final String searchPlaceholderEn;
  final String storeSettingsTitleAr;
  final String storeSettingsTitleEn;
  final String storeNameLabelAr;
  final String storeNameLabelEn;
  final String descriptionLabelAr;
  final String descriptionLabelEn;
  final String coverLabelAr;
  final String coverLabelEn;
  final String logoLabelAr;
  final String logoLabelEn;
  final String workingHoursLabelAr;
  final String workingHoursLabelEn;
  final String deliveryAreasLabelAr;
  final String deliveryAreasLabelEn;
  final String deliveryFeeLabelAr;
  final String deliveryFeeLabelEn;
  final String businessDescriptionAr;
  final String businessDescriptionEn;

  const MerchantServiceLabels({
    required this.storeLabelAr,
    required this.storeLabelEn,
    required this.accountTitleAr,
    required this.accountTitleEn,
    required this.dashboardGreetingAr,
    required this.dashboardGreetingEn,
    required this.dashboardIntroAr,
    required this.dashboardIntroEn,
    required this.productsTitleAr,
    required this.productsTitleEn,
    required this.addItemAr,
    required this.addItemEn,
    required this.editItemAr,
    required this.editItemEn,
    required this.itemSingularAr,
    required this.itemSingularEn,
    required this.itemPluralAr,
    required this.itemPluralEn,
    required this.actionLabelAr,
    required this.actionLabelEn,
    required this.searchPlaceholderAr,
    required this.searchPlaceholderEn,
    required this.storeSettingsTitleAr,
    required this.storeSettingsTitleEn,
    required this.storeNameLabelAr,
    required this.storeNameLabelEn,
    required this.descriptionLabelAr,
    required this.descriptionLabelEn,
    required this.coverLabelAr,
    required this.coverLabelEn,
    required this.logoLabelAr,
    required this.logoLabelEn,
    required this.workingHoursLabelAr,
    required this.workingHoursLabelEn,
    required this.deliveryAreasLabelAr,
    required this.deliveryAreasLabelEn,
    required this.deliveryFeeLabelAr,
    required this.deliveryFeeLabelEn,
    required this.businessDescriptionAr,
    required this.businessDescriptionEn,
  });
}

/// نص زر المراسلة للزبون حسب نوع النشاط (مطعم، متجر، …).
String merchantChatLabelAr(String serviceId) {
  switch (normalizeMerchantServiceId(serviceId)) {
    case 'restaurant':
      return 'مراسلة المنشأة';
    case 'cars':
      return 'مراسلة المعرض';
    case 'cars_request':
      return 'مراسلة مزود الخدمة';
    case 'real_estate':
      return 'مراسلة المكتب';
    case 'professionals':
      return 'مراسلة المهني';
    case 'tourism':
      return 'مراسلة مزود الخدمة';
    case 'offers':
      return 'مراسلة متجر العروض';
    case 'used':
      return 'مراسلة البائع';
    case 'pharmacy':
      return 'تواصل مع الصيدلية';
    case 'beauty':
      return 'مراسلة المتجر';
    default:
      return 'مراسلة المتجر';
  }
}

String merchantChatLabelFromProfile(Map<String, dynamic> profile) {
  var serviceId = profile['primary_service_id']?.toString().trim() ?? '';
  if (serviceId.isEmpty) {
    final ids = profile['service_ids'];
    if (ids is List && ids.isNotEmpty) {
      serviceId = ids.first.toString();
    }
  }
  if (serviceId.isEmpty) {
    serviceId = profile['category']?.toString().trim() ?? 'product';
  }
  final sub = (profile['serviceSubCategory'] ??
          profile['service_sub_category'] ??
          profile['subCategoryId'] ??
          '')
      .toString()
      .trim();
  if (merchantIsPharmacySubCategory(sub)) {
    return merchantChatLabelAr('pharmacy');
  }
  if (merchantIsLabSubCategory(sub)) {
    return 'تواصل مع المختبر';
  }
  if (merchantIsDoctorSubCategory(sub)) {
    return 'مراسلة العيادة';
  }
  if (merchantIsSalonSubCategory(sub)) {
    return 'مراسلة الصالون';
  }
  if (normalizeMerchantServiceId(serviceId) == 'beauty') {
    return 'مراسلة مزود الخدمة';
  }
  return merchantChatLabelAr(serviceId);
}

/// خدمات تواصل فقط — لا تعرض حقل رسوم التوصيل/الخدمة في التسجيل.
bool merchantServiceHidesDeliveryFee(
  String serviceId, [
  String? subCategory,
]) {
  switch (normalizeMerchantServiceId(serviceId)) {
    case 'professionals':
    case 'restaurant':
    case 'tourism':
    case 'real_estate':
    case 'cars':
    case 'cars_request':
      return true;
    case 'beauty':
      return true;
    default:
      return false;
  }
}

/// Maps marketplace / profile ids to the label set used in merchant UI.
String normalizeMerchantServiceId(String serviceId) {
  final id = serviceId.trim();
  if (id.isEmpty) return 'product';
  switch (id) {
    case 'global_shopping':
    case 'bazar_ghaith':
      return 'product';
    default:
      return id;
  }
}

/// خدمات تُدار من حساب الزبون فقط — لا تظهر في واجهة التاجر.
const Set<String> kMerchantHiddenServiceIds = {
  'real_estate',
  'used',
  'offers',
  'professionals',
  'restaurant',
  'pharmacy',
  'cars',
  'cars_request',
};

bool isMerchantHiddenServiceId(String? serviceId) {
  if (serviceId == null) return false;
  final id = serviceId.trim();
  if (id.isEmpty) return false;
  return kMerchantHiddenServiceIds.contains(normalizeMerchantServiceId(id));
}

List<String> filterMerchantAccountServiceIds(Iterable<String> ids) {
  return ids
      .map((id) => id.trim())
      .where((id) => id.isNotEmpty && !isMerchantHiddenServiceId(id))
      .toList();
}

/// الطلبات تُدار بالكامل من لوحة الإدارة — لا تصل للتاجر في التطبيق
/// ويُخفى قسم الطلبات عنه (التوصيل يُنسَّق يدوياً خارج التطبيق).
const bool merchantOrdersManagedByAdmin = true;

/// أنشطة تمر عبر سلة طلبات (مطاعم، تسوق، بازار ومطاعم الغيث فقط).
bool merchantServiceUsesOrderFlow(String serviceId) {
  switch (normalizeMerchantServiceId(serviceId)) {
    case 'restaurant':
    case 'product':
    case 'bazar_ghaith':
      return true;
    default:
      return false;
  }
}

bool merchantIsPharmacySubCategory(String? subCategory) {
  return (subCategory ?? '').trim() == 'صيدلية';
}

bool merchantIsLabSubCategory(String? subCategory) {
  return (subCategory ?? '').trim() == 'مختبرات طبية';
}

bool merchantIsPharmacyLikeSubCategory(String? subCategory) {
  return merchantIsPharmacySubCategory(subCategory) ||
      merchantIsLabSubCategory(subCategory);
}

bool merchantIsDoctorSubCategory(String? subCategory) {
  return (subCategory ?? '').trim() == 'أطباء وعيادات';
}

bool merchantIsSalonSubCategory(String? subCategory) {
  final sub = (subCategory ?? '').trim();
  return sub == 'صالون رجالي' || sub == 'صالون نسائي';
}

MerchantServiceLabels merchantServiceLabelsForStore(
  String serviceId, [
  String? subCategory,
]) {
  final normalized = normalizeMerchantServiceId(serviceId);
  if (normalized == 'beauty') {
    if (merchantIsPharmacySubCategory(subCategory)) {
      return merchantServiceLabels('pharmacy');
    }
    if (merchantIsLabSubCategory(subCategory)) {
      return merchantServiceLabels('lab');
    }
    if (merchantIsDoctorSubCategory(subCategory)) {
      return const MerchantServiceLabels(
        storeLabelAr: 'عيادة',
        storeLabelEn: 'Clinic',
        accountTitleAr: 'حساب الطبيب',
        accountTitleEn: 'Doctor Account',
        dashboardGreetingAr: 'عيادتك على الغيث',
        dashboardGreetingEn: 'Your clinic on Al-Ghaith',
        dashboardIntroAr:
            'حساب تواصل فقط — الزبائن يتواصلون مع العيادة عبر الهاتف أو واتساب.',
        dashboardIntroEn:
            'Contact-only account — customers reach the clinic by phone or WhatsApp.',
        productsTitleAr: 'التواصل',
        productsTitleEn: 'Contact',
        addItemAr: 'تواصل',
        addItemEn: 'Contact',
        editItemAr: 'تعديل بيانات التواصل',
        editItemEn: 'Edit contact details',
        itemSingularAr: 'استفسار',
        itemSingularEn: 'Inquiry',
        itemPluralAr: 'استفسارات',
        itemPluralEn: 'Inquiries',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث في العيادة',
        searchPlaceholderEn: 'Search clinic',
        storeSettingsTitleAr: 'إعدادات العيادة',
        storeSettingsTitleEn: 'Clinic Settings',
        storeNameLabelAr: 'اسم الطبيب',
        storeNameLabelEn: 'Doctor name',
        descriptionLabelAr: 'وصف العيادة',
        descriptionLabelEn: 'Clinic description',
        coverLabelAr: 'صورة واجهة العيادة',
        coverLabelEn: 'Clinic cover',
        logoLabelAr: 'صورة الطبيب',
        logoLabelEn: 'Doctor photo',
        workingHoursLabelAr: 'أوقات الدوام',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: 'أطباء وعيادات',
        businessDescriptionEn: 'Doctors & Clinics',
      );
    }
    if (merchantIsSalonSubCategory(subCategory)) {
      final isWomen = (subCategory ?? '').trim() == 'صالون نسائي';
      return MerchantServiceLabels(
        storeLabelAr: 'صالون',
        storeLabelEn: 'Salon',
        accountTitleAr: isWomen ? 'حساب الصالون النسائي' : 'حساب الصالون الرجالي',
        accountTitleEn: 'Salon Account',
        dashboardGreetingAr: 'صالونك على الغيث',
        dashboardGreetingEn: 'Your salon on Al-Ghaith',
        dashboardIntroAr:
            'حساب تواصل فقط — الزبائن يتواصلون مع الصالون عبر الهاتف أو واتساب.',
        dashboardIntroEn:
            'Contact-only account — customers reach the salon by phone or WhatsApp.',
        productsTitleAr: 'التواصل',
        productsTitleEn: 'Contact',
        addItemAr: 'تواصل',
        addItemEn: 'Contact',
        editItemAr: 'تعديل بيانات التواصل',
        editItemEn: 'Edit contact details',
        itemSingularAr: 'استفسار',
        itemSingularEn: 'Inquiry',
        itemPluralAr: 'استفسارات',
        itemPluralEn: 'Inquiries',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث في الصالون',
        searchPlaceholderEn: 'Search salon',
        storeSettingsTitleAr: 'إعدادات الصالون',
        storeSettingsTitleEn: 'Salon Settings',
        storeNameLabelAr: 'اسم الصالون',
        storeNameLabelEn: 'Salon name',
        descriptionLabelAr: 'وصف الصالون',
        descriptionLabelEn: 'Salon description',
        coverLabelAr: 'صورة غلاف الصالون',
        coverLabelEn: 'Salon cover',
        logoLabelAr: 'شعار الصالون',
        logoLabelEn: 'Salon logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: isWomen ? 'صالون نسائي' : 'صالون رجالي',
        businessDescriptionEn: isWomen ? 'Women salon' : 'Men salon',
      );
    }
    return const MerchantServiceLabels(
      storeLabelAr: 'نشاط',
      storeLabelEn: 'Activity',
      accountTitleAr: 'حساب الصحة والجمال',
      accountTitleEn: 'Health & Beauty Account',
      dashboardGreetingAr: 'نشاطك في الصحة والجمال',
      dashboardGreetingEn: 'Your health & beauty activity',
      dashboardIntroAr:
          'اختر تخصصك (صالون، عيادة، أو صيدلية) ثم أكمل بيانات نشاطك.',
      dashboardIntroEn:
          'Pick salon, clinic, or pharmacy then complete your profile.',
      productsTitleAr: 'التواصل',
      productsTitleEn: 'Contact',
      addItemAr: 'تواصل',
      addItemEn: 'Contact',
      editItemAr: 'تعديل بيانات التواصل',
      editItemEn: 'Edit contact details',
      itemSingularAr: 'استفسار',
      itemSingularEn: 'Inquiry',
      itemPluralAr: 'استفسارات',
      itemPluralEn: 'Inquiries',
      actionLabelAr: 'تواصل',
      actionLabelEn: 'Contact',
      searchPlaceholderAr: 'ابحث في النشاط',
      searchPlaceholderEn: 'Search activity',
      storeSettingsTitleAr: 'إعدادات النشاط',
      storeSettingsTitleEn: 'Activity Settings',
      storeNameLabelAr: 'اسم النشاط',
      storeNameLabelEn: 'Activity name',
      descriptionLabelAr: 'الوصف',
      descriptionLabelEn: 'Description',
      coverLabelAr: 'صورة الغلاف',
      coverLabelEn: 'Cover image',
      logoLabelAr: 'الشعار',
      logoLabelEn: 'Logo',
      workingHoursLabelAr: 'أوقات العمل',
      workingHoursLabelEn: 'Working hours',
      deliveryAreasLabelAr: 'مناطق الخدمة',
      deliveryAreasLabelEn: 'Service areas',
      deliveryFeeLabelAr: 'رسوم الخدمة',
      deliveryFeeLabelEn: 'Service fee',
      businessDescriptionAr: 'صحة وجمال',
      businessDescriptionEn: 'Health & beauty',
    );
  }
  return merchantServiceLabels(serviceId);
}

MerchantServiceLabels merchantServiceLabels(String categoryId) {
  switch (normalizeMerchantServiceId(categoryId)) {
    case 'restaurant':
      return const MerchantServiceLabels(
        storeLabelAr: 'مطعم',
        storeLabelEn: 'Restaurant',
        accountTitleAr: 'حساب المطعم',
        accountTitleEn: 'Restaurant Account',
        dashboardGreetingAr: 'مطعمك على الغيث',
        dashboardGreetingEn: 'Your restaurant on Al-Ghaith',
        dashboardIntroAr: 'أدر المنيو والطلبات والمبيعات وساعات العمل بسهولة.',
        dashboardIntroEn:
            'Manage menu, orders, sales and working hours easily.',
        productsTitleAr: 'المنيو',
        productsTitleEn: 'Menu',
        addItemAr: 'إضافة صنف',
        addItemEn: 'Add Item',
        editItemAr: 'تعديل صنف',
        editItemEn: 'Edit Item',
        itemSingularAr: 'صنف',
        itemSingularEn: 'Item',
        itemPluralAr: 'أصناف',
        itemPluralEn: 'Items',
        actionLabelAr: 'أضف للسلة',
        actionLabelEn: 'Add to Cart',
        searchPlaceholderAr: 'ابحث في المنيو',
        searchPlaceholderEn: 'Search menu',
        storeSettingsTitleAr: 'إعدادات المطعم',
        storeSettingsTitleEn: 'Restaurant Settings',
        storeNameLabelAr: 'اسم المطعم',
        storeNameLabelEn: 'Restaurant name',
        descriptionLabelAr: 'وصف المطعم',
        descriptionLabelEn: 'Restaurant description',
        coverLabelAr: 'صورة الواجهة',
        coverLabelEn: 'Restaurant cover',
        logoLabelAr: 'شعار المطعم',
        logoLabelEn: 'Restaurant logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق التوصيل',
        deliveryAreasLabelEn: 'Delivery areas',
        deliveryFeeLabelAr: 'رسوم التوصيل',
        deliveryFeeLabelEn: 'Delivery fee',
        businessDescriptionAr: 'مطاعم وكافيهات ومخابز',
        businessDescriptionEn: 'Restaurants, cafés and beverages',
      );
    case 'cars':
      return const MerchantServiceLabels(
        storeLabelAr: 'معرض سيارات',
        storeLabelEn: 'Car Showroom',
        accountTitleAr: 'حساب المعرض',
        accountTitleEn: 'Showroom Account',
        dashboardGreetingAr: 'هذا معرضك على الغيث',
        dashboardGreetingEn: 'Your showroom on Al-Ghaith',
        dashboardIntroAr:
            'أدر السيارات المعروضة للبيع، والاستفسارات، والتواصل من مكان واحد.',
        dashboardIntroEn:
            'Manage cars for sale, inquiries and contact in one place.',
        productsTitleAr: 'سيارات للبيع',
        productsTitleEn: 'Cars for sale',
        addItemAr: 'إضافة سيارة للبيع',
        addItemEn: 'Add car for sale',
        editItemAr: 'تعديل إعلان البيع',
        editItemEn: 'Edit sale listing',
        itemSingularAr: 'سيارة',
        itemSingularEn: 'Car',
        itemPluralAr: 'سيارات',
        itemPluralEn: 'Cars',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث عن سيارة',
        searchPlaceholderEn: 'Search car',
        storeSettingsTitleAr: 'إعدادات المعرض',
        storeSettingsTitleEn: 'Showroom Settings',
        storeNameLabelAr: 'اسم المعرض',
        storeNameLabelEn: 'Showroom name',
        descriptionLabelAr: 'وصف المعرض',
        descriptionLabelEn: 'Showroom description',
        coverLabelAr: 'صورة المعرض',
        coverLabelEn: 'Showroom cover',
        logoLabelAr: 'شعار المعرض',
        logoLabelEn: 'Showroom logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم النقل',
        deliveryFeeLabelEn: 'Transport fee',
        businessDescriptionAr: 'معرض سيارات للبيع',
        businessDescriptionEn: 'Car showroom',
      );
    case 'cars_request':
      return const MerchantServiceLabels(
        storeLabelAr: 'خدمات طلب سيارة',
        storeLabelEn: 'Car request services',
        accountTitleAr: 'حساب طلب سيارة',
        accountTitleEn: 'Car request account',
        dashboardGreetingAr: 'هذه خدمات طلب السيارة على الغيث',
        dashboardGreetingEn: 'Your car-request services on Al-Ghaith',
        dashboardIntroAr:
            'انشر خدمات سيارة 4 راكب أو 11 راكب أو حمل أو باص.',
        dashboardIntroEn:
            'Publish 4-seat, 11-seat, truck or bus request services.',
        productsTitleAr: 'خدمات الطلب',
        productsTitleEn: 'Request services',
        addItemAr: 'إضافة خدمة طلب',
        addItemEn: 'Add request service',
        editItemAr: 'تعديل خدمة الطلب',
        editItemEn: 'Edit request service',
        itemSingularAr: 'خدمة طلب',
        itemSingularEn: 'Request service',
        itemPluralAr: 'خدمات الطلب',
        itemPluralEn: 'Request services',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث عن خدمة',
        searchPlaceholderEn: 'Search service',
        storeSettingsTitleAr: 'إعدادات الخدمة',
        storeSettingsTitleEn: 'Service settings',
        storeNameLabelAr: 'اسم مزود الخدمة',
        storeNameLabelEn: 'Provider name',
        descriptionLabelAr: 'وصف الخدمة',
        descriptionLabelEn: 'Service description',
        coverLabelAr: 'صورة الغلاف',
        coverLabelEn: 'Cover image',
        logoLabelAr: 'الشعار',
        logoLabelEn: 'Logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: 'خدمات طلب سيارة',
        businessDescriptionEn: 'Car request services',
      );
    case 'product':
      return const MerchantServiceLabels(
        storeLabelAr: 'متجر',
        storeLabelEn: 'Store',
        accountTitleAr: 'حساب المتجر',
        accountTitleEn: 'Store Account',
        dashboardGreetingAr: 'هذا متجرك على الغيث',
        dashboardGreetingEn: 'Your store on Al-Ghaith',
        dashboardIntroAr: 'أدر المنتجات والطلبات والعروض بطريقة سهلة وسريعة.',
        dashboardIntroEn: 'Manage products, orders and offers with ease.',
        productsTitleAr: 'المنتجات',
        productsTitleEn: 'Products',
        addItemAr: 'إضافة منتج',
        addItemEn: 'Add Product',
        editItemAr: 'تعديل منتج',
        editItemEn: 'Edit Product',
        itemSingularAr: 'منتج',
        itemSingularEn: 'Product',
        itemPluralAr: 'منتجات',
        itemPluralEn: 'Products',
        actionLabelAr: 'أضف للسلة',
        actionLabelEn: 'Add to Cart',
        searchPlaceholderAr: 'ابحث عن منتج',
        searchPlaceholderEn: 'Search product',
        storeSettingsTitleAr: 'إعدادات المتجر',
        storeSettingsTitleEn: 'Store Settings',
        storeNameLabelAr: 'اسم المتجر',
        storeNameLabelEn: 'Store name',
        descriptionLabelAr: 'وصف المتجر',
        descriptionLabelEn: 'Store description',
        coverLabelAr: 'صورة المتجر',
        coverLabelEn: 'Store cover',
        logoLabelAr: 'شعار المتجر',
        logoLabelEn: 'Store logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق التوصيل',
        deliveryAreasLabelEn: 'Delivery areas',
        deliveryFeeLabelAr: 'رسوم التوصيل',
        deliveryFeeLabelEn: 'Delivery fee',
        businessDescriptionAr: 'متجر',
        businessDescriptionEn: 'Store',
      );
    case 'offers':
      return const MerchantServiceLabels(
        storeLabelAr: 'متجر عروض',
        storeLabelEn: 'Offers Store',
        accountTitleAr: 'حساب العروض',
        accountTitleEn: 'Offers Account',
        dashboardGreetingAr: 'متجر العروض على الغيث',
        dashboardGreetingEn: 'Your offers store on Al-Ghaith',
        dashboardIntroAr: 'أدر عروضك ومنتجاتك المخفّضة والطلبات من مكان واحد.',
        dashboardIntroEn: 'Manage deals, discounted items and orders in one place.',
        productsTitleAr: 'العروض',
        productsTitleEn: 'Offers',
        addItemAr: 'إضافة إعلان',
        addItemEn: 'Add Advertisement',
        editItemAr: 'تعديل إعلان',
        editItemEn: 'Edit Offer',
        itemSingularAr: 'عرض',
        itemSingularEn: 'Offer',
        itemPluralAr: 'عروض',
        itemPluralEn: 'Offers',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث في العروض',
        searchPlaceholderEn: 'Search offers',
        storeSettingsTitleAr: 'إعدادات المتجر',
        storeSettingsTitleEn: 'Store Settings',
        storeNameLabelAr: 'اسم المتجر',
        storeNameLabelEn: 'Store name',
        descriptionLabelAr: 'وصف المتجر',
        descriptionLabelEn: 'Store description',
        coverLabelAr: 'صورة المتجر',
        coverLabelEn: 'Store cover',
        logoLabelAr: 'شعار المتجر',
        logoLabelEn: 'Store logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق التوصيل',
        deliveryAreasLabelEn: 'Delivery areas',
        deliveryFeeLabelAr: 'رسوم التوصيل',
        deliveryFeeLabelEn: 'Delivery fee',
        businessDescriptionAr: 'عروض وخصومات',
        businessDescriptionEn: 'Offers',
      );
    case 'beauty':
      return const MerchantServiceLabels(
        storeLabelAr: 'نشاط',
        storeLabelEn: 'Activity',
        accountTitleAr: 'حساب الصحة والجمال',
        accountTitleEn: 'Health & Beauty Account',
        dashboardGreetingAr: 'نشاطك في الصحة والجمال',
        dashboardGreetingEn: 'Your health & beauty activity',
        dashboardIntroAr: 'اختر تخصصك (صالون، عيادة، أو صيدلية) ثم أكمل بيانات نشاطك.',
        dashboardIntroEn:
            'Pick salon, clinic, or pharmacy then complete your profile.',
        productsTitleAr: 'التواصل',
        productsTitleEn: 'Contact',
        addItemAr: 'تواصل',
        addItemEn: 'Contact',
        editItemAr: 'تعديل بيانات التواصل',
        editItemEn: 'Edit contact details',
        itemSingularAr: 'استفسار',
        itemSingularEn: 'Inquiry',
        itemPluralAr: 'استفسارات',
        itemPluralEn: 'Inquiries',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث في النشاط',
        searchPlaceholderEn: 'Search activity',
        storeSettingsTitleAr: 'إعدادات النشاط',
        storeSettingsTitleEn: 'Activity Settings',
        storeNameLabelAr: 'اسم النشاط',
        storeNameLabelEn: 'Activity name',
        descriptionLabelAr: 'الوصف',
        descriptionLabelEn: 'Description',
        coverLabelAr: 'صورة الغلاف',
        coverLabelEn: 'Cover image',
        logoLabelAr: 'الشعار',
        logoLabelEn: 'Logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: 'صحة وجمال',
        businessDescriptionEn: 'Health & beauty',
      );
    case 'tourism':
      return const MerchantServiceLabels(
        storeLabelAr: 'مزود خدمة',
        storeLabelEn: 'Provider',
        accountTitleAr: 'حساب السياحة',
        accountTitleEn: 'Tourism Account',
        dashboardGreetingAr: 'خدماتك السياحية على الغيث',
        dashboardGreetingEn: 'Your tourism services on Al-Ghaith',
        dashboardIntroAr: 'أدر باقاتك وعروض السفر والاستفسارات.',
        dashboardIntroEn: 'Manage travel packages, offers and inquiries.',
        productsTitleAr: 'الباقات',
        productsTitleEn: 'Packages',
        addItemAr: 'إضافة إعلان',
        addItemEn: 'Add Advertisement',
        editItemAr: 'تعديل إعلان',
        editItemEn: 'Edit Package',
        itemSingularAr: 'باقة',
        itemSingularEn: 'Package',
        itemPluralAr: 'باقات',
        itemPluralEn: 'Packages',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث عن باقة',
        searchPlaceholderEn: 'Search package',
        storeSettingsTitleAr: 'إعدادات الحساب',
        storeSettingsTitleEn: 'Account Settings',
        storeNameLabelAr: 'اسم الجهة',
        storeNameLabelEn: 'Business name',
        descriptionLabelAr: 'الوصف',
        descriptionLabelEn: 'Description',
        coverLabelAr: 'صورة الغلاف',
        coverLabelEn: 'Cover image',
        logoLabelAr: 'الشعار',
        logoLabelEn: 'Logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: 'سياحة وسفر',
        businessDescriptionEn: 'Tourism',
      );
    case 'pharmacy':
      return const MerchantServiceLabels(
        storeLabelAr: 'صيدلية',
        storeLabelEn: 'Pharmacy',
        accountTitleAr: 'حساب الصيدلية',
        accountTitleEn: 'Pharmacy Account',
        dashboardGreetingAr: 'هذه لوحة الصيدلية على الغيث',
        dashboardGreetingEn: 'Your pharmacy dashboard on Al-Ghaith',
        dashboardIntroAr:
            'حساب تواصل فقط — الزبائن يتواصلون مع الصيدلية عبر المحادثة أو واتساب، بدون سلة أو طلبات داخل التطبيق.',
        dashboardIntroEn:
            'Contact-only account — customers reach the pharmacy by chat or WhatsApp, with no in-app cart or orders.',
        productsTitleAr: 'التواصل',
        productsTitleEn: 'Contact',
        addItemAr: 'تواصل',
        addItemEn: 'Contact',
        editItemAr: 'تعديل بيانات التواصل',
        editItemEn: 'Edit contact details',
        itemSingularAr: 'استفسار',
        itemSingularEn: 'Inquiry',
        itemPluralAr: 'استفسارات',
        itemPluralEn: 'Inquiries',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث في الصيدلية',
        searchPlaceholderEn: 'Search pharmacy',
        storeSettingsTitleAr: 'إعدادات الصيدلية',
        storeSettingsTitleEn: 'Pharmacy Settings',
        storeNameLabelAr: 'اسم الصيدلية',
        storeNameLabelEn: 'Pharmacy name',
        descriptionLabelAr: 'وصف الصيدلية',
        descriptionLabelEn: 'Pharmacy description',
        coverLabelAr: 'صورة الصيدلية',
        coverLabelEn: 'Pharmacy cover',
        logoLabelAr: 'شعار الصيدلية',
        logoLabelEn: 'Pharmacy logo',
        workingHoursLabelAr: 'أوقات الدوام',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق التوصيل',
        deliveryAreasLabelEn: 'Delivery areas',
        deliveryFeeLabelAr: 'رسوم التوصيل',
        deliveryFeeLabelEn: 'Delivery fee',
        businessDescriptionAr: 'صيدلية',
        businessDescriptionEn: 'Pharmacy',
      );
    case 'lab':
      return const MerchantServiceLabels(
        storeLabelAr: 'مختبر طبي',
        storeLabelEn: 'Medical Lab',
        accountTitleAr: 'حساب المختبر',
        accountTitleEn: 'Lab Account',
        dashboardGreetingAr: 'هذه لوحة المختبر الطبي على الغيث',
        dashboardGreetingEn: 'Your medical lab dashboard on Al-Ghaith',
        dashboardIntroAr:
            'حساب تواصل فقط — الزبائن يتواصلون مع المختبر عبر المحادثة أو واتساب، بدون سلة أو طلبات داخل التطبيق.',
        dashboardIntroEn:
            'Contact-only account — customers reach the lab by chat or WhatsApp, with no in-app cart or orders.',
        productsTitleAr: 'التواصل',
        productsTitleEn: 'Contact',
        addItemAr: 'تواصل',
        addItemEn: 'Contact',
        editItemAr: 'تعديل بيانات التواصل',
        editItemEn: 'Edit contact details',
        itemSingularAr: 'استفسار',
        itemSingularEn: 'Inquiry',
        itemPluralAr: 'استفسارات',
        itemPluralEn: 'Inquiries',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث في المختبر',
        searchPlaceholderEn: 'Search lab',
        storeSettingsTitleAr: 'إعدادات المختبر',
        storeSettingsTitleEn: 'Lab Settings',
        storeNameLabelAr: 'اسم المختبر',
        storeNameLabelEn: 'Lab name',
        descriptionLabelAr: 'وصف المختبر',
        descriptionLabelEn: 'Lab description',
        coverLabelAr: 'صورة المختبر',
        coverLabelEn: 'Lab cover',
        logoLabelAr: 'شعار المختبر',
        logoLabelEn: 'Lab logo',
        workingHoursLabelAr: 'أوقات الدوام',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: 'مختبر طبي',
        businessDescriptionEn: 'Medical Lab',
      );
    case 'used':
      return const MerchantServiceLabels(
        storeLabelAr: 'متجر',
        storeLabelEn: 'Store',
        accountTitleAr: 'حساب المستعمل',
        accountTitleEn: 'Used Items Account',
        dashboardGreetingAr: 'متجر المستعمل على الغيث',
        dashboardGreetingEn: 'Your used-items store on Al-Ghaith',
        dashboardIntroAr: 'أدر إعلانات المستعمل والتواصل مع المشترين.',
        dashboardIntroEn: 'Manage used listings and buyer contact.',
        productsTitleAr: 'الإعلانات',
        productsTitleEn: 'Listings',
        addItemAr: 'إضافة إعلان',
        addItemEn: 'Add Listing',
        editItemAr: 'تعديل إعلان',
        editItemEn: 'Edit Listing',
        itemSingularAr: 'إعلان',
        itemSingularEn: 'Listing',
        itemPluralAr: 'إعلانات',
        itemPluralEn: 'Listings',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث في الإعلانات',
        searchPlaceholderEn: 'Search listings',
        storeSettingsTitleAr: 'إعدادات المتجر',
        storeSettingsTitleEn: 'Store Settings',
        storeNameLabelAr: 'اسم المتجر',
        storeNameLabelEn: 'Store name',
        descriptionLabelAr: 'وصف المتجر',
        descriptionLabelEn: 'Store description',
        coverLabelAr: 'صورة المتجر',
        coverLabelEn: 'Store cover',
        logoLabelAr: 'شعار المتجر',
        logoLabelEn: 'Store logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: 'مستعمل',
        businessDescriptionEn: 'Used',
      );
    case 'real_estate':
      return const MerchantServiceLabels(
        storeLabelAr: 'مكتب عقاري',
        storeLabelEn: 'Real Estate Office',
        accountTitleAr: 'حساب المكتب العقاري',
        accountTitleEn: 'Real Estate Account',
        dashboardGreetingAr: 'هذا مكتبك العقاري على الغيث',
        dashboardGreetingEn: 'Your real estate office on Al-Ghaith',
        dashboardIntroAr: 'أدر العقارات المعروضة واستقبل استفسارات الزبائن عبر التطبيق.',
        dashboardIntroEn: 'Manage your listings and receive customer inquiries in-app.',
        productsTitleAr: 'العقارات',
        productsTitleEn: 'Properties',
        addItemAr: 'إضافة عقار',
        addItemEn: 'Add Property',
        editItemAr: 'تعديل عقار',
        editItemEn: 'Edit Property',
        itemSingularAr: 'عقار',
        itemSingularEn: 'Property',
        itemPluralAr: 'عقارات',
        itemPluralEn: 'Properties',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث عن عقار',
        searchPlaceholderEn: 'Search property',
        storeSettingsTitleAr: 'إعدادات المكتب',
        storeSettingsTitleEn: 'Office Settings',
        storeNameLabelAr: 'اسم المكتب',
        storeNameLabelEn: 'Office name',
        descriptionLabelAr: 'وصف المكتب',
        descriptionLabelEn: 'Office description',
        coverLabelAr: 'صورة المكتب',
        coverLabelEn: 'Office cover',
        logoLabelAr: 'شعار المكتب',
        logoLabelEn: 'Office logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم التوصيل',
        deliveryFeeLabelEn: 'Delivery fee',
        businessDescriptionAr: 'مكتب عقاري',
        businessDescriptionEn: 'Office',
      );
    case 'professionals':
      return const MerchantServiceLabels(
        storeLabelAr: 'مهني',
        storeLabelEn: 'Professional',
        accountTitleAr: 'حساب المهني',
        accountTitleEn: 'Professional Account',
        dashboardGreetingAr: 'هذا ملفك المهني على الغيث',
        dashboardGreetingEn: 'Your professional dashboard on Al-Ghaith',
        dashboardIntroAr:
            'أدر خدماتك واستقبل طلبات العملاء عبر واتساب بدون عمولة مباشرة.',
        dashboardIntroEn:
            'Manage your services and receive customer requests without direct fees.',
        productsTitleAr: 'الملف المهني',
        productsTitleEn: 'Professional Profile',
        addItemAr: 'تعديل الملف',
        addItemEn: 'Edit Profile',
        editItemAr: 'تعديل الملف',
        editItemEn: 'Edit Profile',
        itemSingularAr: 'خدمة',
        itemSingularEn: 'Service',
        itemPluralAr: 'خدمات',
        itemPluralEn: 'Services',
        actionLabelAr: 'تواصل',
        actionLabelEn: 'Contact',
        searchPlaceholderAr: 'ابحث عن خدمة',
        searchPlaceholderEn: 'Search service',
        storeSettingsTitleAr: 'إعدادات المهني',
        storeSettingsTitleEn: 'Professional Settings',
        storeNameLabelAr: 'اسم المهني',
        storeNameLabelEn: 'Professional name',
        descriptionLabelAr: 'وصف المهني',
        descriptionLabelEn: 'Professional description',
        coverLabelAr: 'صورة المهني',
        coverLabelEn: 'Professional cover',
        logoLabelAr: 'صورة الملف',
        logoLabelEn: 'Profile image',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'بدون رسوم مباشرة',
        deliveryFeeLabelEn: 'No direct fee',
        businessDescriptionAr: 'مهني',
        businessDescriptionEn: 'Professional',
      );
    default:
      return const MerchantServiceLabels(
        storeLabelAr: 'متجر',
        storeLabelEn: 'Store',
        accountTitleAr: 'حساب التاجر',
        accountTitleEn: 'Merchant Account',
        dashboardGreetingAr: 'هذه لوحة التاجر على الغيث',
        dashboardGreetingEn: 'Your merchant dashboard on Al-Ghaith',
        dashboardIntroAr: 'أدر منتجاتك وطلباتك بسهولة.',
        dashboardIntroEn: 'Manage your items and orders easily.',
        productsTitleAr: 'المنتجات',
        productsTitleEn: 'Products',
        addItemAr: 'إضافة منتج',
        addItemEn: 'Add Product',
        editItemAr: 'تعديل منتج',
        editItemEn: 'Edit Product',
        itemSingularAr: 'عنصر',
        itemSingularEn: 'Item',
        itemPluralAr: 'عناصر',
        itemPluralEn: 'Items',
        actionLabelAr: 'أضف للسلة',
        actionLabelEn: 'Add to Cart',
        searchPlaceholderAr: 'ابحث هنا',
        searchPlaceholderEn: 'Search here',
        storeSettingsTitleAr: 'إعدادات التاجر',
        storeSettingsTitleEn: 'Merchant Settings',
        storeNameLabelAr: 'اسم المتجر',
        storeNameLabelEn: 'Store name',
        descriptionLabelAr: 'الوصف',
        descriptionLabelEn: 'Description',
        coverLabelAr: 'صورة الغلاف',
        coverLabelEn: 'Cover image',
        logoLabelAr: 'الشعار',
        logoLabelEn: 'Logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق الخدمة',
        deliveryAreasLabelEn: 'Service areas',
        deliveryFeeLabelAr: 'رسوم الخدمة',
        deliveryFeeLabelEn: 'Service fee',
        businessDescriptionAr: 'متجر',
        businessDescriptionEn: 'Store',
      );
  }
}
