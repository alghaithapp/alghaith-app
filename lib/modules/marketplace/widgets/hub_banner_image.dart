import 'package:flutter/material.dart';

import '../../../services/image_storage_service.dart';
import '../../../widgets/app_image.dart';

/// بانر بعرض ثابت (fitWidth) مع ملء الفراغ العمودي دون تغيير العرض.
class HubBannerImage extends StatefulWidget {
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
  State<HubBannerImage> createState() => _HubBannerImageState();
}

class _HubBannerImageState extends State<HubBannerImage> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  Size? _sourceSize;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImageSize();
  }

  @override
  void didUpdateWidget(HubBannerImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageData != widget.imageData) {
      _detachListener();
      _sourceSize = null;
      _resolveImageSize();
    }
  }

  void _detachListener() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _resolveImageSize() {
    _detachListener();
    final ref = ImageStorageService.normalizeImageRef(widget.imageData);
    if (ref == null || ref.isEmpty) return;

    final ImageProvider<Object> provider;
    if (ImageStorageService.isRemoteUrl(ref)) {
      provider = NetworkImage(ref);
    } else if (ref.startsWith('assets/')) {
      provider = AssetImage(ImageStorageService.bundledAssetFallbacks(ref).first);
    } else {
      return;
    }

    final stream = provider.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      setState(() {
        _sourceSize = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        );
      });
    });
    stream.addListener(_listener!);
    _stream = stream;
  }

  @override
  void dispose() {
    _detachListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    final height = widget.height;
    final source = _sourceSize;

    Widget image = AppImage(
      imageData: widget.imageData,
      width: width,
      fit: BoxFit.fitWidth,
    );

    if (source != null && source.width > 0 && source.height > 0) {
      final heightAtFitWidth = width * source.height / source.width;
      if (heightAtFitWidth < height - 0.5) {
        final scaleY = height / heightAtFitWidth;
        image = Transform.scale(
          scaleX: 1,
          scaleY: scaleY,
          alignment: Alignment.center,
          child: AppImage(
            imageData: widget.imageData,
            width: width,
            fit: BoxFit.fitWidth,
          ),
        );
      } else if (heightAtFitWidth > height + 0.5) {
        image = SizedBox(
          width: width,
          height: heightAtFitWidth,
          child: AppImage(
            imageData: widget.imageData,
            width: width,
            fit: BoxFit.fitWidth,
          ),
        );
      }
    }

    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        child: Center(child: image),
      ),
    );
  }
}
