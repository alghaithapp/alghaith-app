import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../models/app_models.dart';
import '../../../utils/extensions.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/product_image_preview.dart';
import '../../../widgets/product_video_player.dart';

class ProductDetailsScreen extends StatefulWidget {
  final ListItem item;
  final void Function(BuildContext context)? onPrimaryAction;
  final String? primaryActionLabel;
  final Widget? footer;

  const ProductDetailsScreen({
    super.key,
    required this.item,
    this.onPrimaryAction,
    this.primaryActionLabel,
    this.footer,
  });

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  final PageController _pageController = PageController();
  int _currentImage = 0;

  List<String> get _images {
    final values = <String>[
      if ((widget.item.imageBase64 ?? '').trim().isNotEmpty)
        widget.item.imageBase64!.trim()
      else if (widget.item.image.trim().isNotEmpty)
        widget.item.image.trim(),
      ...widget.item.galleryImagesBase64.map((image) => image.trim()),
    ];
    return values.where((image) => image.isNotEmpty).toSet().toList();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final images = _images;
    final hasAction = widget.onPrimaryAction != null && item.isAvailable;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F9),
      appBar: AppBar(
        title: Text(
          item.nameAr,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: true,
      ),
      bottomNavigationBar: hasAction
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: CupertinoButton(
                color: const Color(0xFFF5A01D),
                borderRadius: BorderRadius.circular(16),
                onPressed: () => widget.onPrimaryAction!(context),
                child: Text(
                  widget.primaryActionLabel?.trim().isNotEmpty == true
                      ? widget.primaryActionLabel!
                      : 'أضف للسلة',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            )
          : null,
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _ProductGallery(
              images: images,
              controller: _pageController,
              currentIndex: _currentImage,
              title: item.nameAr,
              onPageChanged: (index) {
                setState(() => _currentImage = index);
              },
            ),
            if ((item.videoUrl ?? '').trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ProductVideoPlayer(url: item.videoUrl!.trim()),
              ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.nameAr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  if ((item.merchantStoreName ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      item.merchantStoreName!,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color: CupertinoColors.systemGrey,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    item.price > 0
                        ? '${item.price.toPrice()} ${item.category == 'cars' ? '\$' : 'د.ع'}'
                        : 'السعر غير متوفر',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: item.price > 0
                          ? const Color(0xFFF5A01D)
                          : CupertinoColors.systemGrey,
                    ),
                  ),
                  if (_detailChips(item).isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _detailChips(item),
                    ),
                  ],
                  if (item.descriptionAr.trim().isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'وصف المنتج',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.descriptionAr.trim(),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        height: 1.75,
                        color: Color(0xFF555555),
                      ),
                    ),
                  ],
                  if (widget.footer != null) ...[
                    const SizedBox(height: 22),
                    widget.footer!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _detailChips(ListItem item) {
    final details = <({IconData icon, String label})>[
      if ((item.address ?? '').trim().isNotEmpty)
        (icon: CupertinoIcons.location_solid, label: item.address!.trim()),
      if (item.carYear != null)
        (icon: CupertinoIcons.calendar, label: 'موديل ${item.carYear}'),
      if ((item.carColor ?? '').trim().isNotEmpty)
        (icon: CupertinoIcons.color_filter, label: item.carColor!.trim()),
      if ((item.paymentMethod ?? '').trim().isNotEmpty)
        (
          icon: CupertinoIcons.money_dollar_circle,
          label: item.paymentMethod!.trim(),
        ),
      if (item.prepMinutes != null && item.prepMinutes! > 0)
        (
          icon: CupertinoIcons.clock,
          label: 'التحضير ${item.prepMinutes} دقيقة',
        ),
    ];

    return details
        .map(
          (detail) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x14000000)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(detail.icon, size: 15, color: const Color(0xFFF5A01D)),
                const SizedBox(width: 6),
                Text(
                  detail.label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        )
        .toList();
  }
}

class _ProductGallery extends StatelessWidget {
  final List<String> images;
  final PageController controller;
  final int currentIndex;
  final String title;
  final ValueChanged<int> onPageChanged;

  const _ProductGallery({
    required this.images,
    required this.controller,
    required this.currentIndex,
    required this.title,
    required this.onPageChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) {
      return const AppImage(
        height: 310,
        width: double.infinity,
        imageData: '',
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 310,
          child: PageView.builder(
            controller: controller,
            itemCount: images.length,
            onPageChanged: onPageChanged,
            itemBuilder: (context, index) => GestureDetector(
              onTap: () => showProductImagePreview(
                context,
                imageData: images[index],
                title: title,
              ),
              child: AppImage(
                imageData: images[index],
                width: double.infinity,
                height: 310,
              ),
            ),
          ),
        ),
        if (images.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                images.length,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: currentIndex == index ? 20 : 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: currentIndex == index
                        ? const Color(0xFFF5A01D)
                        : const Color(0xFFD4D4D4),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
