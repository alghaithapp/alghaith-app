import 'package:flutter/material.dart';

import '../../../widgets/app_image.dart';

/// بانر فئات الـ hub — عرض كامل بدون قص (لا cover/zoom عمودي).
class HubBannerImage extends StatelessWidget {
  const HubBannerImage({
    super.key,
    required this.imageData,
    required this.width,
    required this.height,
  });

  final String imageData;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: AppImage(
        imageData: imageData,
        width: width,
        height: height,
        fit: BoxFit.contain,
      ),
    );
  }
}
