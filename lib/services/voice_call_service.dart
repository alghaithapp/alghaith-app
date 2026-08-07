import 'package:flutter/foundation.dart';

import '../core/network/api_client.dart';
import '../models/voice_call_log.dart';

class VoiceCallConfig {
  final bool enabled;
  final int appId;
  final String provider;
  final String livekitUrl;

  /// false عندما يكون عنوان خادم المكالمات محلياً (LAN) لا تصله الهواتف.
  final bool publiclyReachable;
  final bool privateHost;

  const VoiceCallConfig({
    required this.enabled,
    required this.appId,
    this.provider = 'livekit',
    this.livekitUrl = '',
    this.publiclyReachable = true,
    this.privateHost = false,
  });

  bool get isLiveKit => provider == 'livekit';

  bool get isReady {
    if (!enabled) return false;
    if (isLiveKit) return livekitUrl.trim().isNotEmpty;
    return appId > 0;
  }

  factory VoiceCallConfig.fromMap(Map<String, dynamic> map) {
    final provider =
        (map['provider']?.toString() ?? 'livekit').trim().toLowerCase();
    return VoiceCallConfig(
      enabled: map['enabled'] == true,
      appId: _readAppId(map['appId']),
      provider: provider == 'zego' ? 'zego' : 'livekit',
      livekitUrl: map['livekitUrl']?.toString().trim() ?? '',
      publiclyReachable: map['publiclyReachable'] != false,
      privateHost: map['privateHost'] == true,
    );
  }

  static int _readAppId(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}

class VoiceCallSession {
  final int appId;
  final String token;
  final String roomId;
  final String channelName;
  final String userId;
  final String streamId;
  final String threadType;
  final String threadId;
  final String? callLogId;
  final String provider;
  final String livekitUrl;

  const VoiceCallSession({
    required this.appId,
    required this.token,
    required this.roomId,
    required this.channelName,
    required this.userId,
    required this.streamId,
    required this.threadType,
    required this.threadId,
    this.callLogId,
    this.provider = 'livekit',
    this.livekitUrl = '',
  });

  bool get isLiveKit => provider == 'livekit';

  factory VoiceCallSession.fromMap(Map<String, dynamic> map) {
    final roomId = map['roomId']?.toString().trim() ?? '';
    final channelName = map['channelName']?.toString().trim() ?? '';
    final provider =
        (map['provider']?.toString() ?? 'livekit').trim().toLowerCase();
    return VoiceCallSession(
      appId: VoiceCallConfig._readAppId(map['appId']),
      token: map['token']?.toString() ?? '',
      roomId: roomId.isNotEmpty ? roomId : channelName,
      channelName: channelName.isNotEmpty ? channelName : roomId,
      userId: map['userId']?.toString() ?? '',
      streamId: map['streamId']?.toString() ?? '',
      threadType: map['threadType']?.toString() ?? 'order',
      threadId: map['threadId']?.toString() ?? '',
      callLogId: map['callLogId']?.toString(),
      provider: provider == 'zego' ? 'zego' : 'livekit',
      livekitUrl: map['livekitUrl']?.toString().trim() ?? '',
    );
  }
}

class VoiceCallService {
  static const _basePath = '/db/voice';

  static Future<List<Map<String, dynamic>>> fetchPendingCalls() async {
    final data = await ApiClient.instance.get('$_basePath/pending');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  /// يُعاد المحاولة لأن أول طلب بعد إيقاظ التطبيق من إشعار مكالمة قد يفشل
  /// قبل جهوزية الشبكة — كان ذلك يُظهر "الخدمة غير مفعّلة" بالخطأ.
  static Future<VoiceCallConfig> fetchConfig({int attempts = 3}) async {
    Object? lastError;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      try {
        final data = await ApiClient.instance.get('$_basePath/config');
        if (data is Map) {
          return VoiceCallConfig.fromMap(Map<String, dynamic>.from(data));
        }
        lastError = StateError('تعذّر قراءة إعداد المكالمات.');
      } catch (error) {
        lastError = error;
      }
      if (attempt < attempts) {
        await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
      }
    }
    throw lastError ?? StateError('تعذّر قراءة إعداد المكالمات.');
  }

