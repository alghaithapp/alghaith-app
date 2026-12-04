import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/phone_utils.dart';
import '../utils/call_navigation.dart';
import '../modules/chat/utils/chat_navigation.dart';
import '../utils/guest_gate.dart';
import '../utils/helpers.dart';
import '../utils/merchant_profile_fields.dart';
import '../utils/store_chat_thread.dart';

/// أزرار تواصل داخلية — مراسلة + مكالمة صوتية داخل التطبيق فقط.
class InternalContactButtons extends StatelessWidget {
  final String threadType;
  final String threadId;
  final String otherPartyName;
  final String? receiverPhone;
  final String chatLabel;
  final String callLabel;
  final Map<String, dynamic>? merchantProfile;
  /// true = زرّان ممتلئان تركوازيان (موكاب الصيدلية/العيادة/الصالون)
  final bool filledPair;
  /// true = عند الضغط يظهر اختيار: داخل التطبيق أو خارجية (واتساب / اتصال هاتفي)
  final bool externalContact;

  const InternalContactButtons({
    super.key,
    required this.threadType,
    required this.threadId,
    required this.otherPartyName,
    this.receiverPhone,
    this.chatLabel = 'مراسلة',
    this.callLabel = 'اتصال',
    this.merchantProfile,
    this.filledPair = false,
    this.externalContact = false,
  });

  factory InternalContactButtons.order({
    required String orderId,
    required String otherPartyName,
    String? receiverPhone,
    Map<String, dynamic>? merchantProfile,
    String chatLabel = 'مراسلة',
    String callLabel = 'اتصال',
  }) {
    return InternalContactButtons(
      threadType: 'order',
      threadId: orderId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
      merchantProfile: merchantProfile,
      chatLabel: chatLabel,
      callLabel: callLabel,
    );
  }

  factory InternalContactButtons.taxi({
    required String requestId,
    required String otherPartyName,
    String? receiverPhone,
    String chatLabel = 'مراسلة',
    String callLabel = 'اتصال',
  }) {
    return InternalContactButtons(
      threadType: 'taxi',
      threadId: requestId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
      chatLabel: chatLabel,
      callLabel: callLabel,
    );
  }

  factory InternalContactButtons.store({
    required String merchantPhone,
    required String storeName,
    Map<String, dynamic>? merchantProfile,
    String? serviceId,
    String? serviceSubCategory,
    String chatLabel = 'مراسلة',
    String callLabel = 'اتصال',
    bool filledPair = false,
    bool externalContact = false,
  }) {
    final phone = merchantPhone.trim();
    final threadId = StoreChatThread.buildId(
      phone,
      serviceId: serviceId,
      serviceSubCategory: serviceSubCategory,
      merchantProfile: merchantProfile,
    );
    return InternalContactButtons(
      threadType: 'store',
      threadId: threadId,
      otherPartyName: storeName,
      receiverPhone: phone,
      merchantProfile: merchantProfile,
      chatLabel: chatLabel,
      callLabel: callLabel,
      filledPair: filledPair,
      externalContact: externalContact,
    );
  }

  bool get _canCall {
    if (threadType == 'taxi' && threadId.trim().isNotEmpty) {
      return MerchantProfileFields.isAcceptingCustomerCalls(merchantProfile);
    }
    return (receiverPhone?.trim().isNotEmpty ?? false) &&
        MerchantProfileFields.isAcceptingCustomerCalls(merchantProfile);
  }

  String? get _callsBlockedMessage =>
      MerchantProfileFields.callsUnavailableMessageAr(merchantProfile);

