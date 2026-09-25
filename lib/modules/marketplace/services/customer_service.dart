import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/catalog/marketplace_stats.dart';
import '../../../core/data/iraq_admin_areas.dart';
import '../../../core/storage/catalog_cache.dart';
import '../../../services/supabase_service.dart';
import '../../../services/image_storage_service.dart';
import '../../../models/app_models.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../utils/extensions.dart';
import '../../../core/utils/phone_utils.dart';

class CustomerService extends ChangeNotifier {
  // ── Customer identity state ────────────────────────────────────
  String _customerName = '';
  String _customerPhone = '';
  String _customerAddress = '';
  String _customerGovernorate = '';
  String _customerDistrict = '';
  String _customerLocality = '';
  double? _customerLatitude;
  double? _customerLongitude;
  String? _customerAvatarBase64;

  // ── Catalog & marketplace state ────────────────────────────────
  List<ListItem> _catalogItems = [];
  DateTime? _lastCatalogFetch;
  MarketplaceStatsSnapshot? _marketplaceStats;
  bool _marketplaceStatsLoading = false;

  // ── Orders, cart & favorites state ─────────────────────────────
  List<ActiveOrder> _orders = [];
  List<CartItem> _cart = [];
  final Set<String> _favoriteItemIds = <String>{};

  // ── Cross-domain state (set by AppProvider) ────────────────────
  String? _authPhone;
  String? _userRole;
  Map<String, dynamic>? _merchantStore;
  List<ListItem> _items = [];
  bool _skippedCustomerSetup = false;

  // ── Getters ─────────────────────────────────────────────────────
  String get customerName => _customerName;
  String get customerPhone => _customerPhone;
  String get customerAddress => _customerAddress;
  String get customerGovernorate => _customerGovernorate;
  String get customerDistrict => _customerDistrict;
  String get customerLocality => _customerLocality;
  double? get customerLatitude => _customerLatitude;
  double? get customerLongitude => _customerLongitude;
  String? get customerAvatarBase64 =>
      ImageStorageService.normalizeImageRef(_customerAvatarBase64);
  String? get customerAvatarUrl => customerAvatarBase64;
  bool get skippedCustomerSetup => _skippedCustomerSetup;

  bool get isCustomer => _userRole == 'customer';
  bool get isMerchant => _userRole == 'merchant';

  List<ListItem> get catalogItems => List<ListItem>.unmodifiable(_catalogItems);
  MarketplaceStatsSnapshot? get marketplaceStats => _marketplaceStats;
  bool get marketplaceStatsLoading => _marketplaceStatsLoading;
  List<ActiveOrder> get orders => List<ActiveOrder>.unmodifiable(_orders);
  List<CartItem> get cart => _cart;

  String get merchantStoreName =>
      MerchantProfileFields.storeNameOrEmpty(_merchantStore);
  double? get merchantLatitude =>
      _toDoubleValue(_merchantStore?['latitude']) ??
      _toDoubleValue(_merchantStore?['lat']);
  double? get merchantLongitude =>
      _toDoubleValue(_merchantStore?['longitude']) ??
      _toDoubleValue(_merchantStore?['lng']);
  String get merchantPhone =>
      (_merchantStore?['phone'] as String?)?.trim() ?? '';
  String get merchantOpenTime =>
      MerchantProfileFields.timeFromMap(_merchantStore, isOpen: true);
  String get merchantCloseTime =>
      MerchantProfileFields.timeFromMap(_merchantStore, isOpen: false);
  bool get isMerchantStoreOpen => MerchantProfileFields.boolValue(
      _merchantStore?['isOpen'] ?? _merchantStore?['is_open'],
      fallback: true);
  bool get hasCompletedMerchantProfile =>
      _merchantStore != null && merchantStoreName.isNotEmpty;

  int get customerActiveOrdersCount => _orders
      .where(
        (order) =>
            order.statusKey != 'completed' &&
            order.statusKey != 'rejected' &&
            order.statusKey != 'cancelled',
      )
      .length;

