import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../screens/chat_screen.dart';
import '../services/chat_thread_refresh.dart';
import '../../taxi/widgets/taxi_trip_chat_sheet.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../utils/guest_gate.dart';
import '../../../utils/helpers.dart';
import '../../../utils/store_chat_thread.dart';

/// فتح محادثة داخلية بين طرفين داخل التطبيق.
class ChatNavigation {
  ChatNavigation._();

  static Future<void> open(
    BuildContext context, {
    required String threadType,
    required String threadId,
    required String otherPartyName,
    String? receiverPhone,
    Map<String, dynamic>? merchantProfile,
    String? contextLabel,
  }) async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لاستخدام المحادثة الداخلية.',
    )) {
      return;
    }
    if (!context.mounted) return;
    final trimmedThreadId = threadId.trim();
    final trimmedReceiver = receiverPhone?.trim() ?? '';
    final resolvedContext = (contextLabel?.trim().isNotEmpty == true)
        ? contextLabel!.trim()
        : (threadType == 'store'
            ? StoreChatThread.contextLabelAr(trimmedThreadId)
            : null);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          key: ValueKey(
            'chat:$threadType:$trimmedThreadId:$trimmedReceiver',
          ),
          threadType: threadType,
          threadId: trimmedThreadId,
          otherPartyName: otherPartyName,
          receiverPhone: trimmedReceiver.isEmpty ? null : trimmedReceiver,
          merchantProfile: merchantProfile,
          contextLabel: resolvedContext,
        ),
      ),
    );
  }

  static Future<void> openOrderChat(
    BuildContext context, {
    required String orderId,
    required String otherPartyName,
    String? receiverPhone,
  }) {
    return open(
      context,
      threadType: 'order',
      threadId: orderId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
    );
  }

  static Future<void> openTaxiChat(
    BuildContext context, {
    required String requestId,
    required String otherPartyName,
    String? receiverPhone,
    bool halfSheet = false,
  }) {
    final threadId = requestId.trim();
    if (threadId.isEmpty) {
      if (!context.mounted) return Future.value();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكن فتح المحادثة — معرّف الرحلة غير متوفر.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return Future.value();
    }
    if (halfSheet) {
      return openTaxiChatSheet(
        context,
        requestId: threadId,
        otherPartyName: otherPartyName,
        receiverPhone: receiverPhone,
      );
    }
    return open(
      context,
      threadType: 'taxi',
      threadId: threadId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
    );
  }

  static Future<void> openTaxiChatSheet(
    BuildContext context, {
    required String requestId,
    required String otherPartyName,
    String? receiverPhone,
  }) {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لاستخدام المحادثة الداخلية.',
    )) {
      return Future.value();
    }
    if (!context.mounted) return Future.value();
    return TaxiTripChatSheet.show(
      context,
      requestId: requestId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
    );
  }

  static Future<void> openStoreChat(
    BuildContext context, {
    required String merchantPhone,
    required String storeName,
    Map<String, dynamic>? merchantProfile,
    String? serviceId,
    String? serviceSubCategory,
  }) {
    final phone = merchantPhone.trim();
    final threadId = StoreChatThread.buildId(
      phone,
      serviceId: serviceId,
      serviceSubCategory: serviceSubCategory,
      merchantProfile: merchantProfile,
    );
    return open(
      context,
      threadType: 'store',
      threadId: threadId,
      otherPartyName: storeName,
      receiverPhone: phone,
      merchantProfile: merchantProfile,
      contextLabel: StoreChatThread.contextLabelAr(threadId),
    );
  }

  static Future<void> openSupportChat(BuildContext context) {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك للتواصل مع فريق الدعم.',
    )) {
      return Future.value();
    }
    final phone = context.authProvider.authPhone?.trim() ?? '';
    if (phone.isEmpty) {
      if (!context.mounted) return Future.value();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذّر فتح محادثة الدعم — رقم الحساب غير متوفر.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return Future.value();
    }
    return open(
      context,
      threadType: 'support',
      threadId: phone,
      otherPartyName: 'دعم الغيث',
    );
  }

  static Future<void> handlePushData(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final eventKey = data['eventKey']?.toString() ?? '';
    if (eventKey != 'chat:new') return;

    final threadType = data['threadType']?.toString() ?? 'order';
    final threadId = data['threadId']?.toString() ?? '';
    if (threadId.isEmpty) return;

    final senderName = data['senderName']?.toString().trim();
    final senderPhone = data['senderPhone']?.toString().trim();
    final displayName = threadType == 'support'
        ? 'دعم الغيث'
        : (senderName?.isNotEmpty == true ? senderName! : 'مراسل');
    final otherPartyPhone =
        senderPhone != null && senderPhone.isNotEmpty ? senderPhone : null;

    final inboxIsOpen = ChatInboxRefreshHub.instance.hasListeners;
    ChatInboxRefreshHub.instance.notify();
    final refreshed = ChatThreadRefreshHub.instance.notifyIfActive(
      threadType: threadType,
      threadId: threadId,
      otherPartyPhone: otherPartyPhone,
    );
    if (refreshed || inboxIsOpen) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'رسالة جديدة من ${threadType == 'support' ? 'دعم الغيث' : (senderName?.isNotEmpty == true ? senderName! : 'مراسل')}',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    await open(
      context,
      threadType: threadType,
      threadId: threadId,
      otherPartyName: displayName,
      receiverPhone: otherPartyPhone,
    );
  }
}
