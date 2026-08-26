import 'package:flutter/material.dart';

import '../../chat/screens/chat_screen.dart';

/// محادثة رحلة التكسي بنصف الشاشة (أسلوب Bolt) عند وصول الكابتن.
class TaxiTripChatSheet {
  TaxiTripChatSheet._();

  /// ردود سريعة للزبون — نقرة واحدة ترسل مباشرة.
  static const customerQuickReplies = <String>[
    '👍',
    'مرحبا',
    'أنا قادم إليك',
  ];

  static Future<void> show(
    BuildContext context, {
    required String requestId,
    required String otherPartyName,
    String? receiverPhone,
    List<String> quickReplies = customerQuickReplies,
  }) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (sheetContext) {
        final sheetHeight = MediaQuery.sizeOf(sheetContext).height * 0.55;
        return Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: sheetHeight,
            width: double.infinity,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: ChatScreen(
                key: ValueKey(
                  'taxi-chat-sheet:$trimmedId:${receiverPhone?.trim() ?? ''}',
                ),
                threadType: 'taxi',
                threadId: trimmedId,
                otherPartyName: otherPartyName,
                receiverPhone: receiverPhone?.trim().isNotEmpty == true
                    ? receiverPhone!.trim()
                    : null,
                embeddedInSheet: true,
                compactComposer: true,
                quickReplies: quickReplies,
                onClose: () => Navigator.of(sheetContext).pop(),
              ),
            ),
          ),
        );
      },
    );
  }
}