  bool get hasCompletedCustomerProfile {
    final cp = _customerPhone.trim();
    if (cp.isEmpty && (_authPhone == null || _authPhone!.trim().isEmpty)) {
      return false;
    }
    if (hasCompletedMerchantProfile) return true;
    if (_customerName.trim().isEmpty) return false;
    // حساب قديم بدون منطقة — يُعتبر مكتملاً (يُعبَّأ لاحقاً كالصويرة من السيرفر)
    if (_customerGovernorate.trim().isEmpty &&
        _customerDistrict.trim().isEmpty &&
        _customerLocality.trim().isEmpty) {
      return true;
    }
    return _customerGovernorate.trim().isNotEmpty &&
        _customerDistrict.trim().isNotEmpty &&
        _customerLocality.trim().isNotEmpty;
  }

  // ── Cross-domain setters ──────────────────────────────────────
  void updateCustomerPhone(String phone) => _customerPhone = phone;
  void updateAuthPhone(String? phone) => _authPhone = phone;
  void updateUserRole(String? role) => _userRole = role;
  void updateMerchantStore(Map<String, dynamic>? store) =>
      _merchantStore = store;
  void updateItems(List<ListItem> items) => _items = items;

  /// يُطبَّق بعد استعادة الجلسة من السيرفر أو من النسخة المحلية،
  /// يملأ بيانات الملف الشخصي دون حفظ remote جديد.
  void applyRestoredProfile({
    String? name,
    String? phone,
    String? address,
    String? governorate,
    String? district,
    String? locality,
    double? latitude,
    double? longitude,
    String? avatarBase64,
  }) {
    if (name != null && name.trim().isNotEmpty) _customerName = name.trim();
    if (phone != null && phone.trim().isNotEmpty) _customerPhone = phone.trim();
    if (address != null && address.trim().isNotEmpty) {
      final cleaned = address.trim();
      // تجاهل رقم الهاتف إن وُضع بالخطأ في حقل العنوان
      if (!PhoneUtils.looksLikePhoneNumber(cleaned) &&
          !PhoneUtils.overlap(cleaned, _customerPhone)) {
        _customerAddress = cleaned;
      }
    }
    if (governorate != null && governorate.trim().isNotEmpty) {
      _customerGovernorate = governorate.trim();
    }
    if (district != null && district.trim().isNotEmpty) {
      _customerDistrict = district.trim();
    }
    if (locality != null && locality.trim().isNotEmpty) {
      _customerLocality = locality.trim();
    }
    if (_customerGovernorate.isEmpty ||
        _customerDistrict.isEmpty ||
        _customerLocality.isEmpty) {
      final inferred = IraqAdminAreas.inferSelectableFromText(_customerAddress);
      if (inferred != null) {
        _customerGovernorate = inferred.governorate ?? _customerGovernorate;
        _customerDistrict = inferred.district ?? _customerDistrict;
        _customerLocality = inferred.locality ?? _customerLocality;
      }
    }
    if (latitude != null) _customerLatitude = latitude;
    if (longitude != null) _customerLongitude = longitude;
    if (avatarBase64 != null && avatarBase64.trim().isNotEmpty) {
      _customerAvatarBase64 = avatarBase64;
    }
    notifyListeners();
  }

  // ── Customer profile methods ──────────────────────────────────
  Future<void> updateCustomerProfile({
    String? name,
    String? phone,
    String? address,
    String? governorate,
    String? district,
    String? locality,
    double? latitude,
    double? longitude,
    String? avatarBase64,
  }) async {
    if (name != null && name.trim().isNotEmpty) {
      _customerName = name.trim();
    }
    if (phone != null && phone.trim().isNotEmpty) {
      _customerPhone = _normalizeStoredPhone(phone);
    }
    if (address != null && address.trim().isNotEmpty) {
      final cleaned = address.trim();
      if (!PhoneUtils.looksLikePhoneNumber(cleaned) &&
          !PhoneUtils.overlap(cleaned, _customerPhone)) {
        _customerAddress = cleaned;
      }
    }
    if (governorate != null) _customerGovernorate = governorate.trim();
    if (district != null) _customerDistrict = district.trim();
    if (locality != null) _customerLocality = locality.trim();
    if (latitude != null && latitude.isFinite) _customerLatitude = latitude;
    if (longitude != null && longitude.isFinite) _customerLongitude = longitude;
    if (avatarBase64 != null) {
      _customerAvatarBase64 =
          ImageStorageService.normalizeImageRef(avatarBase64);
    }

    notifyListeners();
    await _persistLocalBackup();

    if (_authPhone != null && _authPhone!.isNotEmpty) {
      try {
        final phoneId = _normalizeStoredPhone(_authPhone!);
        debugPrint('RESTORE_LOG: Force saving profile for $phoneId');

        await SupabaseService.saveAppUser(
          phoneId,
          fullName: _customerName,
          avatarBase64: _customerAvatarBase64,
          role: _userRole,
        );

        await SupabaseService.saveCustomerProfile(phoneId, {
          'display_name': _customerName,
          'address': _customerAddress,
          'governorate': _customerGovernorate,
          'district': _customerDistrict,
          'locality': _customerLocality,
          'latitude': _customerLatitude,
          'longitude': _customerLongitude,
          ...ImageStorageService.customerAvatarFields(_customerAvatarBase64),
        });
        await _persistLocalBackup();

        debugPrint('RESTORE_LOG: Profile saved successfully.');
      } catch (error) {
        debugPrint('RESTORE_LOG: Failed to save profile: $error');
        rethrow;
      }
    }
  }

