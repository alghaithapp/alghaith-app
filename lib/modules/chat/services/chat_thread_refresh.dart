typedef ChatThreadRefreshCallback = void Function();

/// يربط شاشة المحادثة المفتوحة بإشعارات push لتحديث فوري.
class ChatThreadRefreshHub {
  ChatThreadRefreshHub._();

  static final ChatThreadRefreshHub instance = ChatThreadRefreshHub._();

  final Map<String, ChatThreadRefreshCallback> _listeners = {};

  String _key(String threadType, String threadId) =>
      '${threadType.trim()}:${threadId.trim()}';

  void register({
    required String threadType,
    required String threadId,
    required ChatThreadRefreshCallback onRefresh,
  }) {
    _listeners[_key(threadType, threadId)] = onRefresh;
  }

  void unregister({
    required String threadType,
    required String threadId,
  }) {
    _listeners.remove(_key(threadType, threadId));
  }

  bool isActive({
    required String threadType,
    required String threadId,
  }) {
    return _listeners.containsKey(_key(threadType, threadId));
  }

  bool notifyIfActive({
    required String threadType,
    required String threadId,
  }) {
    final callback = _listeners[_key(threadType, threadId)];
    if (callback == null) return false;
    callback();
    return true;
  }
}

/// يحدّث صندوق المحادثات المفتوح عند وصول رسالة لأي خيط،
/// لكي تنتقل المحادثة الأحدث إلى أعلى القائمة فوراً.
class ChatInboxRefreshHub {
  ChatInboxRefreshHub._();

  static final ChatInboxRefreshHub instance = ChatInboxRefreshHub._();

  final Set<ChatThreadRefreshCallback> _listeners = {};

  void register(ChatThreadRefreshCallback onRefresh) {
    _listeners.add(onRefresh);
  }

  void unregister(ChatThreadRefreshCallback onRefresh) {
    _listeners.remove(onRefresh);
  }

  bool get hasListeners => _listeners.isNotEmpty;

  void notify() {
    for (final listener in List<ChatThreadRefreshCallback>.from(_listeners)) {
      listener();
    }
  }
}
