import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../utils/call_navigation.dart';
import '../../chat/utils/chat_navigation.dart';
import '../../../utils/guest_gate.dart';
import '../../../utils/helpers.dart';
import '../providers/taxi_provider.dart';
import '../utils/taxi_labels.dart';
import 'taxi_driver_contact_buttons.dart';

/// مراسلة + زر اتصال موحّد (داخلي أو خارج التطبيق).
class TaxiPartyContactButtons extends StatelessWidget {
  final String requestId;
  final String otherPartyName;
  final String? externalPhone;
  final String chatLabel;
  final String callLabel;
  /// كلا الزرين بإطار فقط (مثل بطاقة الرحلات المكتملة).
  final bool bothOutlined;
  /// عند تفعيله: زر الاتصال يتصل بالرقم الخارجي مباشرة (بدون نافذة اختيار).
  final bool externalCallDefault;

  /// فتح محادثة بنصف الشاشة (أسلوب Bolt) بدل الشاشة الكاملة.
  final bool halfSheetChat;

  /// رسالة الواتساب الجاهزة — الافتراضي بصيغة الكابتن (شاشة الكابتن).
  /// شاشة الزبون تمرّر رسالة بصيغة الزبون.
  final String? whatsappMessage;

  const TaxiPartyContactButtons({
    super.key,
    required this.requestId,
    required this.otherPartyName,
    this.externalPhone,
    this.chatLabel = 'مراسلة',
    this.callLabel = 'اتصال',
    this.bothOutlined = false,
    this.externalCallDefault = false,
    this.halfSheetChat = false,
    this.whatsappMessage,
  });

  String _resolveChatThreadId(BuildContext context) {
    final explicit = requestId.trim();
    if (explicit.isNotEmpty) return explicit;
    try {
      final active = context.read<TaxiProvider>().currentRequest;
      if (active != null &&
          !active.isCompleted &&
          !active.isCancelled &&
          active.id.trim().isNotEmpty) {
        return active.id.trim();
      }
    } catch (_) {}
    return '';
  }

  Future<void> _openChat(BuildContext context) async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لاستخدام المحادثة الداخلية.',
    )) {
      return;
    }
    final tripId = _resolveChatThreadId(context);
    if (tripId.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكن فتح المحادثة — لا يوجد طلب تكسي نشط.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    await ChatNavigation.openTaxiChat(
      context,
      requestId: tripId,
      otherPartyName: otherPartyName,
      receiverPhone: externalPhone,
      halfSheet: halfSheetChat,
    );
  }

  /// معالج زر الاتصال: خارجي مباشر عند التفعيل (الافتراضي للكابتن)،
  /// وإلا نافذة اختيار (داخلي VoIP أو خارجي برقم الزبون).
  Future<void> _onCallPressed(BuildContext context) async {
    final phone = externalPhone?.trim() ?? '';
    // تطبيق الكابتن بلا مكالمات داخلية: اتصال هاتفي مباشر فقط.
    if ((externalCallDefault || !CallNavigation.isAvailable) && phone.isNotEmpty) {
      await AppHelpers.makePhoneCall(phone);
      return;
    }
    if (!CallNavigation.isAvailable) {
      await CallNavigation.openTaxiCall(
        context,
        requestId: requestId,
        otherPartyName: otherPartyName,
        receiverPhone: phone,
      );
      return;
    }
    await _showCallOptions(context);
  }

  Future<void> _showCallOptions(BuildContext context) async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإجراء مكالمة.',
    )) {
      return;
    }

    final phone = externalPhone?.trim() ?? '';
    final choice = await showModalBottomSheet<_TaxiCallChoice>(      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'اختر نوع الاتصال',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            _CallChoiceTile(
              icon: Icons.phone_in_talk_rounded,
              title: TaxiLabels.driverCallInternalTitle,
              subtitle: TaxiLabels.driverCallInternalSubtitle,
              onTap: () => Navigator.pop(ctx, _TaxiCallChoice.internal),
            ),
            if (phone.isNotEmpty) ...[
              const SizedBox(height: 10),
              _CallChoiceTile(
                icon: Icons.phone_rounded,
                title: TaxiLabels.driverCallExternalTitle,
                subtitle: TaxiLabels.driverCallExternalSubtitle,
                onTap: () => Navigator.pop(ctx, _TaxiCallChoice.external),
              ),
            ],
          ],
        ),
      ),
    );

    if (!context.mounted || choice == null) return;

    switch (choice) {
      case _TaxiCallChoice.internal:
        await CallNavigation.openTaxiCall(
          context,
          requestId: requestId,
          otherPartyName: otherPartyName,
          receiverPhone: phone,
        );
      case _TaxiCallChoice.external:
        await AppHelpers.makePhoneCall(phone);
    }
  }

  ButtonStyle get _outlinedStyle => OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.primary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
      );

  Future<void> _openWhatsApp(BuildContext context) async {
    final phone = externalPhone?.trim() ?? '';
    if (phone.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'رقم الهاتف غير متوفر حالياً',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    await AppHelpers.launchWhatsApp(
      phone,
      whatsappMessage ?? 'مرحباً، أنا كابتن رحلتك في تطبيق الغيث.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final phone = externalPhone?.trim() ?? '';

    final callButton = bothOutlined
        ? OutlinedButton.icon(
            onPressed: () => _onCallPressed(context),
            icon: const Icon(Icons.call, size: 16),
            label: Text(
              callLabel,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: _outlinedStyle,
          )
        : FilledButton.icon(
            onPressed: () => _onCallPressed(context),
            icon: const Icon(Icons.call, size: 16),
            label: Text(
              callLabel,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
          );

    final whatsappButton = FilledButton.icon(
      onPressed: () => _openWhatsApp(context),
      icon: const Icon(Icons.chat, size: 16),
      label: const Text(
        'واتساب',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF25D366),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
      ),
    );

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _openChat(context),
            icon: const Icon(Icons.chat_bubble_outline, size: 16),
            label: Text(
              chatLabel,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: _outlinedStyle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: callButton),
        if (phone.isNotEmpty) ...[
          const SizedBox(width: 8),
          Expanded(child: whatsappButton),
        ],
      ],
    );
  }
}

enum _TaxiCallChoice { internal, external }

class _CallChoiceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _CallChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// للتوافق — يستخدم زر الاتصال الموحّد مع واتساب منفصل إن وُجد رقم.
class TaxiCustomerContactSection extends StatelessWidget {
  final String requestId;
  final String driverName;
  final String? driverPhone;

  const TaxiCustomerContactSection({
    super.key,
    required this.requestId,
    required this.driverName,
    this.driverPhone,
  });

  @override
  Widget build(BuildContext context) {
    final phone = driverPhone?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TaxiPartyContactButtons(
          requestId: requestId,
          otherPartyName: driverName,
          externalPhone: phone.isNotEmpty ? phone : null,
          whatsappMessage:
              'مرحباً ${TaxiLabels.captainTitle(driverName)}، أنا زبون رحلة تكسي في تطبيق الغيث.',
        ),
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 8),
          TaxiDriverContactButtons(
            driverPhone: phone,
            driverName: driverName,
            showCallButton: false,
          ),
        ],
      ],
    );
  }
}
