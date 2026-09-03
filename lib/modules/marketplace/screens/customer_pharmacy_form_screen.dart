import 'package:flutter/material.dart';

import 'customer_beauty_form_screen.dart';

/// توافق خلفي — نموذج الصيدلية عبر النموذج الموحّد.
class CustomerPharmacyFormScreen extends StatelessWidget {
  final Map<String, dynamic>? existing;

  const CustomerPharmacyFormScreen({super.key, this.existing});

  @override
  Widget build(BuildContext context) {
    return CustomerBeautyFormScreen(
      serviceSubCategory: 'صيدلية',
      existing: existing,
    );
  }
}