  void skipCustomerSetup() {
    _skippedCustomerSetup = true;
    notifyListeners();
  }

  void applySkippedSetupFromRemote() {
    _skippedCustomerSetup = true;
    notifyListeners();
  }

  Map<String, dynamic> _buildRemoteState() => const {};

  bool isFavoriteId(String id) => _favoriteItemIds.contains(id);

  void toggleFavorite(String id) {
    final target = isCustomer ? _catalogItems : _items;
    final index = target.indexWhere((item) => item.id == id);
    if (index != -1) {
      toggleFavoriteItem(target[index]);
      return;
    }

    if (!_favoriteItemIds.contains(id)) return;
    _favoriteItemIds.remove(id);
    if (_authPhone != null && _authPhone!.isNotEmpty) {
      unawaited(SupabaseService.saveCustomerFavorite(
        _authPhone!,
        id,
        isFavorite: false,
      ));
    }
    notifyListeners();
  }

  void toggleFavoriteItem(ListItem item) {
    final target = isCustomer ? _catalogItems : _items;
    final id = item.id;
    final index = target.indexWhere((entry) => entry.id == id);
    final currentlyFavorite =
        index != -1 ? target[index].isFavorite : _favoriteItemIds.contains(id);
    final nextFavorite = !currentlyFavorite;

    if (index == -1) {
      if (isCustomer) {
        _catalogItems.add(item.copyWith(isFavorite: nextFavorite));
      }
    } else {
      target[index].isFavorite = nextFavorite;
    }
    // حدّث الكائن المعروض في الشاشات التي تحمّل القائمة محلياً (FutureBuilder).
    item.isFavorite = nextFavorite;

    if (nextFavorite) {
      _favoriteItemIds.add(id);
    } else {
      _favoriteItemIds.remove(id);
    }

    if (_authPhone != null && _authPhone!.isNotEmpty) {
      unawaited(SupabaseService.saveCustomerFavorite(
        _authPhone!,
        id,
        isFavorite: nextFavorite,
      ));
    }
    notifyListeners();
  }

  void toggleFavoriteStoreProduct(
    Map<String, dynamic> product,
    Map<String, dynamic> profile,
  ) {
    toggleFavoriteItem(listItemFromStoreProduct(product, profile));
  }

  ListItem listItemFromStoreProduct(
    Map<String, dynamic> product,
    Map<String, dynamic> profile,
  ) {
    final internalPhone =
        MerchantProfileFields.merchantInternalContactPhone(profile);
    final row = Map<String, dynamic>.from(product)
      ..['merchant_phone'] = internalPhone.isNotEmpty
          ? internalPhone
          : profile['phone']?.toString()
      ..['merchant_store_name'] = profile['store_name']?.toString() ?? ''
      ..['merchant_address'] = MerchantProfileFields.addressFromMap(profile)
      ..['merchant_open_time'] =
          MerchantProfileFields.timeFromMap(profile, isOpen: true)
      ..['merchant_close_time'] =
          MerchantProfileFields.timeFromMap(profile, isOpen: false)
      ..['merchant_latitude'] =
          profile['latitude'] ?? profile['lat'] ?? profile['merchant_latitude']
      ..['merchant_longitude'] = profile['longitude'] ??
          profile['lng'] ??
          profile['merchant_longitude']
      ..['merchant_open_time'] = profile['open_time']?.toString()
      ..['merchant_close_time'] = profile['close_time']?.toString()
      ..['merchant_is_open'] = profile['is_open']
      ..['merchant_is_frozen'] = profile['is_frozen']
      ..['merchant_rate_per_km'] =
          profile['rate_per_km'] ?? profile['ratePerKm'];
    final item = _listItemFromCatalogRow(row);
    final primaryService = profile['primary_service_id']?.toString() ?? '';
    final serviceIds = profile['service_ids'];
    bool isBazar = primaryService == 'bazar_ghaith';
    if (!isBazar && serviceIds is List) {
      isBazar = serviceIds.map((e) => e.toString()).contains('bazar_ghaith');
    }
    return item.copyWith(
      category: isBazar ? 'bazar_ghaith' : item.category,
      isFavorite: _favoriteItemIds.contains(item.id),
    );
  }

