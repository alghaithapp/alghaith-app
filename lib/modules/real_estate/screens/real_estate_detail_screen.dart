import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../modules/marketplace/screens/shopping_shared_widgets.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/extensions.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/internal_contact_buttons.dart';
import '../../../widgets/product_image_preview.dart';
import '../../../widgets/product_video_player.dart';

class RealEstateDetailScreen extends StatefulWidget {
  final Map<String, dynamic> product;
  final Map<String, dynamic> merchant;

  const RealEstateDetailScreen({
    super.key,
    required this.product,
    this.merchant = const {},
  });

  @override
  State<RealEstateDetailScreen> createState() => _RealEstateDetailScreenState();
}

class _RealEstateDetailScreenState extends State<RealEstateDetailScreen> {
  final PageController _pageController = PageController();
  int _currentImage = 0;

  Map<String, dynamic> get product => widget.product;
  Map<String, dynamic> get merchant => widget.merchant;

  bool get _isRent {
    final mode =
        (product['listing_mode'] ?? product['listingMode'] ?? '').toString();
    return mode == 'rent';
  }

  String get _dealLabel => _isRent ? 'للإيجار' : 'للبيع';

  String? get _propertyType {
    final subCategoryId = product['sub_category']?.toString();
    return DummyData.realEstateSubCategories
        .where((entry) => entry.id == subCategoryId)
        .map((entry) => entry.titleAr)
        .firstOrNull;
  }

  List<String> get _images {
    final values = <String>[];
    final gallery = product['gallery_images_base64'];
    if (gallery is List) {
      for (final entry in gallery) {
        final value = entry?.toString().trim() ?? '';
        if (value.isNotEmpty) values.add(value);
      }
    }
    final single = product['image_base64']?.toString().trim() ?? '';
    if (single.isNotEmpty && !values.contains(single)) {
      values.insert(0, single);
    }
    final asset = product['image']?.toString().trim() ?? '';
    if (values.isEmpty && asset.isNotEmpty) values.add(asset);
    if (values.isEmpty) {
      final subCategoryId = product['sub_category']?.toString();
      final fallback = DummyData.realEstateSubCategories
          .where((entry) => entry.id == subCategoryId)
          .map((entry) => entry.image)
          .firstOrNull;
      if (fallback != null && fallback.isNotEmpty) values.add(fallback);
    }
    return values;
  }

  String get _contactPhone {
    final fromProduct = product['merchant_phone']?.toString().trim() ?? '';
    if (fromProduct.isNotEmpty) return fromProduct;
    return MerchantProfileFields.merchantInternalContactPhone(merchant).trim();
  }

  String get _merchantName {
    final store = merchant['store_name']?.toString().trim() ?? '';
    if (store.isNotEmpty) return store;
    return product['name_ar']?.toString().trim().isNotEmpty == true
        ? product['name_ar'].toString().trim()
        : 'المعلن';
  }

  String get _videoUrl {
    final raw =
        product['videoUrl']?.toString().trim() ??
        product['video_url']?.toString().trim() ??
        '';
    if (raw.isEmpty) return '';
    final uri = Uri.tryParse(raw);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return '';
    }
    return raw;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final images = _images;
    final price = (product['price'] as num?)?.toInt() ?? 0;
    final name = product['name_ar']?.toString().trim() ?? 'تفاصيل العقار';
    final neighborhood = product['neighborhood']?.toString().trim() ??
        product['address']?.toString().trim() ??
        '';
    final facade = product['facade']?.toString().trim() ?? '';
    final floors = product['floor_count'] ?? product['floorCount'];
    final area = product['area_square_meter'] ?? product['areaSquareMeter'];
    final description = product['description_ar']?.toString().trim() ?? '';
    final typeLine = [
      if (_propertyType != null && _propertyType!.isNotEmpty) _propertyType!,
      _dealLabel,
    ].join(' · ');

