import 'dart:async';
import 'dart:convert';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/config/app_config.dart';

/// اتصال Socket.io عام لأحداث الطلبات في المتاجر:
/// - التاجر ينضم لغرفة `merchant:<phone>` ويستقبل `order:new` و`order:status`.
/// - الزبون ينضم لغرفة `customer:<phone>` ويستقبل `order:status`.
///
/// يلغي الاعتماد على الاستطلاع (Polling) في ظهور الطلبات الجديدة
/// وتحديثات الحالة — تصبح فورية عبر الـ Socket.
class AppRealtimeService {
  AppRealtimeService._();

  static final AppRealtimeService instance = AppRealtimeService._();

  io.Socket? _socket;
  bool _connecting = false;
  final Set<String> _rooms = {};
  final List<void Function()> _onConnectCallbacks = [];
  final Map<String, void Function(Map<String, dynamic>)> _eventHandlers = {};

  String get _serverUrl => AppConfig.vpsSocketUrl;

  /// ربط التاجر: ينضم لغرفته ويستقبل الطلبات الجديدة وتحديثات الحالة فوراً.
  void connectMerchant({
    required String phone,
    required void Function(Map<String, dynamic> data) onOrderNew,
    required void Function(Map<String, dynamic> data) onOrderStatus,
  }) {
    final room = merchantRoom(phone);
    _addOnConnect(() => _joinRoom(room));
    _addEventHandler('order:new', (data) {
      final map = _asMap(data);
      if (map != null) onOrderNew(map);
    });
    _addEventHandler('order:status', (data) {
      final map = _asMap(data);
      if (map != null) onOrderStatus(map);
    });
    _connect();
  }

  /// ربط الزبون: ينضم لغرفته ويستقبل تحديثات حالة الطلبات فوراً.
  void connectCustomer({
    required String phone,
    required void Function(Map<String, dynamic> data) onOrderStatus,
  }) {
    final room = customerRoom(phone);
    _addOnConnect(() => _joinRoom(room));
    _addEventHandler('order:status', (data) {
      final map = _asMap(data);
      if (map != null) onOrderStatus(map);
    });
    _connect();
  }

  /// ربط المندوب: ينضم لمجمّع المندوبين (طلبات توصيل جديدة) ولغرفته
  /// (تحديثات الطلبات المعيّنة له).
  void connectCourier({
    required String phone,
    required void Function(Map<String, dynamic> data) onPoolEvent,
    required void Function(Map<String, dynamic> data) onOrderStatus,
  }) {
    _addOnConnect(() {
      _joinRoom(couriersRoom);
      _joinRoom(courierRoom(phone));
    });
    _addEventHandler('delivery:pool_new', (data) {
      final map = _asMap(data);
      if (map != null) onPoolEvent(map);
    });
    _addEventHandler('delivery:pool_update', (data) {
      final map = _asMap(data);
      if (map != null) onPoolEvent(map);
    });
    _addEventHandler('order:status', (data) {
      final map = _asMap(data);
      if (map != null) onOrderStatus(map);
    });
    _connect();
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
    _connecting = false;
    _rooms.clear();
    _onConnectCallbacks.clear();
    _eventHandlers.clear();
  }

  static String merchantRoom(String phone) {
    final digits = String(phone ?? '').replaceAll(RegExp(r'\D'), '');
    final normalized = digits.startsWith('964') ? digits : '964$digits';
    return 'merchant:+$normalized';
  }

  static String customerRoom(String phone) {
    final digits = String(phone ?? '').replaceAll(RegExp(r'\D'), '');
    final normalized = digits.startsWith('964') ? digits : '964$digits';
    return 'customer:+$normalized';
  }

  static const String couriersRoom = 'couriers';

  static String courierRoom(String phone) {
    final digits = String(phone ?? '').replaceAll(RegExp(r'\D'), '');
    final normalized = digits.startsWith('964') ? digits : '964$digits';
    return 'courier:+$normalized';
  }

  void _joinRoom(String room) {
    if (_rooms.add(room)) {
      _socket?.emit('join', room);
    }
  }

  void _addOnConnect(void Function() callback) {
    _onConnectCallbacks.add(callback);
    final socket = _socket;
    if (socket != null && socket.connected) {
      callback();
    }
  }

  void _addEventHandler(String event, void Function(Map<String, dynamic>) handler) {
    if (_eventHandlers.containsKey(event)) return;
    _eventHandlers[event] = handler;
    _socket?.on(event, (data) {
      final map = _asMap(data);
      if (map != null) handler(map);
    });
  }

  void _connect() {
    if (_socket != null || _connecting) return;
    _connecting = true;
    _socket = io.io(
      _serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .setReconnectionAttempts(1000)
          .setReconnectionDelay(500)
          .setReconnectionDelayMax(3000)
          .build(),
    );

    _socket!.onConnect((_) {
      _connecting = false;
      for (final callback in _onConnectCallbacks) {
        try {
          callback();
        } catch (_) {}
      }
    });

    _socket!.onDisconnect((_) {
      _connecting = false;
    });

    _socket!.onConnectError((_) {
      _connecting = false;
    });

    // أعد تسجيل معالجات الأحداث بعد إعادة الاتصال.
    _socket!.onConnect((_) {
      for (final entry in _eventHandlers.entries) {
        _socket?.off(entry.key);
        _socket?.on(entry.key, (data) {
          final map = _asMap(data);
          if (map != null) entry.value(map);
        });
      }
    });
  }

  Map<String, dynamic>? _asMap(Object? data) {
    if (data is Map) {
      return Map<String, dynamic>.from(data as Map);
    }
    if (data is String) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }
}
