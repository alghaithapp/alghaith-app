import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../services/image_storage_service.dart';
import '../../../widgets/app_image.dart';

/// بانر فئات الـ hub — يملأ عرض الكارت بالكامل بدون أي قص:
/// ارتفاع الكارت يتكيّف مع الأبعاد الحقيقية للصورة.
class HubBannerImage extends StatefulWidget {
  const HubBannerImage({super.key, required this.imageData});

  final String imageData;

  @override
  State<HubBannerImage> createState() => _HubBannerImageState();
}

class _HubBannerImageState extends State<HubBannerImage> {
  /// نسبة مؤقتة (عرض/ارتفاع) قريبة من شكل البانر السابق (~150px) حتى
  /// تُقاس أبعاد الصورة — تمنع انهيار الكارت إلى صفر أثناء التحميل.
  static const double _fallbackAspect = 2.3;

  /// نسب الأبعاد المقاسة — لا يُعاد قياسها عند كل تمرير أو إعادة بناء.
  static final Map<String, double> _aspectCache = {};

  double? _aspect;
  bool _resolveRequested = false;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  List<String> _assetCandidates = const [];
  int _assetIndex = 0;
  String _cacheKey = '';

  @override
  void didUpdateWidget(HubBannerImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageData != widget.imageData) {
      _unsubscribe();
      _aspect = null;
      _resolveRequested = false;
    }
  }

  @override
  void dispose() {
    _unsubscribe();
    super.dispose();
  }

  void _unsubscribe() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    _stream = null;
    _listener = null;
  }

  void _resolveAspect(int preferredWidth) {
    final normalized =
        ImageStorageService.normalizeImageRef(widget.imageData) ?? '';
    if (normalized.isEmpty) return;
    _cacheKey = normalized;
    _assetCandidates = const [];
    _assetIndex = 0;
    final cached = _aspectCache[normalized];
    if (cached != null) {
      _aspect = cached;
      return;
    }

    if (ImageStorageService.isRemoteUrl(normalized)) {
      final url = ImageStorageService.pickVariantUrl(
            normalized,
            preferredWidth: preferredWidth,
          ) ??
          normalized;
      _listen(CachedNetworkImageProvider(url));
      return;
    }

    var base64String = normalized;
    if (base64String.contains('base64,')) {
      base64String = base64String.split('base64,').last;
    }
    if (base64String.startsWith('iVBOR') ||
        base64String.startsWith('/9j/') ||
        base64String.startsWith('R0lG') ||
        base64String.startsWith('UklGR')) {
      try {
        _listen(MemoryImage(base64Decode(base64String)));
      } catch (_) {}
      return;
    }

    _assetCandidates = ImageStorageService.bundledAssetFallbacks(normalized);
    _assetIndex = 0;
    _resolveNextAsset();
  }

  void _resolveNextAsset() {
    if (_assetIndex >= _assetCandidates.length) return;
    _listen(AssetImage(_assetCandidates[_assetIndex]));
  }

  void _listen(ImageProvider provider) {
    _unsubscribe();
    final stream = provider.resolve(const ImageConfiguration());
    _stream = stream;
    _listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        final w = info.image.width;
        final h = info.image.height;
        if (w <= 0 || h <= 0) return;
        final aspect = w / h;
        _aspectCache[_cacheKey] = aspect;
        // synchronousCall = الصورة كانت في كاش ImageCache فوصلت أثناء build
        // الحالي — تعيين مباشر بدون setState (يُقرأ في نفس البناء).
        if (synchronousCall) {
          _aspect = aspect;
        } else if (mounted) {
          setState(() => _aspect = aspect);
        }
      },
      onError: (Object _, StackTrace? __) {
        // جرّب امتداد الأصل البديل التالي (png/jpg/webp…) إن وُجد.
        if (_assetIndex + 1 < _assetCandidates.length) {
          _assetIndex += 1;
          _resolveNextAsset();
        }
      },
    );
    stream.addListener(_listener!);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (!width.isFinite || width <= 0) return const SizedBox.shrink();
        if (!_resolveRequested) {
          _resolveRequested = true;
          _resolveAspect(width.round().clamp(64, 1024));
        }
        final height = width / (_aspect ?? _fallbackAspect);
        return SizedBox(
          width: width,
          height: height,
          child: AppImage(
            imageData: widget.imageData,
            width: width,
            height: height,
            fit: BoxFit.cover,
          ),
        );
      },
    );
  }
}