  Future<void> _openChat(BuildContext context) async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لاستخدام المحادثة الداخلية.',
    )) {
      return;
    }
    if (threadType == 'taxi') {
      await ChatNavigation.openTaxiChat(
        context,
        requestId: threadId,
        otherPartyName: otherPartyName,
        receiverPhone: receiverPhone,
      );
      return;
    }
    await ChatNavigation.open(
      context,
      threadType: threadType,
      threadId: threadId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
      merchantProfile: merchantProfile,
    );
  }

  String get _waPhone {
    final normalized = PhoneUtils.normalize(receiverPhone ?? '');
    return normalized.replaceAll('+', '');
  }

  void _openWhatsApp() {
    final wa = _waPhone;
    if (wa.isEmpty) return;
    AppHelpers.launchWhatsApp(wa, 'مرحباً، بخصوص إعلانك في تطبيق الغيث.');
  }

  void _showContactSheet(
    BuildContext context, {
    required String title,
    required List<Widget> options,
  }) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              ...options,
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    return ListTile(
      leading: Icon(icon, color: color ?? AppColors.primary),
      title: Text(
        label,
        style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
      ),
      onTap: onTap,
    );
  }

  void _onChatPressed(BuildContext context) {
    if (!externalContact || _waPhone.isEmpty) {
      _openChat(context);
      return;
    }
    _showContactSheet(
      context,
      title: 'مراسلة $otherPartyName',
      options: [
        _sheetOption(
          icon: Icons.chat_bubble_outline,
          label: 'مراسلة داخل التطبيق',
          onTap: () {
            Navigator.of(context).pop();
            _openChat(context);
          },
        ),
        _sheetOption(
          icon: Icons.message,
          label: 'مراسلة عبر واتساب',
          color: const Color(0xFF25D366),
          onTap: () {
            Navigator.of(context).pop();
            _openWhatsApp();
          },
        ),
      ],
    );
  }

  void _onCallPressed(BuildContext context) {
    final externalPhone = (receiverPhone ?? '').trim();
    // تطبيق الكابتن بلا مكالمات داخلية: اتصال هاتفي مباشر فقط.
    if (!CallNavigation.isAvailable && externalPhone.isNotEmpty) {
      AppHelpers.makePhoneCall(externalPhone);
      return;
    }
    if (!externalContact || externalPhone.isEmpty) {
      _startCall(context);
      return;
    }
    _showContactSheet(
      context,
      title: 'اتصال بـ $otherPartyName',
      options: [
        _sheetOption(
          icon: Icons.call,
          label: 'اتصال داخل التطبيق',
          onTap: () {
            Navigator.of(context).pop();
            _startCall(context);
          },
        ),
        _sheetOption(
          icon: Icons.phone_forwarded,
          label: 'اتصال خارج التطبيق',
          onTap: () {
            Navigator.of(context).pop();
            AppHelpers.makePhoneCall(externalPhone);
          },
        ),
      ],
    );
  }

  Future<void> _startCall(BuildContext context) async {
    final phone = receiverPhone?.trim() ?? '';
    if (phone.isEmpty && threadType != 'taxi') return;

    final blocked = _callsBlockedMessage;
    if (blocked != null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            blocked,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإجراء مكالمة داخل التطبيق.',
    )) {
      return;
    }

    await CallNavigation.openOutgoing(
      context,
      threadType: threadType,
      threadId: threadId,
      otherPartyName: otherPartyName,
      receiverPhone: phone.isNotEmpty ? phone : null,
      merchantProfile: merchantProfile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final blockedMessage = _callsBlockedMessage;
    final chatBtn = filledPair
        ? FilledButton.icon(
            onPressed: () => _onChatPressed(context),
            icon: const Icon(Icons.chat_bubble_outline, size: 16),
            label: Text(
              chatLabel,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          )
        : OutlinedButton.icon(
            onPressed: () => _onChatPressed(context),
            icon: const Icon(Icons.chat_bubble_outline, size: 16),
            label: Text(
              chatLabel,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          );
    final callBtn = filledPair
        ? FilledButton.icon(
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
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          )
        : OutlinedButton.icon(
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
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: chatBtn),
            if (_canCall) ...[
              const SizedBox(width: 8),
              Expanded(child: callBtn),
            ],
          ],
        ),
        if (blockedMessage != null &&
            (receiverPhone?.trim().isNotEmpty ?? false)) ...[
          const SizedBox(height: 8),
          Text(
            blockedMessage,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              color: Colors.grey,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }
}
