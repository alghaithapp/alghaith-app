import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../models/chat_message.dart';
import '../../../models/chat_thread_summary.dart';

class ChatService {
  static String _threadPath(String threadType, String threadId) {
    return '/db/chat/${Uri.encodeComponent(threadType)}/${Uri.encodeComponent(threadId)}';
  }

  static Future<List<ChatMessage>> fetchMessages({
    required String threadType,
    required String threadId,
    int limit = 30,
    int offset = 0,
    String? after,
    String? otherPartyPhone,
  }) async {
    final params = <String, String>{
      'limit': limit.toString(),
    };
    if (offset > 0) params['offset'] = offset.toString();
    if (after != null && after.isNotEmpty) params['after'] = after;
    final other = otherPartyPhone?.trim() ?? '';
    if (other.isNotEmpty) params['otherPartyPhone'] = other;

    final data = await ApiClient.instance.get(
      _threadPath(threadType, threadId),
      queryParameters: params.isEmpty ? null : params,
    );
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => ChatMessage.fromMap(Map<String, dynamic>.from(item)))
        .toList();
  }

  static Future<List<ChatThreadSummary>> fetchInbox() async {
    final data = await ApiClient.instance.get('/db/chat/inbox/threads');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => ChatThreadSummary.fromMap(Map<String, dynamic>.from(item)))
        .toList();
  }

  static Future<void> deleteThread({
    required String threadType,
    required String threadId,
    String? otherPartyPhone,
  }) async {
    await ApiClient.instance.delete(
      _threadPath(threadType, threadId),
      queryParameters: {
        if (otherPartyPhone != null && otherPartyPhone.trim().isNotEmpty)
          'otherPartyPhone': otherPartyPhone.trim(),
      },
    );
  }

  static Future<void> markAllThreadsRead() async {
    await ApiClient.instance.post('/db/chat/inbox/read-all');
  }

  static Future<int> fetchUnreadCount() async {
    final data = await ApiClient.instance.get('/db/chat/inbox/unread-count');
    if (data is Map) {
      return (data['totalUnread'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  static Future<void> markThreadRead({
    required String threadType,
    required String threadId,
    String? otherPartyPhone,
  }) async {
    await ApiClient.instance.post(
      '${_threadPath(threadType, threadId)}/read',
      body: {
        if (otherPartyPhone != null && otherPartyPhone.trim().isNotEmpty)
          'otherPartyPhone': otherPartyPhone.trim(),
      },
    );
  }

  static Future<void> sendTyping({
    required String threadType,
    required String threadId,
    required bool isTyping,
    String? otherPartyPhone,
  }) async {
    await ApiClient.instance.post(
      '${_threadPath(threadType, threadId)}/typing',
      body: {
        'isTyping': isTyping,
        if (otherPartyPhone != null && otherPartyPhone.trim().isNotEmpty)
          'otherPartyPhone': otherPartyPhone.trim(),
      },
    );
  }

  static Future<void> deleteMessage({
    required String threadType,
    required String threadId,
    required String messageId,
  }) async {
    await ApiClient.instance.delete(
      '${_threadPath(threadType, threadId)}/messages/${Uri.encodeComponent(messageId)}',
    );
  }

  static Future<Map<String, dynamic>> toggleReaction({
    required String threadType,
    required String threadId,
    required String messageId,
    required String emoji,
  }) async {
    final data = await ApiClient.instance.post(
      '${_threadPath(threadType, threadId)}/reaction',
      body: {'messageId': messageId, 'emoji': emoji},
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  static Future<List<ChatMessage>> searchMessages({
    required String threadType,
    required String threadId,
    required String query,
  }) async {
    final data = await ApiClient.instance.get(
      '${_threadPath(threadType, threadId)}/search',
      queryParameters: {'q': query.trim()},
    );
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => ChatMessage.fromMap(Map<String, dynamic>.from(item)))
        .toList();
  }

  static Future<ChatMessage> sendMessage({
    required String threadType,
    required String threadId,
    required String content,
    String? receiverPhone,
    String? senderName,
    String messageType = 'text',
    String? replyTo,
  }) async {
    final data = await ApiClient.instance.post(
      _threadPath(threadType, threadId),
      body: {
        'content': content,
        if (receiverPhone != null && receiverPhone.trim().isNotEmpty)
          'receiverPhone': receiverPhone.trim(),
        if (senderName != null && senderName.trim().isNotEmpty)
          'senderName': senderName.trim(),
        'messageType': messageType,
        if (replyTo != null && replyTo.trim().isNotEmpty)
          'replyTo': replyTo.trim(),
      },
    );
    if (data is! Map) {
      throw ApiException('تعذر إرسال الرسالة.');
    }
    return ChatMessage.fromMap(Map<String, dynamic>.from(data));
  }
}
