import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../modules/marketplace/screens/shopping_shared_widgets.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/internal_contact_buttons.dart';
import 'real_estate_detail_screen.dart';
import 'real_estate_form_screen.dart';

class RealEstateListingsScreen extends StatefulWidget {
  final String? subCategoryId;
  final String? listingMode;
  final String? titleAr;

  const RealEstateListingsScreen({
    super.key,
    this.subCategoryId,
    this.listingMode,
    this.titleAr,
  });

  @override
  State<RealEstateListingsScreen> createState() =>
      _RealEstateListingsScreenState();
}

class _RealEstateListingsScreenState extends State<RealEstateListingsScreen> {
  static const int _pageSize = 10;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;
  final List<Map<String, dynamic>> _listings = [];
  String? _selectedSubCategoryId;
  late String _listingMode;
  bool _searchOpen = false;
  final TextEditingController _minPriceController = TextEditingController();
  final TextEditingController _maxPriceController = TextEditingController();
  bool _priceFilterOpen = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  bool get _isRentMode => _listingMode == 'rent';

  int? get _minPrice {
    final text = _minPriceController.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text.replaceAll(RegExp(r'[,\s]'), ''));
  }

  int? get _maxPrice {
    final text = _maxPriceController.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text.replaceAll(RegExp(r'[,\s]'), ''));
  }

  bool get _hasPriceFilter => _minPrice != null || _maxPrice != null;

  String get _priceFilterLabel {
    if (!_hasPriceFilter) return 'فلتر السعر';
    final min = _minPrice;
    final max = _maxPrice;
    if (min != null && max != null) {
      return 'السعر: ${min.toLocaleString()} - ${max.toLocaleString()}';
    }
    if (min != null) return 'السعر من ${min.toLocaleString()}';
    return 'السعر إلى ${max!.toLocaleString()}';
  }

  void _clearPriceFilter() {
    setState(() {
      _minPriceController.clear();
      _maxPriceController.clear();
      _priceFilterOpen = false;
    });
  }

  Future<void> _reloadListings({bool reset = true}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _listings.clear();
        _hasMore = true;
      });
    }
    try {
      final page = await SupabaseService.loadRealEstateListingsPage(
        subCategoryId: _selectedSubCategoryId,
        listingMode: _listingMode,
        limit: _pageSize,
        offset: reset ? 0 : _listings.length,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _listings
            ..clear()
            ..addAll(page.items);
        } else {
          _listings.addAll(page.items);
        }
        _hasMore = page.hasMore;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) _error = 'تعذر تحميل العقارات';
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _loadingMore || _loading) return;
    setState(() => _loadingMore = true);
    await _reloadListings(reset: false);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      _loadMore();
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedSubCategoryId = widget.subCategoryId;
    final mode = widget.listingMode?.trim();
    _listingMode = (mode == 'rent') ? 'rent' : 'sell';
    _scrollController.addListener(_onScroll);
    _reloadListings();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    _minPriceController.dispose();
    _maxPriceController.dispose();
    super.dispose();
  }

  void _setListingMode(String mode) {
    if (_listingMode == mode) return;
    setState(() => _listingMode = mode);
    _reloadListings();
  }

  void _setSubCategory(String? id) {
    setState(() => _selectedSubCategoryId = id);
    _reloadListings();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final filters = DummyData.realEstateSubCategories;
    final headerTitle = widget.titleAr?.trim().isNotEmpty == true
        ? widget.titleAr!.trim()
        : 'العقارات';

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: SizedBox(
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 52),
                        child: Text(
                          headerTitle,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const ShopBackButton(onPrimary: true),
                          const Spacer(),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => setState(() {
                                _searchOpen = !_searchOpen;
                                if (!_searchOpen) {
                                  _searchController.clear();
                                }
                              }),
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(
                                  _searchOpen
                                      ? CupertinoIcons.xmark
                                      : CupertinoIcons.search,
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
          ),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (_) {
                  _searchDebounce?.cancel();
                  _searchDebounce = Timer(const Duration(milliseconds: 300), () {
                    if (mounted) setState(() {});
                  });
                  setState(() {});
                },
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                decoration: InputDecoration(
                  hintText:
                      _isRentMode ? 'ابحث عن عقار للإيجار' : 'ابحث عن عقار',
                  hintStyle: const TextStyle(
                    fontFamily: 'Cairo',
                    color: Color(0xFF9CA3AF),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  prefixIcon: const Icon(
                    CupertinoIcons.search,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.primary),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Row(
              children: [
                Expanded(
                  child: _ModeButton(
                    label: 'شراء',
                    selected: !_isRentMode,
                    onTap: () => _setListingMode('sell'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ModeButton(
                    label: 'إيجار',
                    selected: _isRentMode,
                    onTap: () => _setListingMode('rent'),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              children: [
                _typeChip(
                  label: 'الكل',
                  selected: _selectedSubCategoryId == null,
                  onTap: () => _setSubCategory(null),
                ),
                ...filters.map((filter) {
                  final short = filter.titleAr == 'محلات تجارية'
                      ? 'محلات'
                      : (filter.titleAr == 'بناية سكنية تجارية'
                          ? 'بناية'
                          : filter.titleAr);
                  return _typeChip(
                    label: short,
                    selected: _selectedSubCategoryId == filter.id,
                    onTap: () => _setSubCategory(filter.id),
                  );
                }),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
            child: GestureDetector(
              onTap: () => setState(() => _priceFilterOpen = !_priceFilterOpen),
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: _priceFilterOpen || _hasPriceFilter
                      ? AppColors.accent
                      : Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: _priceFilterOpen || _hasPriceFilter
                        ? AppColors.accent
                        : const Color(0xFF374151),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 16,
                      color: (_priceFilterOpen || _hasPriceFilter)
                          ? Colors.white
                          : const Color(0xFF1A1A1A),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _priceFilterLabel,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: (_priceFilterOpen || _hasPriceFilter)
                            ? Colors.white
                            : const Color(0xFF1A1A1A),
                      ),
                    ),
                    if (_hasPriceFilter) ...[
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: _clearPriceFilter,
                        child: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (_priceFilterOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _minPriceController,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'أدنى سعر',
                        hintStyle: const TextStyle(
                          fontFamily: 'Cairo',
                          color: Color(0xFF9CA3AF),
                          fontSize: 13,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.primary),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _maxPriceController,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'أعلى سعر',
                        hintStyle: const TextStyle(
                          fontFamily: 'Cairo',
                          color: Color(0xFF9CA3AF),
                          fontSize: 13,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.primary),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CupertinoActivityIndicator())
                : _error != null
                    ? Center(
                        child: TextButton(
                          onPressed: () => _reloadListings(),
                          child: Text(
                            '$_error — إعادة',
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      )
                    : Builder(
                        builder: (context) {
                final listings = _listings;
                final filtered = listings.where((entry) {
                  final product =
                      Map<String, dynamic>.from(entry['product'] as Map);
                  final nameAr =
                      product['name_ar']?.toString().toLowerCase() ?? '';
                  final address =
                      product['address']?.toString().toLowerCase() ?? '';
                  final descriptionAr =
                      product['description_ar']?.toString().toLowerCase() ?? '';
                  final neighborhood =
                      product['neighborhood']?.toString().toLowerCase() ?? '';
                  final price = parseProductPrice(product);
                  final minPrice = _minPrice;
                  final maxPrice = _maxPrice;
                  if (minPrice != null && price < minPrice) return false;
                  if (maxPrice != null && price > maxPrice) return false;
                  if (query.isEmpty) return true;
                  return nameAr.contains(query) ||
                      address.contains(query) ||
                      descriptionAr.contains(query) ||
                      neighborhood.contains(query);
                }).toList();

                return RefreshIndicator(
                  onRefresh: () => _reloadListings(),
                  child: ListView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    children: [
                      if (filtered.isEmpty)
                        _EmptyState(
                          message: query.isEmpty && !_hasPriceFilter
                              ? (_isRentMode
                                  ? 'لا توجد عقارات للإيجار بعد'
                                  : 'لا توجد عقارات منشورة بعد')
                              : 'لا توجد نتائج مطابقة',
                        )
                      else
                        ...filtered.map((entry) {
                          final product = Map<String, dynamic>.from(
                            entry['product'] as Map,
                          );
                          final merchant = entry['merchant'] is Map
                              ? Map<String, dynamic>.from(
                                  entry['merchant'] as Map,
                                )
                              : <String, dynamic>{};
                          return _PropertyCard(
                            product: product,
                            merchant: merchant,
                            isRent: _isRentMode,
                          );
                        }),
                      if (_loadingMore)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: CupertinoActivityIndicator()),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          if (!GuestGate.requireAccount(
                            context,
                            message: 'سجّل دخولك لنشر إعلان عقار.',
                          )) {
                            return;
                          }
                          Navigator.of(context).push(
                            CupertinoPageRoute(
                              builder: (_) => RealEstateFormScreen(
                                mode: _isRentMode ? 'rent' : 'sell',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.add),
                        label: Text(
                          _isRentMode ? 'نشر عقار للإيجار' : 'نشر عقار للبيع',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _typeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.accent : const Color(0xFF374151),
            width: 1.2,
          ),
        ),
        child: Text(
          label,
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
}

class _ModeButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primary : const Color(0xFFE8EEF0),
            width: 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? Colors.white : const Color(0xFF5A6B6E),
          ),
        ),
      ),
    );
  }
}

class _PropertyCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final Map<String, dynamic> merchant;
  final bool isRent;

  const _PropertyCard({
    required this.product,
    required this.merchant,
    this.isRent = false,
  });

  String _contactPhone() {
    final merchantPhone =
        MerchantProfileFields.merchantInternalContactPhone(merchant).trim();
    if (product['merchant_phone']?.toString().trim().isNotEmpty == true) {
      return product['merchant_phone'].toString().trim();
    }
    return merchantPhone;
  }

  String? _imageData() {
    final raw = product['gallery_images_base64'];
    if (raw is List) {
      for (final entry in raw) {
        final value = entry?.toString().trim() ?? '';
        if (value.isNotEmpty) return value;
      }
    }
    final single = product['image_base64']?.toString().trim() ?? '';
    if (single.isNotEmpty) return single;
    final asset = product['image']?.toString().trim() ?? '';
    if (asset.isNotEmpty) return asset;
    final subCategoryId = product['sub_category']?.toString();
    final fallback = DummyData.realEstateSubCategories
        .where((entry) => entry.id == subCategoryId)
        .map((entry) => entry.image)
        .firstOrNull;
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final price = (product['price'] as num?)?.toInt() ?? 0;
    final imageData = _imageData();
    final merchantName = merchant['store_name']?.toString().trim();
    final neighborhood = product['neighborhood']?.toString().trim();
    final facade = product['facade']?.toString().trim();
    final floors = product['floor_count'];
    final area = product['area_square_meter'];
    final subCategoryId = product['sub_category']?.toString();
    final propertyType = DummyData.realEstateSubCategories
        .where((entry) => entry.id == subCategoryId)
        .map((entry) => entry.titleAr)
        .firstOrNull;
    final dealLabel = isRent ? 'للإيجار' : 'للبيع';
    final typeLine = [
      if (propertyType != null && propertyType.isNotEmpty) propertyType,
      dealLabel,
    ].join(' · ');

    final detailParts = <String>[];
    if (area != null) detailParts.add('المساحة: $area م²');
    if (floors != null) detailParts.add('نزال: $floors');
    if (facade != null && facade.isNotEmpty) {
      detailParts.add('واجهة: $facade');
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (_) => RealEstateDetailScreen(
                  product: product,
                  merchant: merchant,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product['name_ar']?.toString() ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: AppColors.textPrimary,
                              height: 1.25,
                            ),
                          ),
                          if (typeLine.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              typeLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF7A8A8D),
                              ),
                            ),
                          ],
                          if (neighborhood != null &&
                              neighborhood.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'الحي: $neighborhood',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF5A6B6E),
                              ),
                            ),
                          ],
                          if (detailParts.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              detailParts.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF5A6B6E),
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            '${price.toLocaleString()} د.ع',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ColoredBox(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              child: AppImage(
                                imageData: imageData,
                                width: 96,
                                height: 96,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 6,
                            bottom: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                dealLabel,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (_contactPhone().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  InternalContactButtons.store(
                    merchantPhone: _contactPhone(),
                    storeName: merchantName ??
                        product['name_ar']?.toString() ??
                        'المعلن',
                    chatLabel: isRent ? 'استفسار إيجار' : 'مراسلة',
                    callLabel: 'اتصال',
                    merchantProfile: merchant,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String message;

  const _EmptyState({
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.home_work_outlined,
            size: 48,
            color: Colors.grey,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}