  // ── Catalog ────────────────────────────────────────────────────
  Future<void> refreshCustomerCatalog({bool force = false}) async {
    if (!SupabaseService.isConfigured) return;

    if (!force &&
        _lastCatalogFetch != null &&
        DateTime.now().difference(_lastCatalogFetch!) <
            const Duration(minutes: 5)) {
      return;
    }

    try {
      final rows = await SupabaseService.loadCatalog();
      if (rows.isNotEmpty) {
        final newItems = rows
            .map(_listItemFromCatalogRow)
            .where(
              (item) => item.isApproved && (item.merchantIsOpen ?? true),
            )
            .toList();

        _catalogItems = newItems;
        _lastCatalogFetch = DateTime.now();
        unawaited(CatalogCache.writeCatalog(rows));
      } else {
        _catalogItems = _buildLocalCatalogFallback();
      }
      _applyFavoriteSelections();
      notifyListeners();
    } catch (error) {
      debugPrint('CATALOG_LOAD_ERROR: $error');
      if (_catalogItems.isEmpty) {
        _catalogItems = _buildLocalCatalogFallback();
        _applyFavoriteSelections();
        notifyListeners();
      }
    }
  }

  Future<void> refreshMarketplaceStats({bool force = false}) async {
    if (!SupabaseService.isConfigured) return;
    if (_marketplaceStatsLoading) return;
    if (!force &&
        _marketplaceStats != null &&
        _marketplaceStats!.updatedAt != null &&
        DateTime.now().difference(_marketplaceStats!.updatedAt!) <
            const Duration(minutes: 3)) {
      return;
    }
    _marketplaceStatsLoading = true;
    notifyListeners();
    try {
      final row = await SupabaseService.loadMarketplaceStats();
      _marketplaceStats = MarketplaceStatsSnapshot.fromMap(row);
    } catch (error) {
      debugPrint('MARKETPLACE_STATS_ERROR: $error');
    } finally {
      _marketplaceStatsLoading = false;
      notifyListeners();
    }
  }

  ListItem catalogItemFromRow(Map<String, dynamic> row) {
    final item = _listItemFromCatalogRow(row);
    return item.copyWith(isFavorite: _favoriteItemIds.contains(item.id));
  }

