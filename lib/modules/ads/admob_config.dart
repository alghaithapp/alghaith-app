import 'dart:io';

import 'package:flutter/foundation.dart';

/// معرّفات AdMob للإنتاج — في وضع Debug تُستخدم وحدات اختبار Google تلقائياً.
///
/// لفرض الاختبار حتى في Release: `--dart-define=ADMOB_USE_TEST=true`
class AdMobConfig {
  const AdMobConfig._();

  static const bool _forceTest = bool.fromEnvironment(
    'ADMOB_USE_TEST',
    defaultValue: false,
  );

  /// Debug دائماً يستخدم اختبار Google لتجنب مخالفات السياسة أثناء التطوير.
  static bool get useTestAds => kDebugMode || _forceTest;

  // ── Production (حساب الغيث) ──
  static const String androidAppIdProd =
      'ca-app-pub-5100084329334269~7612099963';
  static const String iosAppIdProd =
      'ca-app-pub-5100084329334269~5286059188';
  static const String androidBannerUnitId =
      'ca-app-pub-5100084329334269/5939925648';
  static const String androidNativeUnitId =
      'ca-app-pub-5100084329334269/6925704257';
  static const String iosBannerUnitId =
      'ca-app-pub-5100084329334269/3893870287';
  static const String iosNativeUnitId =
      'ca-app-pub-5100084329334269/2524164471';

  // ── Google sample (Debug فقط) ──
  static const String androidTestAppId = 'ca-app-pub-3940256099942544~3347511713';
  static const String iosTestAppId = 'ca-app-pub-3940256099942544~1458002511';
  static const String androidTestBanner = 'ca-app-pub-3940256099942544/6300978111';
  static const String iosTestBanner = 'ca-app-pub-3940256099942544/2934735716';
  static const String androidTestNative = 'ca-app-pub-3940256099942544/2247696110';
  static const String iosTestNative = 'ca-app-pub-3940256099942544/3986624511';

  static const String androidAppId = String.fromEnvironment(
    'ADMOB_ANDROID_APP_ID',
    defaultValue: androidAppIdProd,
  );
  static const String iosAppId = String.fromEnvironment(
    'ADMOB_IOS_APP_ID',
    defaultValue: iosAppIdProd,
  );

  static const String _androidBannerProd = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_UNIT_ID',
    defaultValue: androidBannerUnitId,
  );
  static const String _iosBannerProd = String.fromEnvironment(
    'ADMOB_IOS_BANNER_UNIT_ID',
    defaultValue: iosBannerUnitId,
  );
  static const String _androidNativeProd = String.fromEnvironment(
    'ADMOB_ANDROID_NATIVE_UNIT_ID',
    defaultValue: androidNativeUnitId,
  );
  static const String _iosNativeProd = String.fromEnvironment(
    'ADMOB_IOS_NATIVE_UNIT_ID',
    defaultValue: iosNativeUnitId,
  );

  static String get bannerAdUnitId {
    if (useTestAds) {
      return Platform.isIOS ? iosTestBanner : androidTestBanner;
    }
    return Platform.isIOS ? _iosBannerProd : _androidBannerProd;
  }

  static String get nativeAdUnitId {
    if (useTestAds) {
      return Platform.isIOS ? iosTestNative : androidTestNative;
    }
    return Platform.isIOS ? _iosNativeProd : _androidNativeProd;
  }
}