  static Future<List<VoiceCallLog>> fetchHistory({
    String? threadType,
    String? threadId,
    int limit = 30,
  }) async {
    final query = <String, String>{
      if (threadType != null && threadType.trim().isNotEmpty)
        'threadType': threadType.trim(),
      if (threadId != null && threadId.trim().isNotEmpty) 'threadId': threadId.trim(),
      'limit': '$limit',
    };
    final data = await ApiClient.instance.get(
      '$_basePath/history',
      queryParameters: query,
    );
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => VoiceCallLog.fromMap(Map<String, dynamic>.from(item)))
        .toList();
  }

  static Future<VoiceCallSession> fetchToken({
    required String threadType,
    required String threadId,
    String? channelName,
    String? callLogId,
  }) async {
    final data = await ApiClient.instance.post(
      '$_basePath/token',
      body: {
        'threadType': threadType,
        'threadId': threadId,
        if (channelName != null && channelName.trim().isNotEmpty)
          'channelName': channelName.trim(),
        if (callLogId != null && callLogId.trim().isNotEmpty)
          'callLogId': callLogId.trim(),
      },
    );
    if (data is! Map) {
      throw StateError('تعذّر الحصول على رمز المكالمة.');
    }
    return VoiceCallSession.fromMap(Map<String, dynamic>.from(data));
  }

  static Future<VoiceCallSession> startCall({
    required String threadType,
    required String threadId,
    String? receiverPhone,
    String? callerName,
  }) async {
    final data = await ApiClient.instance.post(
      '$_basePath/call',
      body: {
        'threadType': threadType,
        'threadId': threadId,
        if (receiverPhone != null && receiverPhone.trim().isNotEmpty)
          'receiverPhone': receiverPhone.trim(),
        if (callerName != null && callerName.trim().isNotEmpty)
          'callerName': callerName.trim(),
      },
    );
    if (data is! Map) {
      throw StateError('تعذّر بدء المكالمة.');
    }
    final map = Map<String, dynamic>.from(data);
    final pushDelivered = map['pushDelivered'] == true;
    if (!pushDelivered) {
      final reason = map['pushReason']?.toString() ?? '';
      debugPrint('VoiceCallService.startCall push not delivered: $reason');
    }
    return VoiceCallSession.fromMap(map);
  }

  static Future<Map<String, dynamic>?> fetchCallStatus({
    required String callLogId,
  }) async {
    final data = await ApiClient.instance.get(
      '$_basePath/call/status',
      queryParameters: {'callLogId': callLogId.trim()},
    );
    if (data is! Map) return null;
    return Map<String, dynamic>.from(data);
  }

  static Future<void> markConnected({
    String? callLogId,
    required String threadType,
    required String threadId,
    String? channelName,
  }) async {
    await ApiClient.instance.post(
      '$_basePath/call/connect',
      body: {
        if (callLogId != null && callLogId.trim().isNotEmpty)
          'callLogId': callLogId.trim(),
        'threadType': threadType,
        'threadId': threadId,
        if (channelName != null && channelName.trim().isNotEmpty)
          'channelName': channelName.trim(),
      },
    );
  }

  static Future<void> rejectCall({
    String? callLogId,
    required String threadType,
    required String threadId,
    String? channelName,
  }) async {
    await ApiClient.instance.post(
      '$_basePath/call/reject',
      body: {
        if (callLogId != null && callLogId.trim().isNotEmpty) 'callLogId': callLogId.trim(),
        'threadType': threadType,
        'threadId': threadId,
        if (channelName != null && channelName.trim().isNotEmpty)
          'channelName': channelName.trim(),
      },
    );
  }

  static Future<void> completeCall({
    String? callLogId,
    required String threadType,
    required String threadId,
    String? otherPartyPhone,
    required String direction,
    required String status,
    required int durationSeconds,
    String? channelName,
  }) async {
    await ApiClient.instance.post(
      '$_basePath/call/complete',
      body: {
        if (callLogId != null && callLogId.trim().isNotEmpty) 'callLogId': callLogId.trim(),
        'threadType': threadType,
        'threadId': threadId,
        if (otherPartyPhone != null && otherPartyPhone.trim().isNotEmpty)
          'otherPartyPhone': otherPartyPhone.trim(),
        'direction': direction,
        'status': status,
        'durationSeconds': durationSeconds,
        if (channelName != null && channelName.trim().isNotEmpty)
          'channelName': channelName.trim(),
      },
    );
  }
}
