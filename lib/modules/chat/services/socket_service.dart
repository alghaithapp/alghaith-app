import 'dart:async';
import 'dart:math' as math;

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../models/chat_message.dart';
import '../../../core/config/app_config.dart';

/// خدمة الاتصال بخادم Socket.io للرسائل الفورية
///
/// تعيد الاتصال تلقائياً بتراجع أسي عند الانقطاع، وتكشف حالة الاتصال
/// لتمكين الطبقات الاحتياطية (polling/Realtime) في واجهة المحادثة.
class SocketService {
  static final SocketService _instance = SocketService._();
  factory SocketService() => _instance;
  SocketService._();

  io.Socket? _socket;
  bool _isConnected = false;
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  String? _pendingRoom;

  final StreamController<ChatMessage> _messageController =
      StreamController<ChatMessage>.broadcast();
  final StreamController<bool> _statusController =
      StreamController<bool>.broadcast();

  Stream<ChatMessage> get onMessage => _messageController.stream;
  Stream<bool> get onStatus => _statusController.stream;
  bool get isConnected => _isConnected;

  String get _serverUrl => AppConfig.vpsSocketUrl;

  void _setConnected(bool value) {
    if (_isConnected == value) return;
    _isConnected = value;
    _statusController.add(value);
  }

  void connect(String room) {
    _pendingRoom = room;
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();
    _open(room);
  }

  void _open(String room) {
    if (_socket != null) {
      _socket!.disconnect();
      _socket!.dispose();
    }

    _socket = io.io(
      _serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .build(),
    );

    _socket!.onConnect((_) {
      _setConnected(true);
      _reconnectAttempts = 0;
      _socket!.emit('join', room);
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

    _socket!.onDisconnect((_) => _handleDisconnected());
    _socket!.onError((_) => _handleDisconnected());
    _socket!.connect();
  }

  void _handleDisconnected() {
    _setConnected(false);
    final room = _pendingRoom;
    if (room == null) return;
    // إعادة اتصال بتراجع أسي (1s, 2s, 4s, ...) بحد أقصى 15 ثانية.
    final delay = Duration(seconds: (1 << _reconnectAttempts).clamp(1, 15));
    _reconnectAttempts = math.min(_reconnectAttempts + 1, 4);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (_pendingRoom == room) _open(room);
    });
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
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
  }
}
