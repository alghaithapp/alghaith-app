import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/global_store.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/whatsapp_icon.dart';

/// تواصل مباشر فقط مع متجر «التسوق من الخارج».
/// لا يفتح محادثة داخل التطبيق ولا سلة مشتريات.
class GlobalStoreContactButtons extends StatelessWidget {
  final GlobalStore store;
  final bool showPhone;

  const GlobalStoreContactButtons({
    super.key,
    required this.store,
    this.showPhone = true,
  });

  String? get _whatsapp => _internationalDigits(store.whatsapp);
  String? get _phone => _internationalDigits(store.phone);

  /// لا نفترض دولة لأي رقم محلي. نقبل الصيغة الدولية الصريحة،
  /// ونترك الرقم المحلي كما هو للعرض/الإدارة.
  String? _internationalDigits(String? value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return null;
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.startsWith('00')) digits = digits.replaceFirst(RegExp(r'^00'), '');
    if (digits.startsWith('0')) return null;
    if (digits.length < 10 || digits.length > 15) return null;
    return digits;
  }

  Future<void> _whatsappContact() async {
    final phone = _whatsapp;
    if (phone == null) return;
    await AppHelpers.launchWhatsApp(
      phone,
      'مرحباً ${store.storeName}، تواصلت معكم من قسم التسوق من الخارج في تطبيق الغيث.',
    );
  }

  Future<void> _phoneContact() async {
    final phone = _phone ?? _whatsapp;
    if (phone == null) return;
    await AppHelpers.makePhoneCall(phone);
  }

  @override
  Widget build(BuildContext context) {
    final hasWhatsapp = _whatsapp != null;
    final hasPhone = showPhone && _phone != null;
    if (!hasWhatsapp && !hasPhone) {
      return const Text(
        'لم يضف المتجر رقماً دولياً صالحاً للتواصل بعد.',
        style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.grey),
      );
    }

    return Row(
      children: [
        if (hasPhone) ...[
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _phoneContact,
              icon: const Icon(Icons.phone_rounded, size: 18),
              label: const Text(
                'اتصال',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          if (hasWhatsapp) const SizedBox(width: 8),
        ],
        if (hasWhatsapp)
          Expanded(
            child: FilledButton.icon(
              onPressed: _whatsappContact,
              icon: const WhatsAppIcon(size: 18),
              label: const Text(
                'واتساب',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