  List<ListItem> searchCatalogItems(String query) {
    final orderable = _catalogItems.where(
      (item) => MarketplaceCatalog.usesShoppingCart(item.category),
    );
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return List<ListItem>.unmodifiable(orderable);
    }
    return orderable.where((item) {
      return item.nameAr.toLowerCase().contains(normalized) ||
          item.nameEn.toLowerCase().contains(normalized) ||
          item.category.toLowerCase().contains(normalized) ||
          (item.merchantStoreName ?? '').toLowerCase().contains(normalized);
    }).toList();
  }

  // ── Catalog helpers ──────────────────────────────────────────
  List<ListItem> _buildLocalCatalogFallback() {
    if (_items.isEmpty) return <ListItem>[];
    final fallbackPhone = _normalizeStoredPhone(
      _authPhone ?? _customerPhone,
    );
    final fallbackStoreName = merchantStoreName;
    final fallbackLat = merchantLatitude;
    final fallbackLng = merchantLongitude;
    final fallbackOpenTime = merchantOpenTime;
    final fallbackCloseTime = merchantCloseTime;
    final fallbackIsOpen = isMerchantStoreOpen;
    return _items
        .where((item) => item.isAvailable)
        .map((item) => item.copyWith(
              merchantPhone: item.merchantPhone?.trim().isNotEmpty == true
                  ? item.merchantPhone
                  : (fallbackPhone.isNotEmpty ? fallbackPhone : null),
              merchantStoreName: (item.merchantStoreName ?? '')
                      .trim()
                      .isNotEmpty
                  ? item.merchantStoreName
                  : (fallbackStoreName.isNotEmpty ? fallbackStoreName : null),
              merchantLatitude: item.merchantLatitude ?? fallbackLat,
              merchantLongitude: item.merchantLongitude ?? fallbackLng,
              merchantOpenTime: item.merchantOpenTime ?? fallbackOpenTime,
              merchantCloseTime: item.merchantCloseTime ?? fallbackCloseTime,
              merchantIsOpen: item.merchantIsOpen ?? fallbackIsOpen,
            ))
        .toList();
  }

  void _applyFavoriteSelections() {
    final target = isCustomer ? _catalogItems : _items;
    if (target.isEmpty) return;
    for (final item in target) {
      item.isFavorite = _favoriteItemIds.contains(item.id);
    }
  }

  ListItem _listItemFromCatalogRow(Map<String, dynamic> row) {
    return _listItemFromProductRow(row).copyWith(
      merchantPhone:
          row['merchant_phone']?.toString() ?? row['phone']?.toString(),
      merchantWhatsApp: row['merchant_customer_whatsapp']?.toString() ??
          row['merchant_whatsapp']?.toString(),
      merchantShowPhoneToCustomers:
          row['merchant_show_phone_to_customers'] is bool
              ? row['merchant_show_phone_to_customers'] as bool
              : null,
      merchantShowWhatsAppToCustomers:
          row['merchant_show_whatsapp_to_customers'] is bool
              ? row['merchant_show_whatsapp_to_customers'] as bool
              : null,
      merchantStoreName: row['merchant_store_name']?.toString() ?? '',
      address:
          row['merchant_address']?.toString() ?? row['address']?.toString(),
      merchantLatitude: _toDoubleValue(row['merchant_latitude']) ??
          _toDoubleValue(row['latitude']),
      merchantLongitude: _toDoubleValue(row['merchant_longitude']) ??
          _toDoubleValue(row['longitude']),
      merchantOpenTime: MerchantProfileFields.formatTimeDisplay(
        row['merchant_open_time'] ?? row['open_time'],
      ),
      merchantCloseTime: MerchantProfileFields.formatTimeDisplay(
        row['merchant_close_time'] ?? row['close_time'],
      ),
      merchantIsOpen: row['merchant_is_open'] is bool
          ? row['merchant_is_open'] as bool
          : (row['merchant_is_open']?.toString().toLowerCase() == 'true'
              ? true
              : null),
      merchantIsFrozen: row['merchant_is_frozen'] is bool
          ? row['merchant_is_frozen'] as bool
          : (row['merchant_is_frozen']?.toString().toLowerCase() == 'true'
              ? true
              : null),
      merchantRatePerKm: () {
        final raw = row['merchant_rate_per_km'] ??
            row['rate_per_km'] ??
            row['ratePerKm'];
        if (raw is num && raw > 0) return raw.toInt();
        return int.tryParse('$raw');
      }(),
    );
  }

  ListItem _listItemFromProductRow(Map<String, dynamic> row) {
    return ListItem(
      id: row['id']?.toString() ?? '',
      nameAr: row['name_ar']?.toString() ?? '',
      nameEn: row['name_en']?.toString() ?? '',
      descriptionAr: row['description_ar']?.toString() ?? '',
      descriptionEn: row['description_en']?.toString() ?? '',
      price: _resolveProductPrice(row),
      rating: (row['rating'] as num?)?.toDouble(),
      timesOrdered: (row['timesOrdered'] as num?)?.toInt() ??
          (row['times_ordered'] as num?)?.toInt() ??
          0,
      category: row['category']?.toString() ?? 'restaurant',
      originalCategory: row['category']?.toString() ?? 'restaurant',
      subCategory: row['sub_category']?.toString(),
      sectionId: row['section_id']?.toString() ?? row['sectionId']?.toString(),
      categoryLabelAr: row['category_label_ar']?.toString() ?? '',
      categoryLabelEn: row['category_label_en']?.toString() ?? '',
      image: row['image']?.toString() ?? '',
      imageBase64: ImageStorageService.resolveDisplayImage(
        imageBase64: row['image_base64']?.toString(),
        image: row['image']?.toString(),
        imageUrl: row['image_url']?.toString(),
      ),
      galleryImagesBase64: () {
        final raw = row['gallery_images_base64'];
        if (raw is List) {
          return raw
              .map((entry) => entry?.toString().trim() ?? '')
              .where((entry) => entry.isNotEmpty)
              .toList();
        }
        return const <String>[];
      }(),
      isFavorite: row['is_favorite'] as bool? ?? false,
      avgPriceLabelAr: row['avg_price_label_ar']?.toString() ?? '',
      avgPriceLabelEn: row['avg_price_label_en']?.toString() ?? '',
      actionLabelAr: row['action_label_ar']?.toString() ?? '',
      actionLabelEn: row['action_label_en']?.toString() ?? '',
      address: row['address']?.toString(),
      neighborhood: row['neighborhood']?.toString(),
      facade: row['facade']?.toString(),
      bedrooms: (row['bedrooms'] as num?)?.toInt(),
      bathrooms: (row['bathrooms'] as num?)?.toInt(),
      areaSquareMeter: (row['area_square_meter'] as num?)?.toInt(),
      floorCount: (row['floor_count'] as num?)?.toInt(),
      listingMode: row['listing_mode']?.toString(),
      prepMinutes: (row['prep_minutes'] as num?)?.toInt(),
      stockQuantity: (row['stock_quantity'] as num?)?.toInt() ??
          (row['stockQuantity'] as num?)?.toInt(),
      isAvailable: row['is_available'] as bool? ?? true,
      isApproved: (row['is_approved'] as bool?) ??
          (row['isApproved'] as bool?) ??
          false,
      approvalStatus:
          (row['approval_status'] ?? row['approvalStatus'])?.toString(),
      rejectionMessageAr:
          (row['rejection_message_ar'] ?? row['rejectionMessageAr'])
              ?.toString(),
      carYear: () {
        final direct = (row['car_year'] as num?)?.toInt() ??
            (row['carYear'] as num?)?.toInt();
        if (direct != null) return direct;
        final parsed = _parseCarMetaFromDescription(
          row['description_ar']?.toString() ?? '',
        );
        return int.tryParse(parsed.year);
      }(),
      carColor: () {
        final direct =
            row['car_color']?.toString() ?? row['carColor']?.toString();
        if (direct != null && direct.trim().isNotEmpty) return direct.trim();
        return _parseCarMetaFromDescription(
          row['description_ar']?.toString() ?? '',
        ).color;
      }(),
      paymentMethod: () {
        final direct = row['payment_method']?.toString() ??
            row['paymentMethod']?.toString();
        if (direct != null && direct.trim().isNotEmpty) return direct.trim();
        return _parseCarMetaFromDescription(
          row['description_ar']?.toString() ?? '',
        ).payment;
      }(),
    );
  }

  ({String year, String color, String payment}) _parseCarMetaFromDescription(
    String raw,
  ) {
    var year = '';
    var color = '';
    var payment = '';
    for (final line in raw.split('\n')) {
      final t = line.trim();
      if (t.startsWith('السنة:')) {
        year = t.substring('السنة:'.length).trim();
      } else if (t.startsWith('اللون:')) {
        color = t.substring('اللون:'.length).trim();
      } else if (t.startsWith('طريقة البيع:')) {
        payment = t.substring('طريقة البيع:'.length).trim();
      }
    }
    return (year: year, color: color, payment: payment);
  }

  Future<void> _persistCustomerOrder(ActiveOrder order) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;
    await SupabaseService.saveCustomerOrder(phone, order);
  }

  Future<void> _persistLocalBackup() async {}

  // ── Utility methods ─────────────────────────────────────────────
  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String _normalizeStoredPhone(String phone) => PhoneUtils.normalize(phone);

  double? _toDoubleValue(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  int _toIntValue(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '') ?? 0;
  }

  int _resolveProductPrice(Map<String, dynamic> row) => parseProductPrice(row);
}