    final specs = <({IconData icon, String label, String value})>[
      if (neighborhood.isNotEmpty)
        (
          icon: CupertinoIcons.location_solid,
          label: 'الحي',
          value: neighborhood,
        ),
      if (facade.isNotEmpty)
        (
          icon: Icons.crop_landscape_rounded,
          label: 'الواجهة',
          value: facade,
        ),
      if (floors != null)
        (
          icon: Icons.layers_outlined,
          label: 'النزال',
          value: floors.toString(),
        ),
      if (area != null)
        (
          icon: Icons.square_foot_rounded,
          label: 'المساحة',
          value: '$area م²',
        ),
      if (_propertyType != null && _propertyType!.isNotEmpty)
        (
          icon: Icons.home_work_outlined,
          label: 'نوع العقار',
          value: _propertyType!,
        ),
      (
        icon: Icons.sell_outlined,
        label: 'نوع العرض',
        value: _dealLabel,
      ),
    ];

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
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 52),
                        child: Text(
                          'تفاصيل العقار',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: ShopBackButton(onPrimary: true),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                _Gallery(
                  images: images,
                  controller: _pageController,
                  currentIndex: _currentImage,
                  title: name,
                  dealLabel: _dealLabel,
                  onPageChanged: (index) {
                    setState(() => _currentImage = index);
                  },
                ),
                if (_videoUrl.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: ProductVideoPlayer(url: _videoUrl),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                      ),
                      if (typeLine.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          typeLine,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF7A8A8D),
                          ),
                        ),
                      ],
                      if (_merchantName.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'المعلن: $_merchantName',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF5A6B6E),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        price > 0
                            ? '${price.toLocaleString()} د.ع'
                            : 'السعر غير متوفر',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: price > 0
                              ? AppColors.primary
                              : const Color(0xFF9CA3AF),
                        ),
                      ),
                      if (specs.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const Text(
                          'مواصفات العقار',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...specs.map(
                          (spec) => _SpecRow(
                            icon: spec.icon,
                            label: spec.label,
                            value: spec.value,
                          ),
                        ),
                      ],
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const Text(
                          'الوصف',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE8EEF0)),
                          ),
                          child: Text(
                            description,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              height: 1.75,
                              color: Color(0xFF555555),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_contactPhone.isNotEmpty)
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: InternalContactButtons.store(
                  merchantPhone: _contactPhone,
                  storeName: _merchantName,
                  chatLabel: _isRent ? 'استفسار إيجار' : 'مراسلة',
                  callLabel: 'اتصال',
                  merchantProfile: merchant,
                  externalContact: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Gallery extends StatelessWidget {
  final List<String> images;
  final PageController controller;
  final int currentIndex;
  final String title;
  final String dealLabel;
  final ValueChanged<int> onPageChanged;

  const _Gallery({
    required this.images,
    required this.controller,
    required this.currentIndex,
    required this.title,
    required this.dealLabel,
    required this.onPageChanged,
  });

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).width * 0.72;
    if (images.isEmpty) {
      return SizedBox(
        height: height,
        child: ColoredBox(
          color: AppColors.primary.withValues(alpha: 0.08),
          child: const Center(
            child: Icon(
              Icons.home_work_outlined,
              size: 56,
              color: Color(0xFF9CA3AF),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: controller,
            itemCount: images.length,
            onPageChanged: onPageChanged,
            itemBuilder: (context, index) {
              final image = images[index];
              return GestureDetector(
                onTap: () => showProductImagePreview(
                  context,
                  imageData: image,
                  title: title,
                ),
                child: ColoredBox(
                  color: AppColors.primary.withValues(alpha: 0.06),
                  child: AppImage(
                    imageData: image,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: height,
                  ),
                ),
              );
            },
          ),
          Positioned(
            right: 12,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                dealLabel,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          if (images.length > 1)
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${currentIndex + 1} / ${images.length}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          if (images.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(images.length, (index) {
                  final active = index == currentIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 16 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SpecRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EEF0)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF5A6B6E),
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
