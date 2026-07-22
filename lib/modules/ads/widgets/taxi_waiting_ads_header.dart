import 'package:flutter/material.dart';

import 'admob_banner_ad.dart';
import 'admob_native_ad.dart';

/// شريط إعلانات أعلى شاشة البحث عن سائق (Native + Banner) بدون تمرير.
class TaxiWaitingAdsHeader extends StatelessWidget {
  const TaxiWaitingAdsHeader({
    super.key,
    this.enabled = true,
  });

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AdMobNativeAd(enabled: enabled, height: 90),
        const SizedBox(height: 4),
        Center(
          child: AdMobBannerAd(enabled: enabled, maxHeight: 50),
        ),
      ],
    );
  }
}
