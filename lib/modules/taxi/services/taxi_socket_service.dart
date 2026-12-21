import 'dart:async';
import 'dart:convert';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../../core/config/app_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/utils/phone_utils.dart';

/// اتصال Socket.io للطلبات الفورية في خدمة التكسي.
///
/// الكابتن ينضم لغرفة `drivers:<taxiType>` ويستقبل `taxi:pool_new`.
/// أثناء نافذة الأولوية يُبث الطلب أيضاً لغرفة `driver:<phone>` الشخصية.
/// الزبون ينضم لغرفة `customer:<phone>` ويستقبل `taxi:status` و`taxi:location`.
class TaxiSocketService {
  TaxiSocketService._();

  static final TaxiSocketService instance = TaxiSocketService._();

  io.Socket? _socket;
  bool _connecting = false;
  String? _driverType;
  String? _driverRoom;
  final List<void Function()> _onConnectCallbacks = [];
  final List<void Function(bool connected)> _connectionListeners = [];

  String get _serverUrl => AppConfig.vpsSocketUrl;

  bool get isConnected => _socket?.connected == true;

  void addConnectionListener(void Function(bool connected) listener) {
    if (!_connectionListeners.contains(listener)) {
      _connectionListeners.add(listener);
    }
  }

  void removeConnectionListener(void Function(bool connected) listener) {
    _connectionListeners.remove(listener);
  }

  void _notifyConnection(bool connected) {
    for (final listener in List<void Function(bool)>.from(_connectionListeners)) {
      try {
        listener(connected);
      } catch (_) {}
    }
  }

