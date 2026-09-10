import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/catalog/food_venue_types.dart';
import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/eden_printing.dart';
import '../../../core/storage/catalog_cache.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../providers/customer_provider_context.dart';
import '../restaurant_publish_flow.dart';
import '../beauty_publish_flow.dart';
import '../shopping_product_publish_flow.dart';
import '../printing_publish_flow.dart';
import 'customer_store_shell.dart';
import 'my_customer_beauty_screen.dart';
import '../services/customer_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/guest_gate.dart';
import '../../../services/image_storage_service.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import 'shopping_shared_widgets.dart';
import 'service_provider_detail_screen.dart';
import 'shopping_store_menu_screen.dart';
import 'eden_printing_screen.dart';

enum _StoreSortMode { defaults, nearest, rating, newest }

class ShoppingStoresScreen extends StatefulWidget {
  final ServiceCategory? subCategory;
  final MerchantStoreKind storeKind;
  final String? serviceId;
  final String? productCategory;
  final String? titleAr;
  final String? subtitleAr;
  final bool showCuisineFilters;
  final bool hideBack;

  /// مثال: product | global_shopping | restaurant
  final String? marketplaceCategory;

  /// تصفية البازار: all | restaurant | shopping
  final String? bazaarKindFilter;

  const ShoppingStoresScreen({
    super.key,
    this.subCategory,
    this.storeKind = MerchantStoreKind.shopping,
    this.serviceId,
    this.productCategory,
    this.marketplaceCategory,
    this.titleAr,
    this.subtitleAr,
    this.showCuisineFilters = false,
    this.hideBack = false,
    this.bazaarKindFilter,
  });

  @override
  State<ShoppingStoresScreen> createState() => _ShoppingStoresScreenState();
}

class _ShoppingStoresScreenState extends State<ShoppingStoresScreen> {
  static const int _initialPageSize = 4;
  static const int _pageSize = 4;

  List<Map<String, dynamic>> _stores = const [];
  Object? _storesLoadError;
  bool _isLoadingStores = true;
  String _selectedFilter = FoodVenueTypes.filterAll;
  String _selectedCuisineFilter = FoodVenueTypes.filterAll;
  String _selectedDoctorSpecialty = 'الكل';
  String _bazaarKindFilter = '';
  bool _openNowOnly = false;
  _StoreSortMode _sortMode = _StoreSortMode.defaults;
  int _visibleCount = _initialPageSize;
  bool _isLoadingMore = false;
  final ScrollController _scrollController = ScrollController();

  bool _hasMyBeautyListing = false;
  bool _hasMyShoppingStore = false;
  bool _hasMyRestaurant = false;
  bool _hasMyPrintingStore = false;

  final List<String> _filters = FoodVenueTypes.venueFilterOptions;

  bool get _isEdenPrintingChannel {
    final serviceId = widget.serviceId?.trim() ?? '';
    final channel = widget.marketplaceCategory?.trim() ?? '';
    return serviceId == EdenPrinting.categoryId ||
        channel == EdenPrinting.categoryId;
  }

  List<Map<String, dynamic>> _normalizeStoresForChannel(
    List<Map<String, dynamic>> stores,
  ) {
    final openStores = stores.where((store) {
      final profile = _asStoreProfile(store);
      final raw = profile['is_open'] ?? profile['isOpen'];
      if (raw is bool) return raw;
      final normalized = raw?.toString().trim().toLowerCase();
      return normalized != 'false' && normalized != '0';
    }).toList();
    if (!_isEdenPrintingChannel) return openStores;
    return EdenPrinting.pinStoresInOrder(openStores);
  }

