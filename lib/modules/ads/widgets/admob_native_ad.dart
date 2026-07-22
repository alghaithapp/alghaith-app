import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../admob_config.dart';
import '../admob_service.dart';

/// Native Advanced عبر قالب Google الصغير — بدون factory منصّي مخصص.
class AdMobNativeAd extends StatefulWidget {
  const AdMobNativeAd({
    super.key,
    this.height = 96,
    this.enabled = true,
  });

  final double height;
  final bool enabled;

  @override
  State<AdMobNativeAd> createState() => _AdMobNativeAdState();
}

class _AdMobNativeAdState extends State<AdMobNativeAd> {
  NativeAd? _nativeAd;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.enabled && !kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void didUpdateWidget(covariant AdMobNativeAd oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled) {
      _disposeAd();
    } else if (!oldWidget.enabled && widget.enabled) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!widget.enabled || kIsWeb || !mounted) return;
    await AdMobService.instance.initialize();
    if (!mounted || !AdMobService.instance.isReady) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final primary = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondary = isDark ? Colors.white70 : const Color(0xFF64748B);

    final ad = NativeAd(
      adUnitId: AdMobConfig.nativeAdUnitId,
      request: const AdRequest(),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _nativeAd = ad as NativeAd;
            _loaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('Native failed: ${error.message}');
          ad.dispose();
          if (mounted) {
            setState(() {
              _nativeAd = null;
              _loaded = false;
            });
          }
        },
      ),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
        mainBackgroundColor: bg,
        cornerRadius: 12,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: const Color(0xFF0EA5E9),
          style: NativeTemplateFontStyle.bold,
          size: 13.0,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: primary,
          style: NativeTemplateFontStyle.bold,
          size: 13.0,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: secondary,
          style: NativeTemplateFontStyle.normal,
          size: 11.0,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: secondary,
          style: NativeTemplateFontStyle.normal,
          size: 11.0,
        ),
      ),
    );

    await ad.load();
  }

  void _disposeAd() {
    _nativeAd?.dispose();
    _nativeAd = null;
    _loaded = false;
  }

  @override
  void dispose() {
    _disposeAd();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !_loaded || _nativeAd == null) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: AdWidget(ad: _nativeAd!),
          ),
        ),
      ),
    );
  }
}
