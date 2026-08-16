class ChatMessage {
  final String id;
  final String threadType;
  final String threadId;
  final String senderPhone;
  final String? receiverPhone;
  final String? senderName;
  final String messageType;
  final String content;
  final DateTime? createdAt;
  final DateTime? readAt;
  final String? replyTo;
  final Map<String, dynamic>? reactions;
  final DateTime? deletedAt;
  final String? deletedBy;

  /// حالة محلية فقط: الرسالة ما زالت قيد الإرسال/فشلت وتحتاج إعادة محاولة.
  final bool pending;

  const ChatMessage({
    required this.id,
    required this.threadType,
    required this.threadId,
    required this.senderPhone,
    this.receiverPhone,
    this.senderName,
    this.messageType = 'text',
    required this.content,
    this.createdAt,
    this.readAt,
    this.replyTo,
    this.reactions,
    this.deletedAt,
    this.deletedBy,
    this.pending = false,
  });

  bool get isRead => readAt != null;
  bool get isDeleted => deletedAt != null;

  ChatMessage copyWith({
    DateTime? readAt,
    Map<String, dynamic>? reactions,
    DateTime? deletedAt,
    String? deletedBy,
    bool? pending,
    bool clearReadAt = false,
  }) {
    return ChatMessage(
      id: id,
      threadType: threadType,
      threadId: threadId,
      senderPhone: senderPhone,
      receiverPhone: receiverPhone,
      senderName: senderName,
      messageType: messageType,
      content: content,
      createdAt: createdAt,
      readAt: clearReadAt ? null : (readAt ?? this.readAt),
      replyTo: replyTo,
      reactions: reactions ?? this.reactions,
      deletedAt: deletedAt ?? this.deletedAt,
      deletedBy: deletedBy ?? this.deletedBy,
      pending: pending ?? this.pending,
    );
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final reactionsRaw = map['reactions'];
    Map<String, dynamic>? reactions;
    if (reactionsRaw is Map) {
      reactions = Map<String, dynamic>.from(reactionsRaw);
    }
    return ChatMessage(
      id: (map['id'] ?? '').toString(),
      threadType: (map['thread_type'] ?? map['threadType'] ?? 'order').toString(),
      threadId: (map['thread_id'] ?? map['threadId'] ?? map['order_id'] ?? map['orderId'] ?? '').toString(),
      senderPhone: (map['sender_phone'] ?? map['senderPhone'] ?? '').toString(),
      receiverPhone: (map['receiver_phone'] ?? map['receiverPhone'])?.toString(),
      senderName: (map['sender_name'] ?? map['senderName'])?.toString(),
      messageType: (map['message_type'] ?? map['messageType'] ?? 'text').toString(),
      content: (map['content'] ?? '').toString(),
      createdAt: DateTime.tryParse((map['created_at'] ?? map['createdAt'] ?? '').toString()),
      readAt: DateTime.tryParse((map['read_at'] ?? map['readAt'] ?? '').toString()),
      replyTo: (map['reply_to'] ?? map['replyTo'])?.toString(),
      reactions: reactions,
      deletedAt: DateTime.tryParse((map['deleted_at'] ?? map['deletedAt'] ?? '').toString()),
      deletedBy: (map['deleted_by'] ?? map['deletedBy'])?.toString(),
    );
  }
}
