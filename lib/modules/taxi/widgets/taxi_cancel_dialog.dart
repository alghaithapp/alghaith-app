import 'package:flutter/material.dart';

import '../../../widgets/cancel_reason_picker_dialog.dart';

/// يطلب من الزبون اختيار سبب إلغاء رحلة التكسي.
Future<String?> showTaxiCancelDialog(BuildContext context) {
  return showCancelReasonPickerDialog(
    context,
    title: 'إلغاء الرحلة',
    subtitle: 'اختر سبب الإلغاء قبل تأكيد الطلب.',
    options: CancelReasonPresets.taxi,
  );
}
