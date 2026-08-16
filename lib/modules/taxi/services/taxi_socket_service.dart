import 'dart:convert';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../../core/config/app_config.dart';

/// اتصال Socket.io للطلبات الفورية في خدمة التكسي.
///
/// الكابتن ينضم لغرفة `drivers:<taxiType>` ويستقبل `taxi:pool_new`.
/// الزبون ينضم لغرفة `customer:<phone>` ويستقبل `taxi:status`.
class TaxiSocketService {
  TaxiSocketService._();

  static final TaxiSocketService instance = TaxiSocketService._();

  io.Socket? _socket;
  bool _connecting = false;
  String? _driverType;
  final List<void Function()> _onConnectCallbacks = [];

  String get _serverUrl => AppConfig.vpsSocketUrl;

  /// ربط الكابتن: ينضم لغرفة نوعه ويستمع لطلبات جديدة.
  void connectDriver({
    required String taxiType,
    required void Function(Map<String, dynamic> data) onPoolNew,
    void Function(Map<String, dynamic> data)? onCancelled,
  }) {
    final type = taxiType.trim().isEmpty ? 'economic' : taxiType.trim();
    _addOnConnect(() {
      final previous = _driverType;
      if (previous != null && previous != type) {
        _socket?.emit('leave', 'drivers:$previous');
      }
      if (type != previous) {
        _socket?.emit('join', 'drivers:$type');
        _driverType = type;
      }
    });
    _addEventHandler('taxi:pool_new', (data) {
      final map = _asMap(data);
      if (map != null) onPoolNew(map);
    });
    if (onCancelled != null) {
      // عند إلغاء الطلب لحظياً: يزيله الكابتن من قائمة الطلبات فوراً.
      _addEventHandler('taxi:cancelled', (data) {
        final map = _asMap(data);
        if (map != null) onCancelled(map);
      });
    }
    _connect();
  }

  /// ربط الزبون: ينضم لغرفته ويستمع لتحديثات حالة الرحلة.
  void connectCustomer({
    required String phone,
    required void Function(Map<String, dynamic> data) onStatus,
  }) {
    final digits = phone.trim().replaceAll(RegExp(r'\D'), '');
    final normalized = digits.startsWith('964') ? digits : '964$digits';
    final room = 'customer:+$normalized';
    _addOnConnect(() {
      _socket?.emit('join', room);
    });
    _addEventHandler('taxi:status', (data) {
      final map = _asMap(data);
      if (map != null) onStatus(map);
    });
    _connect();
  }

  Map<String, dynamic>? _asMap(Object? data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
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
          // إعادة اتصال سريعة جداً — الكابتن/الزبون يعود للحظية خلال أقل من ثانية.
          .setReconnectionDelay(500)
          .setReconnectionDelayMax(3000)
          .build(),
    );

    _socket!.onConnect((_) {
      _connecting = false;
      for (final callback in _onConnectCallbacks) {
        callback();
      }
    });

    for (final entry in _eventHandlers.entries) {
      _socket!.on(entry.key, entry.value);
    }

    _socket!.onConnectError((_) => _connecting = false);
    _socket!.onDisconnect((_) {});
    _socket!.connect();
  }

  /// إعادة الانضمام للغرف بعد إعادة الاتصال التلقائي.
  void rejoin() {
    if (_socket != null && _socket!.connected) {
      for (final callback in _onConnectCallbacks) {
        callback();
      }
    }
  }

  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _connecting = false;
    _driverType = null;
    _eventHandlers.clear();
    _onConnectCallbacks.clear();
  }

  void dispose() => disconnect();

  void _addOnConnect(void Function() callback) {
    if (!_onConnectCallbacks.contains(callback)) {
      _onConnectCallbacks.add(callback);
    }
  }

  void _addEventHandler(String event, void Function(Object?) handler) {
    if (!_eventHandlers.containsKey(event)) {
      _eventHandlers[event] = handler;
      _socket?.on(event, handler);
    }
  }

  final Map<String, void Function(Object?)> _eventHandlers = {};
}
