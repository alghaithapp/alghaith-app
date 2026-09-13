import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../widgets/app_image.dart';

/// بانر فئات الـ hub — cover مع تقليل زوم خفيف على iPhone فقط.
class HubBannerImage extends StatelessWidget {
  /// على iPhone الصورة تظهر مكبّرة أكثر؛ نخفّض الزوم 25% هناك فقط.
  static const double iosCoverScale = 0.75;

  const HubBannerImage({
    super.key,
    required this.imageData,
    required this.width,
    required this.height,
    this.coverScale,
  });

  final String imageData;
  final double width;
  final double height;

  /// null = تلقائي حسب المنصة (1.0 أندرويد، 0.75 iPhone).
  final double? coverScale;

  static bool get _isIos => !kIsWeb && Platform.isIOS;

  static double coverScaleForPlatform() =>
      _isIos ? iosCoverScale : 1.0;

  @override
  Widget build(BuildContext context) {
    final zoom = (coverScale ?? coverScaleForPlatform()).clamp(0.5, 1.0);

    if (zoom >= 0.999) {
      return SizedBox(
        width: width,
        height: height,
        child: AppImage(
          imageData: imageData,
          width: width,
          height: height,
          fit: BoxFit.cover,
        ),
      );
    }

    final fillW = width / zoom;
    final fillH = height / zoom;

    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        child: OverflowBox(
          maxWidth: fillW,
          maxHeight: fillH,
          alignment: Alignment.center,
          child: AppImage(
            imageData: imageData,
            width: fillW,
            height: fillH,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
