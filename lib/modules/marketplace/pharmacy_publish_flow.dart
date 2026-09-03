import 'package:flutter/material.dart';

import 'beauty_publish_flow.dart';

/// توافق خلفي — يفتح نشر الصيدلية عبر مسار الصحة والجمال الموحّد.
class PharmacyPublishFlow {
  const PharmacyPublishFlow._();

  static Future<bool?> open(BuildContext context) =>
      BeautyPublishFlow.open(context, serviceSubCategory: 'صيدلية');

  static Future<void> resumeAfterLogin(BuildContext context) =>
      BeautyPublishFlow.resumeAfterLogin(
        context,
        serviceSubCategory: 'صيدلية',
      );
}
