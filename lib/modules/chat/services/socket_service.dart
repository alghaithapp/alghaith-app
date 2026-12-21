import 'dart:async';
import 'dart:math' as math;

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../models/chat_message.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/phone_utils.dart';

/// خدمة الاتصال بخادم Socket.io للرسائل الفورية
///
/// - غرفة المحادثة: استقبال الرسائل (`message`) + القراءة (`chat:read`) + المؤشر (`chat:typing`).
/// - غرفة المستخدم: تنبيهات صندوق الوارد (`chat:new_message`) لتحديث غير المقروء لحظياً.
class SocketService {
  static final SocketService _instance = SocketService._();
  factory SocketService() => _instance;
  SocketService._();

  io.Socket? _socket;
  bool _isConnected = false;
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  final Set<String> _rooms = {};
  String? _pendingRoom;

  final StreamController<ChatMessage> _messageController =
      StreamController<ChatMessage>.broadcast();
  final StreamController<bool> _statusController =
      StreamController<bool>.broadcast();
  final StreamController<Map<String, dynamic>> _typingController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _readController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _userMessageController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _deletedController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _reactionController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<ChatMessage> get onMessage => _messageController.stream;
  Stream<bool> get onStatus => _statusController.stream;
  Stream<Map<String, dynamic>> get onTyping => _typingController.stream;
  Stream<Map<String, dynamic>> get onRead => _readController.stream;
  Stream<Map<String, dynamic>> get onUserMessage => _userMessageController.stream;
  Stream<Map<String, dynamic>> get onMessageDeleted => _deletedController.stream;
  Stream<Map<String, dynamic>> get onReaction => _reactionController.stream;
  bool get isConnected => _isConnected;

  String get _serverUrl => AppConfig.vpsSocketUrl;

  void _setConnected(bool value) {
    if (_isConnected == value) return;
    _isConnected = value;
    _statusController.add(value);
  }

  void connect(String room) {
    _pendingRoom = room;
    if (room.isNotEmpty) _rooms.add(room);
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();
    _open();
  }

  /// الانضمام لغرفة المستخدم (صندوق الوارد) — يبقى مع غرفة المحادثة عند فتحها.
  void joinUserRoom(String phone) {
    final normalized = PhoneUtils.normalize(phone);
    if (normalized.isEmpty) return;
    final room = 'user:$normalized';
    _rooms.add(room);
    if (_socket != null && _socket!.connected) {
      _socket!.emit('join', room);
    } else {
      connect(_pendingRoom ?? room);
    }
  }

  void _open() {
    if (_socket != null) {
      _socket!.disconnect();
      _socket!.dispose();
    }

    _socket = io.io(
      _serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuthFn((callback) => callback(AppConfig.usesCloudflareRealtime
              ? {'token': ApiClient.instance.sessionToken ?? ''}
              : {}))
          .disableAutoConnect()
          .build(),
    );

    _socket!.onConnect((_) {
      _setConnected(true);
      _reconnectAttempts = 0;
      for (final room in _rooms) {
        _socket!.emit('join', room);
      }
    });

    _socket!.on('message', (data) {
      try {
        final map = data is Map ? Map<String, dynamic>.from(data) : null;
        if (map != null) {
          final msg = ChatMessage.fromMap(map);
          _messageController.add(msg);
        }
      } catch (_) {}
    });

    _socket!.on('chat:typing', (data) {
      try {
        final map = data is Map ? Map<String, dynamic>.from(data) : null;
        if (map != null) _typingController.add(map);
      } catch (_) {}
    });

    _socket!.on('chat:read', (data) {
      try {
        final map = data is Map ? Map<String, dynamic>.from(data) : null;
        if (map != null) _readController.add(map);
      } catch (_) {}
    });

    _socket!.on('chat:new_message', (data) {
      try {
        final map = data is Map ? Map<String, dynamic>.from(data) : null;
        if (map != null) _userMessageController.add(map);
      } catch (_) {}
    });

    _socket!.on('chat:message_deleted', (data) {
      try {
        final map = data is Map ? Map<String, dynamic>.from(data) : null;
        if (map != null) _deletedController.add(map);
      } catch (_) {}
    });

    _socket!.on('chat:reaction', (data) {
      try {
        final map = data is Map ? Map<String, dynamic>.from(data) : null;
        if (map != null) _reactionController.add(map);
      } catch (_) {}
    });

    _socket!.onDisconnect((_) => _handleDisconnected());
    _socket!.onError((_) => _handleDisconnected());
    _socket!.connect();
  }

  void _handleDisconnected() {
    _setConnected(false);
    if (_rooms.isEmpty) return;
    // إعادة اتصال بتراجع أسي (1s, 2s, 4s, ...) بحد أقصى 15 ثانية.
    final delay = Duration(seconds: (1 << _reconnectAttempts).clamp(1, 15));
    _reconnectAttempts = math.min(_reconnectAttempts + 1, 4);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, _open);
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _rooms.clear();
    _pendingRoom = null;
    if (_socket != null) {
      _socket!.disconnect();
      _socket!.dispose();
      _socket = null;
    }
    _setConnected(false);
  }

  void dispose() {
    disconnect();
    _messageController.close();
    _statusController.close();
    _typingController.close();
    _readController.close();
    _userMessageController.close();
    _deletedController.close();
    _reactionController.close();
  }
}
