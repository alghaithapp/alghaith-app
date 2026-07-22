import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// تهيئة SDK إعلانات Google مرة واحدة عند تشغيل التطبيق.
class AdMobService {
  AdMobService._();
  static final AdMobService instance = AdMobService._();

  bool _initialized = false;
  bool get isReady => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    if (kIsWeb) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
    } catch (e) {
      debugPrint('AdMob init failed: $e');
    }
  }
}