  /// يضمن وجود خريطة ملف حتى لو رجع الخادم المتجر بشكل مسطّح بدون profile.
  Map<String, dynamic> _asStoreProfile(Map store) {
    final raw = store['profile'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return Map<String, dynamic>.from(store);
  }

  bool get _isRestaurantsSection =>
      widget.storeKind == MerchantStoreKind.restaurant && !_isBazaarChannel;

  bool get _isShoppingStoresSection =>
      widget.storeKind == MerchantStoreKind.shopping &&
      !_isBazaarChannel &&
      !_isContactOnlyService;

  bool get _isBeautyProvidersSection {
    final serviceId = widget.serviceId?.trim() ?? '';
    final channel = widget.marketplaceCategory?.trim() ?? '';
    return !_isBazaarChannel &&
        (serviceId == 'beauty' || channel == 'beauty');
  }

  bool get _usesTealStoreHeader =>
      _isRestaurantsSection ||
      _isShoppingStoresSection ||
      _isBeautyProvidersSection;

  bool get _showShoppingStyleFilterChips =>
      (_isShoppingStoresSection || _isBeautyProvidersSection) &&
      !_isDoctorsBrowse;

  /// فلاتر القائمة المعتمدة للصيدليات/الصالونات/المطابع: الكل · مفتوح الآن · قريب منك
  bool get _usesNearbyOpenChips =>
      _isPharmacyLikeBrowse || _isSalonBrowse || _isEdenPrintingChannel;

  bool get _showPracticalFilters =>
      !_isContactOnlyService &&
      !_isRestaurantsSection &&
      !_isShoppingStoresSection &&
      !_isBeautyProvidersSection &&
      (widget.storeKind == MerchantStoreKind.restaurant ||
          widget.showCuisineFilters ||
          widget.storeKind == MerchantStoreKind.shopping);

  final List<Map<String, String>> _bazaarFilters = [
    {'label': 'الكل', 'key': 'all', 'icon': 'all'},
    {'label': 'مطاعم وكافيهات', 'key': 'restaurant', 'icon': 'restaurant'},
    {'label': 'متاجر', 'key': 'shopping', 'icon': 'shopping'},
  ];

  bool get _isShoppingProductPublishBrowse {
    final serviceId = widget.serviceId?.trim() ?? '';
    final channel = widget.marketplaceCategory?.trim() ?? '';
    return !_isBazaarChannel &&
        widget.storeKind == MerchantStoreKind.shopping &&
        (serviceId == 'product' || channel == 'product') &&
        (widget.subCategory?.id.trim().isNotEmpty ?? false);
  }

  /// نشر/إدارة مطعم — قسم المطاعم فقط (البازار له زر نشر موحّد).
  bool get _showRestaurantCustomerPublishCta => _isRestaurantsSection;

  /// نشر منتج تسوق من قسم فرعي، أو زر النشر الموحّد في بازار الغيث.
  // بازار الغيث: لا أزرار نشر/إدارة للمستخدم — ظهور المتجر/المنتج في هذا
  // القسم يتحكم به الأدمن حصرياً من لوحة الإدارة (is_bazaar_member).
  bool get _showShoppingCustomerPublishCta => _isShoppingProductPublishBrowse;

  /// نشر/إدارة مطبعة من قسم مطابع وإعلانات.
  bool get _showPrintingCustomerPublishCta => _isEdenPrintingChannel;

  @override
  void initState() {
    super.initState();
    _bazaarKindFilter = widget.bazaarKindFilter ?? 'all';
    _seedRestaurantFiltersFromHub();
    unawaited(_bootstrapStores());
    unawaited(_refreshMyBeautyListingFlag());
    unawaited(_refreshMyShoppingStoreFlag());
    unawaited(_refreshMyRestaurantFlag());
    unawaited(_refreshMyPrintingStoreFlag());
  }

  /// عند الدخول من هب فرعي (مطاعم/كافيهات/مخابز) نُفعّل الشريحة المطابقة.
  void _seedRestaurantFiltersFromHub() {
    if (!_isRestaurantsSection) return;
    final subId = widget.subCategory?.id.trim() ?? '';
    if (subId.isEmpty) return;
    final venue = FoodVenueTypes.normalizeVenue(subId);
    if (venue == FoodVenueTypes.restaurants ||
        venue == FoodVenueTypes.cafes ||
        venue == FoodVenueTypes.bakeries) {
      _selectedFilter = venue;
      _selectedCuisineFilter = FoodVenueTypes.filterAll;
    }
  }

  String? get _beautyListingSubCategory {
    if (!_isBeautyCustomerPublishBrowse) return null;
    final id = widget.subCategory?.id.trim() ?? '';
    return id.isEmpty ? null : id;
  }

  String get _myBeautyListingsTitle {
    switch (_beautyListingSubCategory) {
      case 'أطباء وعيادات':
        return 'أطبائي وعياداتي';
      case 'صيدلية':
        return 'صيدلياتي';
      case 'مختبرات طبية':
        return 'مختبراتي';
      case 'صالون نسائي':
      case 'صالون رجالي':
        return 'صالوناتي';
      default:
        return 'منشوراتي';
    }
  }

  IconData get _myBeautyListingsIcon {
    switch (_beautyListingSubCategory) {
      case 'أطباء وعيادات':
        return Icons.medical_services_outlined;
      case 'صيدلية':
        return Icons.local_pharmacy_outlined;
      case 'مختبرات طبية':
        return Icons.biotech_outlined;
      case 'صالون نسائي':
      case 'صالون رجالي':
        return Icons.spa_outlined;
      default:
        return Icons.edit_note_rounded;
    }
  }

  Future<void> _refreshMyBeautyListingFlag() async {
    final sub = _beautyListingSubCategory;
    if (sub == null) return;
    try {
      final row = await SupabaseService.loadMyCustomerBeauty(subCategory: sub);
      if (!mounted) return;
      final hasListing = row != null &&
          ((row['id']?.toString().trim().isNotEmpty ?? false) ||
              (row['store_name']?.toString().trim().isNotEmpty ?? false) ||
              (row['storeName']?.toString().trim().isNotEmpty ?? false));
      setState(() => _hasMyBeautyListing = hasListing);
    } catch (_) {
      if (mounted) setState(() => _hasMyBeautyListing = false);
    }
  }

  Future<void> _refreshMyShoppingStoreFlag() async {
    if (!_isShoppingProductPublishBrowse && !_isBazaarChannel) return;
    try {
      final has = await SupabaseService.hasMyShoppingStore();
      if (!mounted) return;
      setState(() => _hasMyShoppingStore = has);
    } catch (_) {
      if (mounted) setState(() => _hasMyShoppingStore = false);
    }
  }

  Future<void> _refreshMyRestaurantFlag() async {
    if (!_isRestaurantsSection && !_isBazaarChannel) return;
    try {
      final row = await SupabaseService.loadMyCustomerRestaurant();
      if (!mounted) return;
      final has = row != null &&
          ((row['id']?.toString().trim().isNotEmpty ?? false) ||
              (row['store_name']?.toString().trim().isNotEmpty ?? false) ||
              (row['storeName']?.toString().trim().isNotEmpty ?? false) ||
              (row['name']?.toString().trim().isNotEmpty ?? false));
      setState(() => _hasMyRestaurant = has);
    } catch (_) {
      if (mounted) setState(() => _hasMyRestaurant = false);
    }
  }

  Future<void> _refreshMyPrintingStoreFlag() async {
    if (!_isEdenPrintingChannel) return;
    try {
      final has = await SupabaseService.hasMyPrintingStore();
      if (!mounted) return;
      setState(() => _hasMyPrintingStore = has);
    } catch (_) {
      if (mounted) setState(() => _hasMyPrintingStore = false);
    }
  }

  Future<MarketplaceSubCategory?> _pickShoppingSubCategoryForPublish() async {
    final subs = MarketplaceCatalog.shoppingSubCategories
        .where((s) => !MarketplaceCatalog.isAdultOnlyShoppingSubCategory(s.id))
        .toList();
    if (subs.isEmpty) return null;
    return showModalBottomSheet<MarketplaceSubCategory>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'اختر قسم المنتج',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.55,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: subs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final sub = subs[index];
                    return ListTile(
                      title: Text(
                        sub.titleAr,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => Navigator.of(sheetContext).pop(sub),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openShoppingProductPublish() async {
    String? subId = widget.subCategory?.id.trim();
    String? subTitle = widget.subCategory?.titleAr.trim();
    if (subId == null || subId.isEmpty) {
      final picked = await _pickShoppingSubCategoryForPublish();
      if (picked == null || !mounted) return;
      subId = picked.id;
      subTitle = picked.titleAr;
    }
    if (!mounted) return;
    final saved = await ShoppingProductPublishFlow.open(
      context,
      subCategoryId: subId,
      subCategoryTitleAr: subTitle,
    );
    if (saved == true && mounted) {
      unawaited(_refreshMyShoppingStoreFlag());
      unawaited(_bootstrapStores());
    }
  }

  /// من بازار الغيث: زر واحد → مطعم/كوفي أو منتج متجر.
  Future<void> _openBazaarUnifiedPublish() async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'ماذا تريد أن تنشر؟',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.restaurant_rounded),
                title: const Text(
                  'مطعم أو كوفي أو مخبز',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(sheetContext).pop('restaurant'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.shopping_bag_outlined),
                title: const Text(
                  'منتج متجر',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(sheetContext).pop('product'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (!mounted || kind == null) return;
    if (kind == 'restaurant') {
      final saved = await RestaurantPublishFlow.open(context);
      if (saved == true && mounted) {
        unawaited(_refreshMyRestaurantFlag());
        unawaited(_bootstrapStores());
      }
      return;
    }
    await _openShoppingProductPublish();
  }

  void _openMyBeautyListings() {
    final sub = _beautyListingSubCategory;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MyCustomerBeautyScreen(
          serviceSubCategoryFilter: sub,
          titleAr: sub == null ? 'منشوراتي — صحة وجمال' : _myBeautyListingsTitle,
        ),
      ),
    );
  }

  bool get _showHeaderMyListingsIcon =>
      _isRestaurantsSection ||
      _isShoppingStoresSection ||
      _isBeautyProvidersSection;

  IconData get _headerMyListingsIcon {
    if (_isRestaurantsSection) return Icons.restaurant_menu_rounded;
    if (_isShoppingStoresSection) return Icons.storefront_rounded;
    return _myBeautyListingsIcon;
  }

  String get _headerMyListingsTooltip {
    if (_isRestaurantsSection) return 'إدارة مطعمي';
    if (_isShoppingStoresSection) return 'إدارة متجري';
    return _myBeautyListingsTitle;
  }

  void _openHeaderMyListings() {
    if (_isRestaurantsSection) {
      if (!GuestGate.requireAccount(
        context,
        message: 'سجّل دخولك لإدارة مطعمك.',
      )) {
        return;
      }
      unawaited(CustomerStoreShell.open(context, mode: 'restaurant'));
      return;
    }
    if (_isShoppingStoresSection) {
      if (!GuestGate.requireAccount(
        context,
        message: 'سجّل دخولك لإدارة متجرك.',
      )) {
        return;
      }
      unawaited(CustomerStoreShell.open(context, mode: 'product'));
      return;
    }
    if (_isBeautyProvidersSection) {
      if (!GuestGate.requireAccount(
        context,
        message: 'سجّل دخولك لإدارة منشوراتك.',
      )) {
        return;
      }
      _openMyBeautyListings();
    }
  }

  Future<List<Map<String, dynamic>>> _loadStores() {
    if (widget.storeKind == MerchantStoreKind.restaurant) {
      return SupabaseService.loadRestaurantStores(
        subCategoryId: widget.subCategory?.id,
      );
    }
    final serviceId = widget.serviceId?.trim() ?? '';
    if (serviceId.isNotEmpty && serviceId != 'product') {
      return SupabaseService.loadServiceStores(
        serviceId: serviceId,
        productCategory: widget.productCategory,
        subCategoryId: widget.subCategory?.id,
        marketplaceCategory: widget.marketplaceCategory,
      );
    }
    return SupabaseService.loadShoppingStores(
      subCategoryId: widget.subCategory?.id,
    );
  }

  bool get _isContactOnlyService {
    const contactOnly = {'beauty', 'professionals', 'tourism'};
    final serviceId = widget.serviceId?.trim() ?? '';
    return contactOnly.contains(serviceId);
  }

  bool get _isDoctorsBrowse => widget.subCategory?.id == 'أطباء وعيادات';

  bool get _isPharmacyBrowse => widget.subCategory?.id == 'صيدلية';
  bool get _isLabBrowse => widget.subCategory?.id == 'مختبرات طبية';
  bool get _isPharmacyLikeBrowse => _isPharmacyBrowse || _isLabBrowse;

  bool get _isSalonBrowse {
    final id = widget.subCategory?.id ?? '';
    return id == 'صالون نسائي' || id == 'صالون رجالي';
  }

  bool get _isBeautyCustomerPublishBrowse {
    final id = widget.subCategory?.id ?? '';
    return widget.serviceId == 'beauty' &&
        (id == 'صيدلية' ||
            id == 'أطباء وعيادات' ||
            id == 'مختبرات طبية' ||
            id == 'صالون نسائي' ||
            id == 'صالون رجالي');
  }

  String get _storesCacheBucket {
    final parts = <String>[
      widget.storeKind.name,
      widget.serviceId?.trim() ?? '',
      widget.productCategory?.trim() ?? '',
      widget.marketplaceCategory?.trim() ?? '',
      widget.subCategory?.id.trim() ?? '',
    ];
    return parts
        .map((part) => part.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_'))
        .join('__');
  }

  Future<void> _bootstrapStores() async {
    final cached = await CatalogCache.readStoresBucket(_storesCacheBucket);
    if (!mounted) return;
    if (cached != null && cached.isNotEmpty) {
      setState(() {
        _stores = _normalizeStoresForChannel(cached);
        _storesLoadError = null;
        _isLoadingStores = false;
        _visibleCount = _initialPageSize;
      });
    }
    unawaited(_refreshStores(showLoading: cached == null || cached.isEmpty));
  }

  Future<void> _refreshStores({
    bool showLoading = false,
    bool resetPagination = false,
  }) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoadingStores = true;
        _storesLoadError = null;
        if (resetPagination) {
          _visibleCount = _initialPageSize;
        }
      });
    }
    try {
      final fresh = await _loadStores();
      if (!mounted) return;
      setState(() {
        _stores = _normalizeStoresForChannel(fresh);
        _storesLoadError = null;
        _isLoadingStores = false;
        if (resetPagination) {
          _visibleCount = _initialPageSize;
        } else {
          final filteredCount =
              _visibleStores(context.customerProvider).length;
          if (_visibleCount > filteredCount) {
            _visibleCount = filteredCount;
          }
        }
      });
      unawaited(CatalogCache.writeStoresBucket(_storesCacheBucket, fresh));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _storesLoadError = error;
        _isLoadingStores = false;
      });
    }
  }

  void _reloadStores() {
    unawaited(
      _refreshStores(
        showLoading: _stores.isEmpty,
        resetPagination: _stores.isEmpty,
      ),
    );
  }

  void _resetVisiblePage() {
    _visibleCount = _initialPageSize;
    _isLoadingMore = false;
  }

  void _loadMoreVisible(int totalFiltered) {
    if (_isLoadingMore || _visibleCount >= totalFiltered) return;
    setState(() => _isLoadingMore = true);
    // تأخير بسيط لإظهار مؤشر التحميل وتخفيف بناء الواجهة دفعة واحدة.
    Future<void>.delayed(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      setState(() {
        _visibleCount = (_visibleCount + _pageSize).clamp(0, totalFiltered);
        _isLoadingMore = false;
      });
    });
  }

  bool _onScrollNotification(ScrollNotification notification, int totalFiltered) {
    if (notification is! ScrollUpdateNotification) return false;
    final metrics = notification.metrics;
    if (metrics.pixels >= metrics.maxScrollExtent - 240) {
      _loadMoreVisible(totalFiltered);
    }
    return false;
  }

  bool get _isBazaarChannel =>
      widget.serviceId == 'bazar_ghaith' ||
      widget.marketplaceCategory == 'bazar_ghaith';

  /// هل هذا المتجر مطعم/كوفية؟ — يعتمد على الخدمة الأساسية أو وجود
  /// منتجات مطاعم فعلية، وليس مجرد وجود restaurant في service_ids
  /// (مثلاً متجر كوزمتيك قد يحوي service_id restaurant خطأً).
  bool _isRestaurantStore(Map store) {
    final profile = _asStoreProfile(store);
    final primary = profile['primary_service_id']?.toString() ?? '';
    if (primary == 'restaurant') return true;

    // قائمة مختصرة: الخادم يرسل hasRestaurantProducts بعد فحص المنتجات.
    final hint = store['hasRestaurantProducts'];
    if (hint is bool) return hint;

    final services = profile['service_ids'];
    final hasRestaurantService = services is List
        ? services.map((e) => e.toString()).contains('restaurant')
        : false;
    if (!hasRestaurantService) return false;

    // يشترط وجود منتجات من فئة المطاعم ليُعرض ضمن «مطاعم وكوفيات».
    final products = store['products'];
    if (products is List) {
      for (final item in products) {
        if (item is Map) {
          final cat =
              (item['category'] ?? item['service_id'] ?? '').toString();
          if (cat == 'restaurant') return true;
        }
      }
      return false;
    }
    return true;
  }

  bool _storeMatchesBazaarKind(Map store) {
    if (!_isBazaarChannel || _bazaarKindFilter == 'all') return true;
    final isRestaurant = _isRestaurantStore(store);
    if (_bazaarKindFilter == 'restaurant') return isRestaurant;
    return !isRestaurant;
  }

  bool _storeMatchesDoctorSpecialty(Map profile) {
    if (!_isDoctorsBrowse || _selectedDoctorSpecialty == 'الكل') return true;
    return MerchantProfileFields.specialties(
      Map<String, dynamic>.from(profile),
    ).contains(_selectedDoctorSpecialty);
  }

  String _restaurantCategoryFromProfile(Map profile) {
    final direct =
        profile['restaurantCategory'] ?? profile['restaurant_category'];
    return FoodVenueTypes.parseStoredVenue(
      restaurantCategory: direct?.toString(),
      serviceSubCategory: _serviceSubCategoryFromProfile(profile),
    ).venue;
  }

  String _serviceSubCategoryFromProfile(Map profile) {
    final direct =
        profile['serviceSubCategory'] ?? profile['service_sub_category'];
    final value = direct?.toString().trim() ?? '';
    if (value.isNotEmpty) return value;

    final storeData = profile['store_data'] ?? profile['storeData'];
    if (storeData is Map) {
      final nested = storeData['serviceSubCategory'] ??
          storeData['service_sub_category'];
      return nested?.toString().trim() ?? '';
    }
    return '';
  }

  String _restaurantCuisineFromProfile(Map profile) {
    final direct =
        profile['restaurantCategory'] ?? profile['restaurant_category'];
    return FoodVenueTypes.parseStoredVenue(
      restaurantCategory: direct?.toString(),
      serviceSubCategory: _serviceSubCategoryFromProfile(profile),
    ).cuisine;
  }

  bool _storeMatchesCuisineFilter(Map store) {
    final profile = _asStoreProfile(store);
    final rawCategory =
        profile['restaurantCategory'] ?? profile['restaurant_category'];
    final serviceSub = _serviceSubCategoryFromProfile(profile);
    final parsed = FoodVenueTypes.parseStoredVenue(
      restaurantCategory: rawCategory?.toString(),
      serviceSubCategory: serviceSub,
    );

    // قسم المطاعم: شرائح الفلتر تتحكم فعلياً (مع احترام الـ hub عند «الكل»).
    if (_isRestaurantsSection) {
      if (_selectedFilter != FoodVenueTypes.filterAll) {
        return FoodVenueTypes.matchesCuisineFilter(
          restaurantCategory: rawCategory?.toString(),
          serviceSubCategory: serviceSub,
          venueFilter: _selectedFilter,
          cuisineFilter: _selectedCuisineFilter,
        );
      }
      final subId = widget.subCategory?.id.trim() ?? '';
      if (subId.isNotEmpty) {
        return parsed.venue == FoodVenueTypes.normalizeVenue(subId);
      }
      return true;
    }

    // من هب المطاعم داخل قنوات أخرى (مثل البازار): القسم الفرعي = نوع المنشأة.
    if (widget.storeKind == MerchantStoreKind.restaurant) {
      final subId = widget.subCategory?.id.trim() ?? '';
      if (subId.isEmpty) {
        if (!widget.showCuisineFilters) return true;
      } else {
        return parsed.venue == FoodVenueTypes.normalizeVenue(subId);
      }
    }

    if (!widget.showCuisineFilters) return true;

    if (!FoodVenueTypes.matchesVenueFilter(
      rawCategory?.toString(),
      _selectedFilter,
      serviceSubCategory: serviceSub,
    )) {
      return false;
    }

    if (_isBazaarChannel && !_isRestaurantStore(store)) {
      return true;
    }

    return FoodVenueTypes.matchesCuisineFilter(
      restaurantCategory: rawCategory?.toString(),
      serviceSubCategory: serviceSub,
      venueFilter: _selectedFilter,
      cuisineFilter: _selectedCuisineFilter,
    );
  }

  /// بحث بالاسم أو الوصف أو نوع المنشأة.
  bool _storeMatchesTextSearch(Map profile, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final name = profile['store_name']?.toString().toLowerCase() ?? '';
    final desc = profile['description']?.toString().toLowerCase() ?? '';
    final cuisine = _restaurantCuisineFromProfile(profile).toLowerCase();
    final venue = _restaurantCategoryFromProfile(profile).toLowerCase();
    final specialty = MerchantProfileFields.specialtiesLabel(
      Map<String, dynamic>.from(profile),
    ).toLowerCase();
    return name.contains(q) ||
        desc.contains(q) ||
        cuisine.contains(q) ||
        venue.contains(q) ||
        specialty.contains(q);
  }

  List<Map<String, dynamic>> _visibleStores(
    CustomerService customer, {
    String searchQuery = '',
    bool applyPracticalFilters = true,
  }) {
    final stores = _stores.where(_storeHasVisibleProducts).toList();
    final filteredBase = stores.where((s) {
      final p = _asStoreProfile(s);
      return _storeMatchesTextSearch(p, searchQuery) &&
          _storeMatchesCuisineFilter(s) &&
          _storeMatchesBazaarKind(s) &&
          _storeMatchesDoctorSpecialty(p);
    }).toList();
    if (!applyPracticalFilters) return filteredBase;
    return _applyPracticalFiltersAndSort(filteredBase, customer);
  }

  Future<void> _openStore(Map<String, dynamic> store) async {
    final profile = _asStoreProfile(store);
    if (_isEdenPrintingChannel) {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => EdenPrintingScreen(
            store: EdenPrinting.storeForProfile(profile),
            profile: profile,
          ),
        ),
      );
      return;
    }

    final openAsRestaurant = widget.storeKind == MerchantStoreKind.restaurant ||
        (_isBazaarChannel && _isRestaurantStore(store));
    if (_isContactOnlyService) {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ServiceProviderDetailScreen(
            profile: profile,
            titleAr: widget.subCategory?.titleAr ??
                widget.titleAr ??
                'مزود الخدمة',
          ),
        ),
      );
      return;
    }

    var products = (store['products'] is List)
        ? (store['products'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : <Map<String, dynamic>>[];

    final needsFetch = store['compact'] == true || products.isEmpty;
    if (needsFetch) {
      showCupertinoDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: CupertinoActivityIndicator(radius: 16),
        ),
      );
      try {
        final merchantPhone =
            profile['phone']?.toString() ?? profile['Phone']?.toString() ?? '';
        final productCategory = openAsRestaurant
            ? 'restaurant'
            : (widget.productCategory?.trim().isNotEmpty == true
                ? widget.productCategory!.trim()
                : (widget.serviceId?.trim().isNotEmpty == true
                    ? widget.serviceId!.trim()
                    : 'product'));
        final marketplaceCategory = widget.marketplaceCategory?.trim().isNotEmpty ==
                true
            ? widget.marketplaceCategory!.trim()
            : (widget.storeKind == MerchantStoreKind.restaurant
                ? 'restaurant'
                : (widget.serviceId?.trim().isNotEmpty == true
                    ? widget.serviceId!.trim()
                    : 'product'));
        products = await SupabaseService.loadStoreProducts(
          merchantPhone: merchantPhone,
          productCategory: productCategory,
          subCategoryId: widget.subCategory?.id,
          marketplaceCategory: marketplaceCategory,
        );
      } catch (_) {
        if (mounted) {
          Navigator.of(context, rootNavigator: true).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر تحميل منتجات المتجر. حاول مرة أخرى.')),
          );
        }
        return;
      }
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }

    if (!mounted) return;
    // Always use the redesigned store menu (mockup). RestaurantMenuScreen kept
    // for legacy references but is no longer opened from store listings.
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => ShoppingStoreMenuScreen(
          profile: profile,
          products: products,
          subCategory: widget.subCategory,
          storeKind: openAsRestaurant
              ? MerchantStoreKind.restaurant
              : widget.storeKind,
        ),
      ),
    );
  }

  Future<void> _openSearchSheet() async {
    final customer = context.customerProvider;
    final isRestaurant = widget.storeKind == MerchantStoreKind.restaurant;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        var query = '';
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: StatefulBuilder(
            builder: (context, setModalState) {
              final results = _visibleStores(
                customer,
                searchQuery: query,
                applyPracticalFilters: false,
              );
              return DraggableScrollableSheet(
                initialChildSize: 0.72,
                minChildSize: 0.45,
                maxChildSize: 0.94,
                expand: false,
                builder: (context, scrollController) {
                  return Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      children: [
                        const SizedBox(height: 10),
                        Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isRestaurant
                                      ? 'بحث عن مطعم أو كوفي أو مخبز'
                                      : 'بحث عن متجر',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(sheetContext),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: TextField(
                            autofocus: true,
                            onChanged: (value) =>
                                setModalState(() => query = value),
                            style: const TextStyle(fontFamily: 'Cairo'),
                            decoration: InputDecoration(
                              hintText: isRestaurant
                                  ? 'اكتب اسم المطعم أو الكافيه أو المخبز أو النوع (مطاعم، كافيهات، مخابز)...'
                                  : 'اكتب اسم المتجر...',
                              hintStyle: TextStyle(
                                fontFamily: 'Cairo',
                                color: Colors.grey.shade500,
                                fontSize: 13,
                              ),
                              prefixIcon: const Icon(
                                CupertinoIcons.search,
                                color: Color(0xFFF01008),
                              ),
                              filled: true,
                              fillColor: const Color(0xFFF7F7F7),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: query.trim().isEmpty
                              ? Center(
                                  child: Text(
                                    isRestaurant
                                        ? 'ابدأ بالكتابة لعرض المنشآت المتوافقة'
                                        : 'ابدأ بالكتابة لعرض المتاجر المتوافقة',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                )
                              : results.isEmpty
                                  ? Center(
                                      child: Text(
                                        'لا توجد نتائج لـ «${query.trim()}»',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      controller: scrollController,
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        8,
                                        16,
                                        24,
                                      ),
                                      itemCount: results.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, index) {
                                        final store = results[index];
                                        final profile = _asStoreProfile(store);
                                        final name =
                                            MerchantProfileFields.name(profile);
                                        final cuisine =
                                            FoodVenueTypes.displayVenueLabel(
                                          restaurantCategory: profile[
                                                  'restaurantCategory'] ??
                                              profile['restaurant_category']
                                                  ?.toString(),
                                          serviceSubCategory: profile[
                                                  'serviceSubCategory'] ??
                                              profile['service_sub_category']
                                                  ?.toString(),
                                        );
                                        final isOpen = _storeIsOpenNow(profile);
                                        return Material(
                                          color: const Color(0xFFF8F8F8),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            onTap: () {
                                              Navigator.pop(sheetContext);
                                              _openStore(store);
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.all(12),
                                              child: Row(
                                                children: [
                                                  ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    child: SizedBox(
                                                      width: 52,
                                                      height: 52,
                                                      child: AppImage(
                                                        imageData:
                                                            ImageStorageService
                                                                .merchantUploadedImageRef(
                                                          profile['logo_image_url'] ??
                                                              profile['logoImageBase64'] ??
                                                              profile['cover_image_url'],
                                                        ),
                                                        fit: BoxFit.cover,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                            fontFamily: 'Cairo',
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                        if (cuisine.isNotEmpty)
                                                          Text(
                                                            cuisine,
                                                            style: TextStyle(
                                                              fontFamily:
                                                                  'Cairo',
                                                              fontSize: 12,
                                                              color: Colors.grey
                                                                  .shade600,
                                                            ),
                                                          ),
                                                        Text(
                                                          isOpen
                                                              ? 'مفتوح الآن'
                                                              : 'مغلق',
                                                          style: TextStyle(
                                                            fontFamily: 'Cairo',
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: isOpen
                                                                ? const Color(
                                                                    0xFF2E7D32)
                                                                : Colors.grey,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  Icon(
                                                    Icons.chevron_left,
                                                    color: Colors.grey.shade400,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  bool _storeHasVisibleProducts(Map<String, dynamic> store) {
    if (_isContactOnlyService) return true;
    // متاجر المطاعم/الكافيهات/المخابز تُصفّى حسب نوع المنشأة لا حسب sub_category للمنتج.
    if (widget.storeKind == MerchantStoreKind.restaurant) return true;
    final profile = store['profile'];
    // المتاجر المثبتة للمطابع تظهر فقط داخل قناة مطابع وإعلانات.
    if (_isEdenPrintingChannel &&
        profile is Map &&
        EdenPrinting.isPinnedStore(Map<String, dynamic>.from(profile))) {
      return true;
    }
    final products = store['products'];
    final subId = widget.subCategory?.id.trim() ?? '';
    // بدون قسم فرعي: الخادم هو من قرر ظهور المتجر — لا نعيد إخفاءه.
    if (subId.isEmpty) return true;
    // متجر بلا منتجات (متجر جديد): يظهر حتى يضيف منتجاته.
    if (products is! List || products.isEmpty) return true;
    return products.any((entry) {
      if (entry is! Map) return false;
      final map = Map<String, dynamic>.from(entry);
      final productCategory =
          (map['category'] ?? map['service_id'] ?? map['serviceId'])
              ?.toString()
              .trim() ??
          '';
      // لا تحسب نماذج المطابع ضمن أقسام التسوق.
      if (productCategory == 'eden_printing') return false;
      final raw = map['sub_category'] ?? map['subCategory'];
      return MarketplaceCatalog.shoppingSubCategoryMatches(
        raw?.toString().trim(),
        subId,
      );
    });
  }

  bool _storeIsOpenNow(Map profile) {
    return MerchantProfileFields.isAcceptingCustomerCalls(
      Map<String, dynamic>.from(profile),
    );
  }

  double _storeRating(Map profile) {
    for (final key in ['rating', 'merchant_rating', 'avg_rating', 'averageRating']) {
      final value = profile[key];
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value);
        if (parsed != null) return parsed;
      }
    }
    final storeData = profile['store_data'] ?? profile['storeData'];
    if (storeData is Map) {
      final value = storeData['rating'];
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value);
        if (parsed != null) return parsed;
      }
    }
    return 0;
  }

  DateTime _storeCreatedAt(Map profile) {
    for (final key in [
      'created_at',
      'createdAt',
      'updated_at',
      'updatedAt',
    ]) {
      final parsed = DateTime.tryParse(profile[key]?.toString() ?? '');
      if (parsed != null) return parsed;
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  double? _storeDistanceMeters(
    Map profile, {
    required double? userLat,
    required double? userLng,
  }) {
    if (userLat == null || userLng == null) return null;
    final storeData = profile['store_data'] ?? profile['storeData'];
    final lat = _asDouble(
          profile['latitude'] ?? profile['lat'] ?? profile['merchant_latitude'],
        ) ??
        (storeData is Map ? _asDouble(storeData['latitude'] ?? storeData['lat']) : null);
    final lng = _asDouble(
          profile['longitude'] ?? profile['lng'] ?? profile['merchant_longitude'],
        ) ??
        (storeData is Map
            ? _asDouble(storeData['longitude'] ?? storeData['lng'])
            : null);
    if (lat == null || lng == null) return null;
    return Geolocator.distanceBetween(userLat, userLng, lat, lng);
  }

  void _selectSortMode(_StoreSortMode mode) {
    if (mode == _StoreSortMode.nearest) {
      final customer = context.customerProvider;
      if (customer.customerLatitude == null ||
          customer.customerLongitude == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'حدّد موقعك أولاً من السلة أو الملف الشخصي لترتيب المنشآت حسب الأقرب.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
    }
    setState(() {
      _sortMode = _sortMode == mode ? _StoreSortMode.defaults : mode;
      _resetVisiblePage();
    });
  }

  List<Map<String, dynamic>> _applyPracticalFiltersAndSort(
    List<Map<String, dynamic>> stores,
    CustomerService customer,
  ) {
    var list = List<Map<String, dynamic>>.from(stores);

    if (_openNowOnly) {
      list = list.where((store) {
        return _storeIsOpenNow(_asStoreProfile(store));
      }).toList();
    }

    final userLat = customer.customerLatitude;
    final userLng = customer.customerLongitude;

    list.sort((a, b) {
      final profileA = _asStoreProfile(a);
      final profileB = _asStoreProfile(b);

      switch (_sortMode) {
        case _StoreSortMode.nearest:
          final distA = _storeDistanceMeters(
                profileA,
                userLat: userLat,
                userLng: userLng,
              ) ??
              double.infinity;
          final distB = _storeDistanceMeters(
                profileB,
                userLat: userLat,
                userLng: userLng,
              ) ??
              double.infinity;
          final byDistance = distA.compareTo(distB);
          if (byDistance != 0) return byDistance;
          break;
        case _StoreSortMode.rating:
          final byRating = _storeRating(profileB).compareTo(_storeRating(profileA));
          if (byRating != 0) return byRating;
          break;
        case _StoreSortMode.newest:
          final byDate =
              _storeCreatedAt(profileB).compareTo(_storeCreatedAt(profileA));
          if (byDate != 0) return byDate;
          break;
        case _StoreSortMode.defaults:
          break;
      }

      // افتراضي / كسر التعادل: المفتوح أولاً ثم الأحدث.
      final openA = _storeIsOpenNow(profileA);
      final openB = _storeIsOpenNow(profileB);
      if (openA && !openB) return -1;
      if (!openA && openB) return 1;
      return _storeCreatedAt(profileB).compareTo(_storeCreatedAt(profileA));
    });

    if (_isEdenPrintingChannel) {
      return EdenPrinting.pinStoresInOrder(list);
    }

    return list;
  }

  Widget _buildShoppingStoresChip(String chip) {
    final selected = _shoppingSelectedChip == chip;
    final beautyListStyle = _usesNearbyOpenChips;
    final idleBorder =
        beautyListStyle ? AppColors.primary : const Color(0xFFD7DEE0);
    final idleText =
        beautyListStyle ? AppColors.primary : const Color(0xFF1A1A1A);
    return GestureDetector(
      onTap: () => _selectShoppingChip(chip),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF01008) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? const Color(0xFFF01008) : idleBorder,
            width: selected ? 1 : (beautyListStyle ? 1.2 : 1),
          ),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (beautyListStyle && !selected && chip == 'مفتوح الآن') ...[
              if (_isEdenPrintingChannel)
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFF4CAF50),
                    shape: BoxShape.circle,
                  ),
                )
              else
                Icon(Icons.access_time_rounded, size: 14, color: idleText),
              const SizedBox(width: 6),
            ] else if (beautyListStyle && !selected && chip == 'قريب منك') ...[
              Icon(
                Icons.location_on_rounded,
                size: 14,
                color: idleText,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              chip,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: selected ? Colors.white : idleText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _shoppingSelectedChip {
    if (_openNowOnly) return 'مفتوح الآن';
    if (_sortMode == _StoreSortMode.nearest) {
      return _usesNearbyOpenChips ? 'قريب منك' : 'الأقرب';
    }
    if (_sortMode == _StoreSortMode.newest && !_usesNearbyOpenChips) {
      return 'الأحدث';
    }
    return 'الكل';
  }

  void _selectShoppingChip(String chip) {
    if (chip == 'الأقرب' || chip == 'قريب منك') {
      final customer = context.customerProvider;
      if (customer.customerLatitude == null ||
          customer.customerLongitude == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'حدّد موقعك أولاً من السلة أو الملف الشخصي لترتيب المنشآت حسب الأقرب.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
    }
    setState(() {
      switch (chip) {
        case 'مفتوح الآن':
          _openNowOnly = true;
          _sortMode = _StoreSortMode.defaults;
          break;
        case 'الأقرب':
        case 'قريب منك':
          _openNowOnly = false;
          _sortMode = _StoreSortMode.nearest;
          break;
        case 'الأحدث':
          _openNowOnly = false;
          _sortMode = _StoreSortMode.newest;
          break;
        default:
          _openNowOnly = false;
          _sortMode = _StoreSortMode.defaults;
      }
      _resetVisiblePage();
    });
  }

  Widget _buildRestaurantsScreenChip(String chip) {
    final selected = _restaurantsSelectedChip == chip;
    return GestureDetector(
      onTap: () => _selectRestaurantsChip(chip),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF01008) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? const Color(0xFFF01008) : const Color(0xFFD7DEE0),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          FoodVenueTypes.displayFilterLabel(chip),
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? Colors.white : const Color(0xFF1A1A1A),
          ),
        ),
      ),
    );
  }

  String get _restaurantsSelectedChip {
    if (_openNowOnly) return FoodVenueTypes.filterOpenNow;
    if (_selectedCuisineFilter == FoodVenueTypes.grills) {
      return FoodVenueTypes.filterGrillsChip;
    }
    if (_selectedFilter == FoodVenueTypes.cafes) return FoodVenueTypes.cafes;
    if (_selectedFilter == FoodVenueTypes.beverages) {
      return FoodVenueTypes.cafes;
    }
    if (_selectedFilter == FoodVenueTypes.bakeries) {
      return FoodVenueTypes.bakeries;
    }
    return FoodVenueTypes.filterAll;
  }

  void _selectRestaurantsChip(String chip) {
    setState(() {
      switch (chip) {
        case FoodVenueTypes.filterOpenNow:
          _openNowOnly = true;
          // أبقِ نطاق الـ hub عند «مفتوح الآن» إن وُجد.
          final hubVenue = FoodVenueTypes.normalizeVenue(
            widget.subCategory?.id,
          );
          if (hubVenue == FoodVenueTypes.restaurants ||
              hubVenue == FoodVenueTypes.cafes ||
              hubVenue == FoodVenueTypes.bakeries) {
            _selectedFilter = hubVenue;
          } else {
            _selectedFilter = FoodVenueTypes.filterAll;
          }
          _selectedCuisineFilter = FoodVenueTypes.filterAll;
          break;
        case FoodVenueTypes.filterGrillsChip:
          _openNowOnly = false;
          _selectedFilter = FoodVenueTypes.restaurants;
          _selectedCuisineFilter = FoodVenueTypes.grills;
          break;
        case FoodVenueTypes.cafes:
          _openNowOnly = false;
          _selectedFilter = FoodVenueTypes.cafes;
          _selectedCuisineFilter = FoodVenueTypes.filterAll;
          break;
        case FoodVenueTypes.bakeries:
          _openNowOnly = false;
          _selectedFilter = FoodVenueTypes.bakeries;
          _selectedCuisineFilter = FoodVenueTypes.filterAll;
          break;
        case FoodVenueTypes.beverages:
          _openNowOnly = false;
          _selectedFilter = FoodVenueTypes.cafes;
          _selectedCuisineFilter = FoodVenueTypes.filterAll;
          break;
        default:
          _openNowOnly = false;
          _selectedFilter = FoodVenueTypes.filterAll;
          _selectedCuisineFilter = FoodVenueTypes.filterAll;
      }
      _resetVisiblePage();
    });
  }

  Widget _buildPracticalFilterChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    Color selectedColor = const Color(0xFF1A1A1A),
    bool outlineStyle = false,
  }) {
    if (outlineStyle) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.08)
                : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected
                  ? AppColors.primary
                  : AppColors.primary.withValues(alpha: 0.35),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  color: Color(0xFF1A1A1A),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? selectedColor : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? selectedColor : const Color(0xFFE8E8E8),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : const Color(0xFF4A4A4A),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: selected ? Colors.white : const Color(0xFF4A4A4A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customer = context.watchCustomerProvider();
    const primaryRed = Color(0xFFF01008);
    final headerTitle = widget.titleAr ??
        (widget.storeKind == MerchantStoreKind.restaurant
            ? FoodVenueTypes.sectionTitleAr
            : _isContactOnlyService
                ? 'الخدمات'
                : 'المتاجر');
    final headerSubtitle = (widget.subtitleAr ??
            (widget.storeKind == MerchantStoreKind.restaurant
                ? FoodVenueTypes.sectionSubtitleAr
                : _isContactOnlyService
                    ? 'اختر مزود الخدمة المناسب'
                    : 'اختر متجرك واطلب'))
        .replaceAll('بسهولة', '')
        .replaceAll(' بسهولة', '')
        .trim();

    return Scaffold(
      backgroundColor: _usesTealStoreHeader
          ? const Color(0xFFF2F2F7)
          : Colors.white,
      body: Column(
        children: [
          if (_isBazaarChannel)
            ColoredBox(
              color: AppColors.primary,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: SizedBox(
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          headerTitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.accent,
                          ),
                        ),
                        Row(
                          children: [
                            ShopBackButton(
                              hide: widget.hideBack,
                              onPrimary: true,
                            ),
                            const Spacer(),
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _openSearchSheet,
                                borderRadius: BorderRadius.circular(16),
                                child: const SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Icon(
                                    CupertinoIcons.search,
                                    color: AppColors.accent,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else if (_usesTealStoreHeader)
            ColoredBox(
              color: AppColors.primary,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: SizedBox(
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: _showHeaderMyListingsIcon ? 96 : 52,
                          ),
                          child: Text(
                            headerTitle,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            ShopBackButton(
                              hide: widget.hideBack,
                              onPrimary: true,
                            ),
                            const Spacer(),
                            if (_showHeaderMyListingsIcon)
                              Tooltip(
                                message: _headerMyListingsTooltip,
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: _openHeaderMyListings,
                                    borderRadius: BorderRadius.circular(16),
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: Icon(
                                        _headerMyListingsIcon,
                                        color: AppColors.accent,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _openSearchSheet,
                                borderRadius: BorderRadius.circular(16),
                                child: const SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Icon(
                                    CupertinoIcons.search,
                                    color: AppColors.accent,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            SafeArea(
              bottom: false,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: SizedBox(
                  height: 64,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            headerTitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF1A1A1A),
                            ),
                          ),
                          if (headerSubtitle.isNotEmpty)
                            Text(
                              headerSubtitle,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: Colors.grey.shade600,
                              ),
                            ),
                        ],
                      ),
                      Row(
                        children: [
                          ShopBackButton(hide: widget.hideBack),
                          const Spacer(),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _openSearchSheet,
                              borderRadius: BorderRadius.circular(16),
                              child: Ink(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8F8F8),
                                  borderRadius: BorderRadius.circular(16),
                                  border:
                                      Border.all(color: Colors.grey.shade200),
                                ),
                                child: const Icon(
                                  CupertinoIcons.search,
                                  color: Color(0xFFF01008),
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // المحتوى القابل للتمرير — أول 4 ثم تحميل المزيد عند التمرير
          Expanded(
            child: SafeArea(
              top: false,
              bottom: false,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  final total = _visibleStores(customer).length;
                  return _onScrollNotification(notification, total);
                },
                child: RefreshIndicator(
                onRefresh: () =>
                    _refreshStores(showLoading: false, resetPagination: true),
                child: CustomScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                slivers: [
                  // 1. Bazaar Banner
                  if (_isBazaarChannel)
                    SliverToBoxAdapter(
                      child: Container(
                        margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.shopping_bag_outlined,
                              color: AppColors.accent,
                              size: 36,
                            ),
                            SizedBox(width: 14),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1.45,
                                  ),
                                  children: [
                                    TextSpan(
                                      text:
                                          'يمكنك التسوق من كل متاجر ومطاعم هذا القسم ',
                                    ),
                                    TextSpan(
                                      text: 'بكلفة توصيل واحدة',
                                      style: TextStyle(
                                        color: AppColors.accent,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // 2. Bazaar Kind Filters
                  if (_isBazaarChannel)
                    SliverToBoxAdapter(
                      child: Container(
                        height: 48,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _bazaarFilters.length,
                          itemBuilder: (context, index) {
                            final filter = _bazaarFilters[index];
                            final isSelected =
                                _bazaarKindFilter == filter['key'];
                            final iconKey = filter['icon'];
                            final IconData? icon = iconKey == 'restaurant'
                                ? Icons.restaurant_rounded
                                : iconKey == 'shopping'
                                    ? Icons.shopping_bag_outlined
                                    : null;
                            return GestureDetector(
                              onTap: () => setState(() {
                                _bazaarKindFilter = filter['key']!;
                                _resetVisiblePage();
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 5,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppColors.accent
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppColors.accent
                                        : const Color(0xFFD7DEE0),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (icon != null) ...[
                                      Icon(
                                        icon,
                                        size: 16,
                                        color: isSelected
                                            ? const Color(0xFF1A1A1A)
                                            : AppColors.primary,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Text(
                                      filter['label']!,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: isSelected
                                            ? const Color(0xFF1A1A1A)
                                            : const Color(0xFF1A1A1A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                  if (_isDoctorsBrowse)
                    SliverToBoxAdapter(
                      child: Container(
                        height: 48,
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Center(
                          child: SizedBox(
                            width: double.infinity,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey(_selectedDoctorSpecialty),
                              initialValue: _selectedDoctorSpecialty,
                              isExpanded: true,
                              decoration: InputDecoration(
                                hintText: 'كل التخصصات',
                                filled: true,
                                fillColor: Colors.white,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: const BorderSide(
                                    color: AppColors.primary,
                                    width: 1.2,
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: const BorderSide(
                                    color: AppColors.primary,
                                    width: 1.2,
                                  ),
                                ),
                              ),
                              icon: const Icon(
                                Icons.arrow_drop_down_rounded,
                                color: AppColors.primary,
                              ),
                              dropdownColor: Colors.white,
                              items: [
                                const DropdownMenuItem<String>(
                                  value: 'الكل',
                                  child: Text(
                                    'كل التخصصات',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                ...MarketplaceCatalog.doctorSpecialties.map(
                                  (item) => DropdownMenuItem<String>(
                                    value: item,
                                    child: Text(
                                      item,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) {
                                setState(() {
                                  _selectedDoctorSpecialty = value ?? 'الكل';
                                  _resetVisiblePage();
                                });
                              },
                            ),
                          ),
                        ),
                      ),
                    ),

                  // فلاتر قسم المطاعم (موكاب معتمد)
                  if (_isRestaurantsSection)
                    SliverToBoxAdapter(
                      child: Container(
                        height: 48,
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            for (final chip
                                in FoodVenueTypes.restaurantsScreenFilterChips)
                              _buildRestaurantsScreenChip(chip),
                          ],
                        ),
                      ),
                    ),

                  // زر تسجيل منشأة (مطعم/كوفي) من حساب الزبون — قسم المطاعم فقط
                  if (_showRestaurantCustomerPublishCta)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                        child: Column(
                          children: [
                            Material(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () async {
                                  final saved =
                                      await RestaurantPublishFlow.open(context);
                                  if (saved == true) {
                                    unawaited(_refreshMyRestaurantFlag());
                                  }
                                },
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.storefront_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'سجّل مطعمك أو كوفي أو مخبزك — وابدأ باستقبال الطلبات',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (_hasMyRestaurant) ...[
                              const SizedBox(height: 8),
                              Material(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => CustomerStoreShell.open(
                                    context,
                                    mode: 'restaurant',
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.dashboard_customize_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                        SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'إدارة مطعمي — المنتجات والطلبات والإعدادات',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.arrow_back_ios_new_rounded,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                  // نشر/إدارة مطبعة — قسم مطابع وإعلانات
                  if (_showPrintingCustomerPublishCta)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                        child: Column(
                          children: [
                            Material(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () async {
                                  await PrintingPublishFlow.open(context);
                                  if (mounted) {
                                    unawaited(_refreshMyPrintingStoreFlag());
                                  }
                                },
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.print_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'انشر مطبعتك أو أعمالك الإعلانية هنا',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (_hasMyPrintingStore) ...[
                              const SizedBox(height: 8),
                              Material(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () async {
                                    await PrintingPublishFlow.openManage(
                                      context,
                                    );
                                    if (mounted) {
                                      unawaited(_refreshMyPrintingStoreFlag());
                                    }
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.dashboard_customize_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                        SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'إدارة مطبعتي — النماذج والإعدادات',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.arrow_back_ios_new_rounded,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                  // نشر منتج تسوق + إدارة المتجر — أقسام التسوق
                  // بازار الغيث: زر نشر موحّد (مطعم أو منتج) + أزرار الإدارة إن وُجدت
                  if (_showShoppingCustomerPublishCta)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                        child: Column(
                          children: [
                            Material(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: _isBazaarChannel
                                    ? _openBazaarUnifiedPublish
                                    : _openShoppingProductPublish,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _isBazaarChannel
                                            ? Icons.storefront_rounded
                                            : Icons.add_shopping_cart_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _isBazaarChannel
                                              ? 'انشر منتجك في بازار الغيث'
                                              : 'انشر منتجك في ${widget.subCategory?.titleAr ?? 'التسوق'}',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (_isBazaarChannel && _hasMyRestaurant) ...[
                              const SizedBox(height: 8),
                              Material(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => CustomerStoreShell.open(
                                    context,
                                    mode: 'restaurant',
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.dashboard_customize_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                        SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'إدارة مطعمي — المنتجات والطلبات والإعدادات',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.arrow_back_ios_new_rounded,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            if (_hasMyShoppingStore) ...[
                              const SizedBox(height: 8),
                              Material(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () =>
                                      ShoppingProductPublishFlow.openManageStore(
                                    context,
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.dashboard_customize_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                        SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'إدارة متجري — المنتجات والطلبات والإعدادات',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.arrow_back_ios_new_rounded,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                  // زر تسجيل نشاط صحة وجمال من حساب الزبون
                  if (_isBeautyCustomerPublishBrowse)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                        child: Column(
                          children: [
                            Material(
                              color: const Color(0xFF68C828),
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () async {
                                  final saved = await BeautyPublishFlow.open(
                                    context,
                                    serviceSubCategory:
                                        widget.subCategory?.id ?? 'صيدلية',
                                  );
                                  if (saved == true) {
                                    unawaited(_refreshMyBeautyListingFlag());
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _isPharmacyBrowse
                                            ? Icons.local_pharmacy_rounded
                                            : _isDoctorsBrowse
                                                ? Icons.medical_services_rounded
                                                : _isSalonBrowse
                                                    ? Icons.spa_rounded
                                                    : Icons.biotech_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          BeautyPublishFlow.ctaTitle(
                                            widget.subCategory?.id ?? 'صيدلية',
                                          ),
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // فلاتر قائمة متاجر التسوق / الصحة والجمال (موكاب معتمد)
                  if (_showShoppingStyleFilterChips)
                    SliverToBoxAdapter(
                      child: Container(
                        height: 48,
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            for (final chip in _usesNearbyOpenChips
                                ? const [
                                    'الكل',
                                    'مفتوح الآن',
                                    'قريب منك',
                                  ]
                                : const [
                                    'الكل',
                                    'مفتوح الآن',
                                    'الأقرب',
                                    'الأحدث',
                                  ])
                              _buildShoppingStoresChip(chip),
                          ],
                        ),
                      ),
                    ),

                  // فلاتر عملية حقيقية (مفتوح / أقرب / تقييم / أحدث)
                  if (_showPracticalFilters)
                    SliverToBoxAdapter(
                      child: Container(
                        height: 48,
                        margin: const EdgeInsets.only(top: 4, bottom: 2),
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            _buildPracticalFilterChip(
                              label: 'مفتوح الآن',
                              icon: Icons.schedule_rounded,
                              selected: _openNowOnly,
                              selectedColor: const Color(0xFF2E7D32),
                              outlineStyle: _isBazaarChannel,
                              onTap: () => setState(() {
                                _openNowOnly = !_openNowOnly;
                                _resetVisiblePage();
                              }),
                            ),
                            _buildPracticalFilterChip(
                              label: _isBazaarChannel ? 'الأقرب' : 'الأقرب إليك',
                              icon: Icons.near_me_outlined,
                              selected: _sortMode == _StoreSortMode.nearest,
                              outlineStyle: _isBazaarChannel,
                              onTap: () =>
                                  _selectSortMode(_StoreSortMode.nearest),
                            ),
                            _buildPracticalFilterChip(
                              label: 'الأعلى تقييماً',
                              icon: Icons.star_rounded,
                              selected: _sortMode == _StoreSortMode.rating,
                              selectedColor: const Color(0xFFF01008),
                              outlineStyle: _isBazaarChannel,
                              onTap: () =>
                                  _selectSortMode(_StoreSortMode.rating),
                            ),
                            _buildPracticalFilterChip(
                              label: 'الأحدث',
                              icon: Icons.calendar_today_outlined,
                              selected: _sortMode == _StoreSortMode.newest,
                              outlineStyle: _isBazaarChannel,
                              onTap: () =>
                                  _selectSortMode(_StoreSortMode.newest),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // فلاتر نوع المطبخ (تبقى كما هي)
                  if (widget.showCuisineFilters &&
                      !_isBazaarChannel &&
                      !_isRestaurantsSection)
                      SliverToBoxAdapter(
                        child: Container(
                          height: 55,
                          margin: const EdgeInsets.symmetric(vertical: 6),
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _filters.length,
                          itemBuilder: (context, index) {
                            final filter = _filters[index];
                            final isSelected = _selectedFilter == filter;
                            return GestureDetector(
                              onTap: () => setState(() {
                                _selectedFilter = filter;
                                if (filter != FoodVenueTypes.restaurants) {
                                  _selectedCuisineFilter =
                                      FoodVenueTypes.filterAll;
                                }
                                _resetVisiblePage();
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 5,
                                ),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 20),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? primaryRed
                                      : const Color(0xFFF5F5F5),
                                  borderRadius: BorderRadius.circular(25),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: primaryRed.withValues(
                                              alpha: 0.3,
                                            ),
                                            blurRadius: 8,
                                            offset: const Offset(0, 4),
                                          ),
                                        ]
                                      : null,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  filter,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF4A4A4A),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                  if (widget.showCuisineFilters &&
                      !_isBazaarChannel &&
                      !_isRestaurantsSection &&
                      _selectedFilter == FoodVenueTypes.restaurants)
                    SliverToBoxAdapter(
                      child: Container(
                        height: 50,
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount:
                              FoodVenueTypes.restaurantCuisineFilterOptions
                                  .length,
                          itemBuilder: (context, index) {
                            final filter = FoodVenueTypes
                                .restaurantCuisineFilterOptions[index];
                            final isSelected = _selectedCuisineFilter == filter;
                            return GestureDetector(
                              onTap: () => setState(() {
                                _selectedCuisineFilter = filter;
                                _resetVisiblePage();
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 4,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF1C1C1E)
                                      : const Color(0xFFF5F5F5),
                                  borderRadius: BorderRadius.circular(22),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  filter,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF4A4A4A),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                  // قائمة المطاعم / المتاجر
                  if (_isLoadingStores && _stores.isEmpty)
                    const SliverFillRemaining(
                      child: Center(child: CupertinoActivityIndicator()),
                    )
                  else if (_storesLoadError != null && _stores.isEmpty)
                    SliverFillRemaining(
                      child: ShopErrorState(
                        label: headerTitle,
                        onRetry: _reloadStores,
                      ),
                    )
                  else
                    Builder(
                      builder: (context) {
                        final stores =
                            _stores.where(_storeHasVisibleProducts).toList();
                        final filtered = _visibleStores(customer);
                        final visibleLimit =
                            _visibleCount.clamp(0, filtered.length);
                        final visible = filtered.take(visibleLimit).toList();
                        final hasMore = visibleLimit < filtered.length;

                        if (filtered.isEmpty) {
                          return SliverFillRemaining(
                            child: ShopNoResultsState(
                              isBazaar: _isBazaarChannel,
                              hasStores: stores.isNotEmpty,
                              hasSearch: false,
                              hasCuisineFilter: (widget.showCuisineFilters &&
                                      (_selectedFilter !=
                                              FoodVenueTypes.filterAll ||
                                          _selectedCuisineFilter !=
                                              FoodVenueTypes.filterAll)) ||
                                  _openNowOnly ||
                                  _sortMode != _StoreSortMode.defaults,
                              emptyMessage: _openNowOnly
                                  ? 'لا توجد مطاعم مفتوحة الآن ضمن الفلاتر الحالية.'
                                  : MarketplaceCatalog.emptyStoresMessage(
                                      serviceId: widget.serviceId,
                                      subCategoryId: widget.subCategory?.id,
                                      subCategoryTitleAr:
                                          widget.subCategory?.titleAr,
                                      isRestaurant: widget.storeKind ==
                                          MerchantStoreKind.restaurant,
                                    ),
                            ),
                          );
                        }

                        return SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 120),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                if (index >= visible.length) {
                                  // إن ظهرت تذييلة «المزيد» في الشاشة (قائمة قصيرة)
                                  // نحمّل الدفعة التالية دون انتظار تمرير يدوي.
                                  if (hasMore && !_isLoadingMore) {
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                      if (!mounted) return;
                                      _loadMoreVisible(filtered.length);
                                    });
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 18,
                                    ),
                                    child: Center(
                                      child: _isLoadingMore
                                          ? const CupertinoActivityIndicator()
                                          : Text(
                                              'مرّر للأسفل لتحميل المزيد',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                    ),
                                  );
                                }

                                final store = visible[index];
                                final profile = _asStoreProfile(store);
                                final isRestaurant = widget.storeKind ==
                                        MerchantStoreKind.restaurant ||
                                    (_isBazaarChannel &&
                                        _isRestaurantStore(store));
                                final favoriteId = storeFavoriteId(
                                  profile,
                                  isRestaurant: isRestaurant,
                                );
                                return ShopRestaurantCard(
                                  data: store,
                                  isRestaurant: isRestaurant,
                                  contactOnly: _isContactOnlyService,
                                  providerTitleAr: _isEdenPrintingChannel
                                      ? 'مطابع وإعلانات'
                                      : (widget.subCategory?.titleAr ??
                                          widget.titleAr),
                                  printingAdsSubtitle: _isEdenPrintingChannel,
                                  trailingStyle: _isEdenPrintingChannel
                                      ? ShopCardTrailingStyle.chevron
                                      : (_isPharmacyLikeBrowse ||
                                              _isSalonBrowse ||
                                              _isDoctorsBrowse)
                                          ? ShopCardTrailingStyle.favorite
                                          : (_isContactOnlyService
                                              ? ShopCardTrailingStyle.chevron
                                              : ShopCardTrailingStyle.favorite),
                                  onTap: () => _openStore(store),
                                  isFavorite:
                                      customer.isFavoriteId(favoriteId),
                                  onFavorite: (_isContactOnlyService &&
                                              !_isPharmacyLikeBrowse &&
                                              !_isSalonBrowse &&
                                              !_isDoctorsBrowse) ||
                                          _isEdenPrintingChannel
                                      ? null
                                      : () {
                                          if (!GuestGate.requireAccount(
                                            context,
                                            message:
                                                'سجّل دخولك لإضافة المطاعم والمتاجر إلى المفضلة.',
                                          )) {
                                            return;
                                          }
                                          customer.toggleFavoriteItem(
                                            storeListItemFromProfile(
                                              profile,
                                              isRestaurant: isRestaurant,
                                            ),
                                          );
                                        },
                                );
                              },
                              childCount:
                                  visible.length + (hasMore ? 1 : 0),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              ),
              ),
              ),
            ),
          ],
        ),
    );
  }
}