  static String? driverPersonalRoom(String? phone) {
    final digits = (phone ?? '').trim().replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) return null;
    final last10 = digits.substring(digits.length - 10);
    return 'driver:+964$last10';
  }

  static String customerRoom(String phone) {
    final normalized = PhoneUtils.normalize(phone);
    return normalized.isEmpty ? '' : 'customer:$normalized';
  }

  /// ربط الكابتن: ينضم لغرفة نوعه (وغرفته الشخصية إن وُجد الرقم) ويستمع لطلبات جديدة.
  void connectDriver({
    required String taxiType,
    String? driverPhone,
    required void Function(Map<String, dynamic> data) onPoolNew,
    void Function(Map<String, dynamic> data)? onCancelled,
    void Function()? onLocationPing,
  }) {
    final type = taxiType.trim().isEmpty ? 'economic' : taxiType.trim();
    final personalRoom = driverPersonalRoom(driverPhone);
    _addOnConnect(() {
      final previous = _driverType;
      if (previous != null && previous != type) {
        _socket?.emit('leave', 'drivers:$previous');
      }
      // دائماً أعد الانضمام بعد connect/reconnect — الغرف تُفقد عند الانقطاع.
      _socket?.emit('join', 'drivers:$type');
      _driverType = type;
      final previousPersonal = _driverRoom;
      if (previousPersonal != null &&
          previousPersonal != personalRoom) {
        _socket?.emit('leave', previousPersonal);
      }
      if (personalRoom != null) {
        _socket?.emit('join', personalRoom);
        _driverRoom = personalRoom;
      }
      // اطلب catch-up صريحاً بعد الانضمام (شبكة أمان فوق join handler).
      _socket?.emit('taxi:request-catchup', {
        'taxiType': type,
        if (driverPhone != null && driverPhone.trim().isNotEmpty)
          'phone': driverPhone.trim(),
      });
    });
    _addEventHandler('taxi:pool_new', (data) {
      final map = _asMap(data);
      if (map != null) onPoolNew(map);
    });
    if (onLocationPing != null) {
      // طلب موقع حي من الخادم قبل الرادار — الرد بموقع طازج فوراً.
      _addEventHandler('taxi:location_ping', (_) => onLocationPing());
    }
    if (onCancelled != null) {
      // عند إلغاء الطلب لحظياً: يزيله الكابتن من قائمة الطلبات فوراً.
      _addEventHandler('taxi:cancelled', (data) {
        final map = _asMap(data);
        if (map != null) onCancelled(map);
      });
    }
    _connect();
    if (isConnected) rejoin();
  }

  /// ربط الزبون: ينضم لغرفته ويستمع لتحديثات حالة الرحلة وموقع الكابتن.
  void connectCustomer({
    required String phone,
    required void Function(Map<String, dynamic> data) onStatus,
    void Function(Map<String, dynamic> data)? onLocation,
  }) {
    final room = customerRoom(phone);
    if (room.isEmpty) return;
    _addOnConnect(() {
      _socket?.emit('join', room);
    });
    _addEventHandler('taxi:status', (data) {
      final map = _asMap(data);
      if (map != null) onStatus(map);
    });
    if (onLocation != null) {
      _addEventHandler('taxi:location', (data) {
        final map = _asMap(data);
        if (map != null) onLocation(map);
      });
    }
    _connect();
    if (isConnected) _socket?.emit('join', room);
  }

  /// إرسال أمر/فعل عبر الـ Socket (قبول، استلام زبون، إكمال...):
  /// يُرسل `taxi:driver-action` ويخدم خادم الـ Socket الطلب عبر الباكند
  /// ثم يعيد النتيجة عبر ack. يُرمى استثناء عند انقطاع السوكيت أو انتهاء المهلة
  /// (يقع المتصل على HTTP كبديل).
  Future<Map<String, dynamic>> sendDriverAction({
    required String token,
    required String requestId,
    required String statusKey,
    String? statusAr,
    String? statusEn,
    int? collectedFare,
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
    String? driverPhoto,
    String? carImage,
  }) async {
    final socket = _socket;
    if (socket == null || !socket.connected) {
      throw Exception('socket_disconnected');
    }
    final completer = Completer<Map<String, dynamic>>();
    final timer = Timer(const Duration(seconds: 10), () {
      if (!completer.isCompleted) {
        completer.completeError(Exception('socket_action_timeout'));
      }
    });
    socket.emitWithAck(
      'taxi:driver-action',
      {
        'token': token,
        'requestId': requestId,
        'statusKey': statusKey,
        if (statusAr != null) 'statusAr': statusAr,
        if (statusEn != null) 'statusEn': statusEn,
        if (collectedFare != null) 'collectedFare': collectedFare,
        if (driverName != null && driverName.isNotEmpty) 'driverName': driverName,
        if (vehicleModel != null && vehicleModel.isNotEmpty)
          'vehicleModel': vehicleModel,
        if (plateNumber != null && plateNumber.isNotEmpty)
          'plateNumber': plateNumber,
        if (driverPhoto != null && driverPhoto.isNotEmpty)
          'driverPhoto': driverPhoto,
        if (carImage != null && carImage.isNotEmpty) 'carImage': carImage,
      },
      ack: (arg1, [arg2]) {
        timer.cancel();
        if (!completer.isCompleted) {
          final map = arg1 is Map
              ? Map<String, dynamic>.from(arg1)
              : <String, dynamic>{};
          completer.complete(map);
        }
      },
    );
    final result = await completer.future;
    if (result['ok'] != true) {
      final data = result['data'];
      final message = result['message']?.toString() ??
          (data is Map ? data['message']?.toString() : null) ??
          'فشل تحديث الحالة عبر السوكيت';
      throw Exception(message);
    }
    return result;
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
          .setAuthFn((callback) => callback(AppConfig.usesCloudflareRealtime
              ? {'token': ApiClient.instance.sessionToken ?? ''}
              : {}))
          .enableAutoConnect()
          .setReconnectionAttempts(1000)
          // إعادة اتصال سريعة جداً — الكابتن/الزبون يعود للحظية خلال أقل من ثانية.
          .setReconnectionDelay(500)
          .setReconnectionDelayMax(3000)
          .build(),
    );

    _socket!.onConnect((_) {
      _connecting = false;
      _notifyConnection(true);
      for (final callback in _onConnectCallbacks) {
        callback();
      }
    });

    for (final entry in _eventHandlers.entries) {
      _socket!.on(entry.key, entry.value);
    }

    _socket!.onConnectError((_) {
      _connecting = false;
      _notifyConnection(false);
    });
    _socket!.onDisconnect((_) {
      _notifyConnection(false);
    });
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
    _driverRoom = null;
    _eventHandlers.clear();
    _onConnectCallbacks.clear();
    _notifyConnection(false);
  }

  void dispose() => disconnect();

  void _addOnConnect(void Function() callback) {
    if (!_onConnectCallbacks.contains(callback)) {
      _onConnectCallbacks.add(callback);
    }
  }

  void _addEventHandler(String event, void Function(Object?) handler) {
    final previous = _eventHandlers[event];
    if (previous != null) {
      _socket?.off(event, previous);
    }
    _eventHandlers[event] = handler;
    _socket?.on(event, handler);
  }

  final Map<String, void Function(Object?)> _eventHandlers = {};
}
