import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import '../../../modules/auth/storage/local_session_store.dart';
import '../../notifications/services/push_notification_inbox.dart';
import '../models/taxi_request.dart';
import 'driver_presence_store.dart';
import 'taxi_api_service.dart';

/// مزامنة طلبات التكسي في الخلفية (iOS): جلب من Push + API عند content-available.
abstract final class TaxiDriverBackgroundSync {
  static const _pendingKey = 'taxi_bg_pending_requests_v1';
  static const _latKey = 'driver_bg_last_lat';
  static const _lngKey = 'driver_bg_last_lng';
  static const _latAtKey = 'driver_bg_last_lat_at';

  static Future<void> persistDriverLocation(double lat, double lng) async {
    if (kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_latKey, lat);
    await prefs.setDouble(_lngKey, lng);
    await prefs.setString(_latAtKey, DateTime.now().toIso8601String());
  }

  /// استجابة لطلب الموقع الحي من الخادم قبل مطابقة الرادار:
  /// يلتقط GPS الآن ويرسله عبر driver-presence-location فيقرأ الرادار
  /// الإحداثيات الحقيقية بدل المخزّنة القديمة.
  /// لا يرد إلا كابتن يريد الاتصال أصلاً (wantsOnline) — الكابتن الذي
  /// أطفأ الاتصال يدوياً يتجاهل الطلب ويبقى أوفلاين.
  static Future<void> reportLiveLocation() async {
    if (kIsWeb) return;
    try {
      final session = await LocalSessionStore.instance.readSession();
      if (session == null || (session.token ?? '').trim().isEmpty) return;
      final wantsOnline =
          await DriverPresenceStore.getWantsOnline(session.phone);
      if (!wantsOnline) return;

      ApiClient.instance.setSessionToken(session.token);

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      ).timeout(const Duration(seconds: 10));

      await TaxiApiService.updateDriverPresenceLocation(
        lat: pos.latitude,
        lng: pos.longitude,
      );
      await persistDriverLocation(pos.latitude, pos.longitude);
    } catch (error) {
      debugPrint('TaxiDriverBackgroundSync: live location report failed: $error');
    }
  }

  static Future<void> handleBackgroundPush(RemoteMessage message) async {
    if (kIsWeb) return;

    final category = message.data['category']?.toString() ?? '';
    final audience = message.data['audience']?.toString() ?? '';
    if (category != 'taxi' || audience != 'driver') return;

    final eventKey = message.data['eventKey']?.toString() ?? '';

    // طلب موقع حي من الخادم — كل المنصات: data-only عالي الأولوية يوقظ
    // التطبيق حتى المغلق على أندرويد، وcontent-available على iOS.
    if (eventKey == 'taxi:location_ping') {
      await reportLiveLocation();
      return;
    }

    if (!Platform.isIOS) return;

    final isPool = eventKey.contains('pool_new') ||
        eventKey.contains('pool_returned') ||
        eventKey == 'taxi:hurry_bump' ||
        eventKey == 'taxi:admin_assigned';
    if (!isPool) return;

    final requestId = (message.data['orderId'] ??
            message.data['requestId'] ??
            message.data['id'])
        ?.toString()
        .trim();
    if (requestId != null && requestId.isNotEmpty) {
      final requestData = PushNotificationInbox.taxiRequestDataFromMessageData(
        Map<String, dynamic>.from(message.data),
        requestId,
      );
      if (requestData != null) {
        await _enqueuePending(requestData);
      }
    }

    await _fetchIncomingFromServer();
  }

  static Future<void> _fetchIncomingFromServer() async {
    final session = await LocalSessionStore.instance.readSession();
    if (session == null || (session.token ?? '').trim().isEmpty) return;

    final wantsOnline = await DriverPresenceStore.getWantsOnline(session.phone);
    if (!wantsOnline) return;

    ApiClient.instance.setSessionToken(session.token);

    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble(_latKey);
    final lng = prefs.getDouble(_lngKey);

    try {
      final requests = await TaxiApiService.getIncomingRequests(
        lat: lat,
        lng: lng,
      );
      for (final request in requests) {
        if (request.id.trim().isEmpty || !request.isPending) continue;
        await _enqueuePending(request.toMap());
      }
    } catch (error) {
      debugPrint('TaxiDriverBackgroundSync: fetch failed: $error');
    }
  }

  static Future<void> _enqueuePending(Map<String, dynamic> requestData) async {
    final id = (requestData['id'] ?? requestData['requestId'] ?? '')
        .toString()
        .trim();
    if (id.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingKey);
    final list = <Map<String, dynamic>>[];
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              list.add(Map<String, dynamic>.from(item));
            }
          }
        }
      } catch (_) {}
    }

    list.removeWhere(
      (item) =>
          (item['id'] ?? item['requestId'] ?? '').toString().trim() == id,
    );
    list.insert(0, requestData);
    if (list.length > 8) {
      list.removeRange(8, list.length);
    }
    await prefs.setString(_pendingKey, jsonEncode(list));
  }

  /// يُستدعى عند فتح شِل الكابتن — يحقن الطلبات التي جُلبت في الخلفية.
  static Future<List<TaxiRequest>> drainPendingRequests() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingKey);
    await prefs.remove(_pendingKey);
    if (raw == null || raw.trim().isEmpty) return const [];

    final out = <TaxiRequest>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      for (final item in decoded) {
        if (item is! Map) continue;
        final request = TaxiRequest.fromMap(Map<String, dynamic>.from(item));
        if (request.id.trim().isNotEmpty && request.isPending) {
          out.add(request);
        }
      }
    } catch (error) {
      debugPrint('TaxiDriverBackgroundSync: drain failed: $error');
    }
    return out;
  }
}
