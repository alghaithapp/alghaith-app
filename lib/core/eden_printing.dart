/// مطابع مثبتة في قسم «مطابع وإعلانات».
class EdenPrintingStore {
  const EdenPrintingStore({
    required this.id,
    required this.storeName,
    required this.ownerPhone,
    required this.ownerPhoneCore,
    this.coverImageAsset = 'assets/images/cat_eden_printing.png',
    this.headerImageAsset = 'assets/images/cat_eden_printing1.png',
    this.description = 'معرض نماذج أعمال — طباعة وإعلانات',
    this.address = '',
    this.kindLabel = 'مطبعة',
  });

  final String id;
  final String storeName;
  final String ownerPhone;
  final String ownerPhoneCore;
  final String coverImageAsset;
  final String headerImageAsset;
  final String description;
  final String address;
  final String kindLabel;

  bool isOwnerPhone(String? phone) {
    if (ownerPhoneCore.isEmpty) return false;
    final digits = EdenPrinting.digitsOnly(phone);
    return digits.length >= 10 &&
        digits.substring(digits.length - 10) == ownerPhoneCore;
  }
}

class EdenPrinting {
  EdenPrinting._();

  static const String categoryId = 'eden_printing';

  /// توافق مع الكود القديم — يشير إلى مطبعة جنة عدن.
  static const String storeName = 'مطبعة جنة عدن';
  static const String ownerPhone = '9647725053888';
  static const String ownerPhoneCore = '7725053888';

  static const EdenPrintingStore jannatAden = EdenPrintingStore(
    id: 'jannat_aden',
    storeName: storeName,
    ownerPhone: ownerPhone,
    ownerPhoneCore: ownerPhoneCore,
    address: 'الصويرة - فلكة كسار - مجاور البريد',
  );

  static const EdenPrintingStore alghaithAds = EdenPrintingStore(
    id: 'alghaith_ads',
    storeName: 'مطبعة الغيث للأعلانات',
    ownerPhone: '9647750853104',
    ownerPhoneCore: '7750853104',
    description: 'للدعاية والاعلان',
    kindLabel: 'دعاية وإعلان',
  );

  static const EdenPrintingStore abdullahLibrary = EdenPrintingStore(
    id: 'abdullah_library',
    storeName: 'مكتبة عبدالله',
    ownerPhone: '9647744009992',
    ownerPhoneCore: '7744009992',
    description: 'للطباعة والاستنساخ',
    coverImageAsset: 'assets/images/print_abdullah_library.png',
    headerImageAsset: 'assets/images/print_abdullah_library.png',
    address: 'الصويرة - شارع ام وليد - مجاور افران الوليد',
    kindLabel: 'مكتبة',
  );

  /// ترتيب العرض الثابت في قسم مطابع وإعلانات.
  static const List<EdenPrintingStore> pinnedStores = [
    jannatAden,
    alghaithAds,
    abdullahLibrary,
  ];

  static String digitsOnly(String? phone) =>
      (phone ?? '').replaceAll(RegExp(r'\D'), '');

  static EdenPrintingStore? storeById(String? id) {
    final key = (id ?? '').trim();
    if (key.isEmpty) return null;
    for (final store in pinnedStores) {
      if (store.id == key) return store;
    }
    return null;
  }

  static EdenPrintingStore? storeForPhone(String? phone) {
    for (final store in pinnedStores) {
      if (store.isOwnerPhone(phone)) return store;
    }
    return null;
  }

  static EdenPrintingStore? storeForProfile(Map<String, dynamic>? profile) {
    if (profile == null) return null;
    final pinId = profile['__eden_printing_pin_id__']?.toString().trim();
    final byId = storeById(pinId);
    if (byId != null) return byId;
    if (profile['__eden_printing_pinned__'] == true) return jannatAden;
    return storeForPhone(
      profile['phone']?.toString() ??
          profile['merchant_phone']?.toString() ??
          profile['merchantPhone']?.toString(),
    );
  }

  static bool isOwnerPhone(String? phone) => storeForPhone(phone) != null;

  static bool isOwnerPhoneForStore(String? phone, EdenPrintingStore store) =>
      store.isOwnerPhone(phone);

  static bool isPinnedStore(Map<String, dynamic>? profile) =>
      storeForProfile(profile) != null;

  /// بطاقة ثابتة لمطبعة مثبتة.
  static Map<String, dynamic> pinnedStoreBundle(EdenPrintingStore store) {
    return {
      'profile': <String, dynamic>{
        '__eden_printing_pin_id__': store.id,
        if (store.id == jannatAden.id) '__eden_printing_pinned__': true,
        'phone': store.ownerPhone,
        'store_name': store.storeName,
        'name': store.storeName,
        'primary_service_id': categoryId,
        'is_open': true,
        'cover_image_url': store.coverImageAsset,
        'description': store.description,
        if (store.address.isNotEmpty) 'address': store.address,
      },
      'products': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': '__eden_printing_pinned_${store.id}__',
          'category': categoryId,
          'is_available': true,
        },
      ],
    };
  }

  static List<Map<String, dynamic>> pinStoresInOrder(
    List<Map<String, dynamic>> stores,
  ) {
    final pinnedById = <String, Map<String, dynamic>>{};
    final rest = <Map<String, dynamic>>[];
    for (final store in stores) {
      final profile = store['profile'];
      if (profile is Map) {
        final config = storeForProfile(Map<String, dynamic>.from(profile));
        if (config != null) {
          pinnedById.putIfAbsent(config.id, () => Map<String, dynamic>.from(store));
          continue;
        }
      }
      rest.add(store);
    }

    final ordered = <Map<String, dynamic>>[];
    for (final config in pinnedStores) {
      ordered.add(pinnedById[config.id] ?? pinnedStoreBundle(config));
    }
    return [...ordered, ...rest];
  }

  /// @deprecated استخدم [pinStoresInOrder].
  static List<Map<String, dynamic>> pinStoreFirst(
    List<Map<String, dynamic>> stores,
  ) =>
      pinStoresInOrder(stores);

  static String whatsappMessageForSample({
    required String storeName,
    required String name,
    required String description,
  }) {
    final buffer = StringBuffer()
      ..writeln('السلام عليكم،')
      ..writeln('أريد الاستفسار عن نموذج عمل من $storeName:')
      ..writeln('الاسم: $name');
    final desc = description.trim();
    if (desc.isNotEmpty) {
      buffer.writeln('الوصف: $desc');
    }
    buffer.write('أرجو تزويدي بالتفاصيل والسعر.');
    return buffer.toString();
  }
}
