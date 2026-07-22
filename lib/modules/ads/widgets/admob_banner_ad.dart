import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../admob_config.dart';
import '../admob_service.dart';

/// بانر تكيّفي مضغوط — يختفي تلقائياً عند فشل التحميل.
class AdMobBannerAd extends StatefulWidget {
  const AdMobBannerAd({
    super.key,
    this.maxHeight = 50,
    this.enabled = true,
  });

  final double maxHeight;
  final bool enabled;

  @override
  State<AdMobBannerAd> createState() => _AdMobBannerAdState();
}

class _AdMobBannerAdState extends State<AdMobBannerAd> {
  BannerAd? _banner;
  AdSize? _adSize;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.enabled && !kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void didUpdateWidget(covariant AdMobBannerAd oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled) {
      _disposeBanner();
      if (mounted) setState(() {});
    } else if (!oldWidget.enabled && widget.enabled) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!widget.enabled || kIsWeb || !mounted) return;
    await AdMobService.instance.initialize();
    if (!mounted || !AdMobService.instance.isReady) return;

    final width = MediaQuery.sizeOf(context).width.truncate();
    if (width <= 0) return;

    final size = AdSize.getInlineAdaptiveBannerAdSize(
      width,
      widget.maxHeight.truncate().clamp(32, 100),
    );

    final ad = BannerAd(
      adUnitId: AdMobConfig.bannerAdUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) async {
          final banner = ad as BannerAd;
          final platformSize = await banner.getPlatformAdSize();
          if (!mounted) {
            banner.dispose();
            return;
          }
          setState(() {
            _banner = banner;
            _adSize = platformSize ?? AdSize.banner;
            _loaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('Banner failed: ${error.message}');
          ad.dispose();
          if (mounted) {
            setState(() {
              _banner = null;
              _adSize = null;
              _loaded = false;
            });
          }
        },
      ),
    );

    await ad.load();
  }

  void _disposeBanner() {
    _banner?.dispose();
    _banner = null;
    _adSize = null;
    _loaded = false;
  }

  @override
  void dispose() {
    _disposeBanner();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !_loaded || _banner == null || _adSize == null) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      width: _adSize!.width.toDouble(),
      height: _adSize!.height.toDouble(),
      child: AdWidget(ad: _banner!),
    );
  }
}
