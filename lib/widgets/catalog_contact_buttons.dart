import 'package:flutter/material.dart';

import '../core/utils/phone_utils.dart';
import '../models/app_models.dart';
import '../utils/helpers.dart';
import '../widgets/internal_contact_buttons.dart';
import '../widgets/whatsapp_icon.dart';

/// أزرار تواصل لإعلانات الكتالوج: مراسلة + اتصال داخلي + واتساب.
class CatalogContactButtons extends StatelessWidget {
  final ListItem item;
  final String? inquiryMessage;

  const CatalogContactButtons({
    super.key,
    required this.item,
    this.inquiryMessage,
  });

  String? get _merchantPhone {
    final phone = item.merchantPhone?.trim() ?? '';
    return phone.isNotEmpty ? phone : null;
  }

  /// رقم واتساب: واتساب التاجر إن وُجد، وإلا رقم التواصل في الإعلان، وإلا هاتف الحساب.
  String? get _whatsappPhone {
    if (item.merchantShowWhatsAppToCustomers == false) {
      // لا نعرض واتساب التاجر المخفي، لكن نسمح برقم تواصل الإعلان إن وُجد.
      final contact = _contactPhoneFromListing;
      if (contact != null) return contact;
      return null;
    }

    final wa = item.merchantWhatsApp?.trim() ?? '';
    if (wa.isNotEmpty) return wa;

    final contact = _contactPhoneFromListing;
    if (contact != null) return contact;

    return _merchantPhone;
  }

  String? get _contactPhoneFromListing {
    final candidates = [
      item.actionLabelEn.trim(),
      item.actionLabelAr.trim(),
    ];
    for (final raw in candidates) {
      if (!_looksLikePhone(raw)) continue;
      return raw;
    }
    return null;
  }

  bool _looksLikePhone(String value) {
    final digits = PhoneUtils.digitsOnly(value);
    return digits.length >= 10;
  }

  String get _storeName => item.merchantStoreName?.trim().isNotEmpty == true
      ? item.merchantStoreName!.trim()
      : item.nameAr;

  Future<void> _openWhatsApp() async {
    final raw = _whatsappPhone;
    if (raw == null || raw.trim().isEmpty) return;
    final digits = PhoneUtils.digitsOnly(PhoneUtils.normalize(raw));
    if (digits.isEmpty) return;
    final message = (inquiryMessage?.trim().isNotEmpty == true)
        ? inquiryMessage!.trim()
        : 'مرحباً، أريد الاستفسار عن: ${item.nameAr}';
    await AppHelpers.launchWhatsApp(digits, message);
  }

  @override
  Widget build(BuildContext context) {
    final merchantPhone = _merchantPhone;
    final whatsappPhone = _whatsappPhone;

    if (merchantPhone == null && whatsappPhone == null) {
      return const Text(
        'لا يتوفر تواصل مع التاجر لهذا الإعلان حالياً.',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          color: Colors.grey,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (merchantPhone != null)
          InternalContactButtons.store(
            merchantPhone: merchantPhone,
            storeName: _storeName,
            merchantProfile: {
              if (item.merchantOpenTime != null)
                'open_time': item.merchantOpenTime,
              if (item.merchantCloseTime != null)
                'close_time': item.merchantCloseTime,
              'is_open': item.merchantIsOpen ?? true,
            },
            chatLabel: 'مراسلة التاجر',
          ),
        if (whatsappPhone != null) ...[
          if (merchantPhone != null) const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _openWhatsApp,
            icon: const WhatsAppIcon(size: 18),
            label: const Text(
              'تواصل عبر واتساب',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ],
      ],
    );
  }
}
