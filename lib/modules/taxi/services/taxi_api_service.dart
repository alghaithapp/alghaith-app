import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/taxi_request.dart';
import '../models/driver_model.dart';

/// خدمة API لطلبات التكسي — تتصل بـ /db/taxi/* عبر ApiClient
class TaxiApiService {
  static const String _basePath = '/db/taxi';

  /// إنشاء طلب تكسي جديد
  /// (رقم الهاتف يجي من توكن الجلسة تلقائياً)
  static Future<TaxiRequest> createRequest({
    required String pickupAddress,
    required String dropoffAddress,
    required double pickupLat,
    required double pickupLng,
    required double dropoffLat,
    required double dropoffLng,
    required double distanceKm,
    required String taxiType,
    required int confirmedFare,
    List<TaxiWaypoint> waypoints = const [],
    bool isRoundTrip = false,
    int? waitingMinutes,
    String? serviceKind,
    String? tripMode,
  }) async {
    final result = await ApiClient.instance.post('$_basePath/create', body: {
      'pickupAddress': pickupAddress,
      'dropoffAddress': dropoffAddress,
      'pickupLat': pickupLat,
      'pickupLng': pickupLng,
      'dropoffLat': dropoffLat,
      'dropoffLng': dropoffLng,
      'distanceKm': distanceKm,
      'confirmedFare': confirmedFare,
      'taxiType': taxiType,
      'tripType': isRoundTrip ? 'round_trip' : 'one_way',
      if (waitingMinutes != null) 'waitingMinutes': waitingMinutes,
      if (waypoints.isNotEmpty)
        'waypoints': waypoints.map((wp) => wp.toApiMap()).toList(),
      if (serviceKind != null && serviceKind.trim().isNotEmpty)
        'serviceKind': serviceKind.trim(),
      if (tripMode != null && tripMode.trim().isNotEmpty)
        'tripMode': tripMode.trim(),
    });
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result));
  }

  /// قبول الطلب من قبل السائق
  static Future<TaxiRequest> acceptRequest(
    String requestId, {
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
    String? driverPhoto,
    String? carImage,
  }) async {
    final result = await ApiClient.instance.post('$_basePath/accept', body: {
      'requestId': requestId,
      if (driverName != null && driverName.isNotEmpty) 'driverName': driverName,
      if (vehicleModel != null && vehicleModel.isNotEmpty) 'vehicleModel': vehicleModel,
      if (plateNumber != null && plateNumber.isNotEmpty) 'plateNumber': plateNumber,
      if (driverPhoto != null && driverPhoto.isNotEmpty) 'driverPhoto': driverPhoto,
      if (carImage != null && carImage.isNotEmpty) 'carImage': carImage,
    });
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// رفض الطلب من قبل السائق
  static Future<void> rejectRequest(String requestId) async {
    await ApiClient.instance.post('$_basePath/reject', body: {
      'requestId': requestId,
    });
  }

  /// تحويل الرحلة بعد القبول إلى كباتن آخرين
  static Future<TaxiRequest> transferRequest(
    String requestId, {
    String? reason,
  }) async {
    final result = await ApiClient.instance.post('$_basePath/transfer', body: {
      'requestId': requestId,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// إلغاء الرحلة من الكابتن بعد القبول (سبب إلزامي) — تُلغى فوراً للزبون.
  static Future<TaxiRequest> driverCancelRequest(
    String requestId, {
    required String reason,
  }) async {
    final result = await ApiClient.instance.post('$_basePath/driver-cancel', body: {
      'requestId': requestId,
      'reason': reason.trim(),
    });
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// حالة عقوبات/تجميد حساب الكابتن.
  static Future<Map<String, dynamic>> getDriverPenaltyStatus() async {
    final result = await ApiClient.instance.get('$_basePath/driver-penalty-status');
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  /// تحديث حالة الطلب (arrived, picked_up, completed)
  static Future<void> updateStatus(
    String requestId,
    String statusKey, {
    int? collectedFare,
  }) async {
    await ApiClient.instance.post('$_basePath/status', body: {
      'requestId': requestId,
      'statusKey': statusKey,
      if (collectedFare != null) 'collectedFare': collectedFare,
    });
  }

  /// إلغاء الطلب المعلّق فوراً
  static Future<TaxiRequest?> cancelRequest(String requestId, {String? reason}) async {
    final result = await ApiClient.instance.post('$_basePath/cancel', body: {
      'requestId': requestId,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    if (result == null) return null;
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// «أنا مستعجل»: رفع الأجرة +1000 أثناء انتظار كابتن
  static Future<TaxiRequest> bumpFare(String requestId) async {
    final result = await ApiClient.instance.post('$_basePath/bump-fare', body: {
      'requestId': requestId,
    });
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// طلب إلغاء بعد قبول السائق (بانتظار موافقته)
  static Future<TaxiRequest?> requestTripCancellation(
    String requestId, {
    String? reason,
  }) async {
    final result =
        await ApiClient.instance.post('$_basePath/request-cancellation', body: {
      'requestId': requestId,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    if (result == null) return null;
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// تحديث موقع السائق أثناء الرحلة النشطة
  static Future<TaxiRequest?> updateDriverTripLocation({
    required String requestId,
    required double lat,
    required double lng,
  }) async {
    final result = await ApiClient.instance.post('$_basePath/driver-location', body: {
      'requestId': requestId,
      'lat': lat,
      'lng': lng,
    });
    if (result == null) return null;
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// تحديث موقع السائق المتصل خارج الرحلة النشطة (للمطابقة السريعة فقط)
  static Future<void> updateDriverPresenceLocation({
    required double lat,
    required double lng,
    String? taxiType,
    bool? available,
  }) async {
    await ApiClient.instance.post('$_basePath/driver-presence-location', body: {
      'lat': lat,
      'lng': lng,
      if (taxiType != null && taxiType.trim().isNotEmpty)
        'taxiType': taxiType.trim(),
      if (available != null) 'available': available,
    });
  }

  /// جلب الطلب النشط للزبون
  static Future<TaxiRequest?> getActiveRequest() async {
    final result = await ApiClient.instance.get('$_basePath/active');
    if (result == null) return null;
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result));
  }

  /// جلب الطلب النشط للسائق
  static Future<TaxiRequest?> getDriverActiveRequest() async {
    final result = await ApiClient.instance.get('$_basePath/driver-active');
    if (result == null) return null;
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result));
  }

  /// آخر رحلة مكتملة بانتظار التقييم
  static Future<TaxiRequest?> getPendingRatingRequest() async {
    final result = await ApiClient.instance.get('$_basePath/pending-rating');
    if (result == null) return null;
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result));
  }

  /// تقييم السائق بعد الرحلة
  static Future<TaxiRequest> rateTrip({
    required String requestId,
    required int rating,
    String? comment,
  }) async {
    final result = await ApiClient.instance.post('$_basePath/rate', body: {
      'requestId': requestId,
      'rating': rating,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
    });
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }

  /// تقديم شكوى على الكابتن بعد اكتمال الرحلة
  /// (كيان مستقل taxi_complaints — POST /db/taxi/complaints)
  static Future<TaxiRequest> submitComplaint({
    required String requestId,
    required String note,
  }) async {
    await ApiClient.instance.post('$_basePath/complaints', body: {
      'requestId': requestId,
      'note': note.trim(),
    });
    // نعيد جلب الرحلة المحدّثة (تحمل complaintNote) للحفاظ على توافق الواجهة.
    final request = await ApiClient.instance.get('$_basePath/request/$requestId');
    if (request is Map) {
      return TaxiRequest.fromMap(Map<String, dynamic>.from(request));
    }
    throw ApiException('تعذر تحميل الطلب بعد تقديم الشكوى.');
  }

  /// جلب تاريخ الطلبات للزبون (افتراضي آخر 10، والباقي عبر offset)
  static Future<TaxiCustomerHistoryPage> getHistory({
    int limit = 10,
    int offset = 0,
  }) async {
    final result = await ApiClient.instance.get(
      '$_basePath/history',
      queryParameters: {
        'limit': limit.toString(),
        'offset': offset.toString(),
      },
    );
    if (result == null) {
      return const TaxiCustomerHistoryPage(items: []);
    }
    // توافق مع الاستجابة القديمة (مصفوفة فقط).
    if (result is List) {
      return TaxiCustomerHistoryPage(
        items: result
            .whereType<Map>()
            .map((e) => TaxiRequest.fromMap(Map<String, dynamic>.from(e)))
            .toList(),
        hasMore: false,
        limit: limit,
        offset: offset,
      );
    }
    if (result is! Map) return const TaxiCustomerHistoryPage(items: []);
    final map = Map<String, dynamic>.from(result);
    final rawItems = map['items'] ?? map['requests'] ?? map['data'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => TaxiRequest.fromMap(Map<String, dynamic>.from(e)))
            .toList()
        : <TaxiRequest>[];
    final statsRaw = map['stats'];
    TaxiCustomerHistoryStats? stats;
    if (statsRaw is Map) {
      stats = TaxiCustomerHistoryStats.fromMap(
        Map<String, dynamic>.from(statsRaw),
      );
    }
    return TaxiCustomerHistoryPage(
      items: items,
      hasMore: map['hasMore'] == true,
      limit: (map['limit'] as num?)?.toInt() ?? limit,
      offset: (map['offset'] as num?)?.toInt() ?? offset,
      stats: stats,
    );
  }

  /// جلب تاريخ الطلبات للسائق
  static Future<List<TaxiRequest>> getDriverHistory() async {
    final result = await ApiClient.instance.get('$_basePath/driver-history');
    if (result == null) return [];
    final list = (result as List)
        .map((e) => TaxiRequest.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    return list;
  }

  /// تحديث حالة اتصال السائق (متصل/غير متصل)
  static Future<void> setDriverOnlineStatus(
    bool isOnline, {
    bool manual = false,
  }) async {
    await ApiClient.instance.post('$_basePath/driver-status', body: {
      'isOnline': isOnline,
      if (manual) 'manual': true,
    });
  }

  /// جلب الطلبات الواردة للسائق
  static Future<List<TaxiRequest>> getIncomingRequests({
    double? lat,
    double? lng,
    String? taxiType,
  }) async {
    final query = <String, String>{};
    if (lat != null && lat != 0) query['lat'] = lat.toString();
    if (lng != null && lng != 0) query['lng'] = lng.toString();
    if (taxiType != null && taxiType.trim().isNotEmpty) {
      query['taxiType'] = taxiType.trim();
    }
    final result = await ApiClient.instance.get(
      '$_basePath/incoming-requests',
      queryParameters: query.isEmpty ? null : query,
    );
    if (result == null) return [];
    final list = (result as List)
        .map((e) => TaxiRequest.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    return list;
  }

  static Future<Map<String, dynamic>> testPushNotification() async {
    final result = await ApiClient.instance.post('$_basePath/debug/test-push');
    if (result is! Map) return {};
    return Map<String, dynamic>.from(result);
  }

  /// تقدير الأسعار من الـ Backend (المصدر الوحيد)
  static Future<Map<String, int>> estimateFares({
    required double distanceKm,
    required bool isRoundTrip,
    String pickupAddress = '',
    String dropoffAddress = '',
    double? pickupLat,
    double? pickupLng,
    double? dropoffLat,
    double? dropoffLng,
  }) async {
    final tripType = isRoundTrip ? 'round_trip' : 'one_way';
    final result = await ApiClient.instance.get(
      '$_basePath/estimate-fare',
      queryParameters: {
        'distance': distanceKm.toStringAsFixed(2),
        'types': ['economic', 'six_seater', 'starx11'].join(','),
        'tripType': tripType,
        if (pickupAddress.trim().isNotEmpty) 'pickupAddress': pickupAddress.trim(),
        if (dropoffAddress.trim().isNotEmpty) 'dropoffAddress': dropoffAddress.trim(),
        if (pickupLat != null) 'pickupLat': pickupLat.toString(),
        if (pickupLng != null) 'pickupLng': pickupLng.toString(),
        if (dropoffLat != null) 'dropoffLat': dropoffLat.toString(),
        if (dropoffLng != null) 'dropoffLng': dropoffLng.toString(),
      },
    );
    if (result is! Map) return {};
    final results = result['results'];
    if (results is! Map) return {};
    final map = <String, int>{};
    for (final entry in results.entries) {
      if (entry.value is Map) {
        final fare = (entry.value as Map)['fare'];
        if (fare is int) map[entry.key] = fare;
        if (fare is double) map[entry.key] = fare.round();
      }
    }
    return map;
  }

  /// جلب السائقين القريبين
  static Future<List<DriverModel>> getNearbyDrivers(
    double lat,
    double lng,
    String taxiType,
  ) async {
    final result = await ApiClient.instance.get(
      '$_basePath/nearby-drivers',
      queryParameters: {
        'lat': lat.toString(),
        'lng': lng.toString(),
        'taxiType': taxiType,
      },
    );
    if (result == null) return [];
    final list = (result as List)
        .map((e) => DriverModel.fromMap(Map<String, dynamic>.from(e)))
        .toList();
    return list;
  }

  /// عدد الكباتن المتاحين قرب نقطة الانطلاق (لشاشة انتظار الزبون).
  static Future<Map<int, int>> getNearbyDriverCounts({
    required double lat,
    required double lng,
    String taxiType = 'economic',
  }) async {
    try {
      final result = await ApiClient.instance.get(
        '$_basePath/nearby-count',
        queryParameters: {
          'lat': lat.toString(),
          'lng': lng.toString(),
          'taxiType': taxiType,
        },
      );
      if (result is! Map) return {};
      final counts = <int, int>{};
      final bands = result['countsByRadiusKm'];
      if (bands is Map) {
        for (final entry in bands.entries) {
          final radius = int.tryParse(entry.key.toString());
          final count = entry.value;
          if (radius != null && count is num && count >= 0) {
            counts[radius] = count.toInt();
          }
        }
      }
      // التوافق مع الخادم القديم: العدد المرسل خاص بنطاق 10 كم فقط.
      final radius = result['radiusKm'];
      final count = result['count'];
      if (radius is num && radius > 0 && count is num && count >= 0) {
        counts.putIfAbsent(radius.toInt(), () => count.toInt());
      }
      return counts;
    } catch (_) {
      return {};
    }
  }

  /// جلب طلب واحد بالمعرّف (للعرض الفوري عند فتح الإشعار بدون بيانات).
  static Future<TaxiRequest?> getTaxiRequestById(String requestId) async {
    final result = await ApiClient.instance
        .get('$_basePath/request/${Uri.encodeComponent(requestId)}');
    if (result is Map) {
      return TaxiRequest.fromMap(Map<String, dynamic>.from(result));
    }
    return null;
  }

  static Future<List<TaxiRequest>> getBazaarIncomingRequests() async {
    final result = await ApiClient.instance.get('$_basePath/bazaar/incoming');
    if (result is! List) return [];
    return result
        .whereType<Map>()
        .map((e) => TaxiRequest.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<bool> isDesignatedBazaarDriver() async {
    final result = await ApiClient.instance.get('$_basePath/bazaar/is-designated');
    if (result is Map) return result['designated'] == true;
    return false;
  }

  /// إكمال رحلة الذهاب عند البازار — يُكمل طلب الذهاب وينشئ طلب عودة مستقلاً
  /// يُستلم حصرياً بكود الرحلة من أي كابتن بازار.
  static Future<Map<String, dynamic>> completeBazaarOutbound(
    String requestId, {
    int? collectedFare,
  }) async {
    final result = await ApiClient.instance.post(
      '$_basePath/bazaar/complete-outbound',
      body: {
        'requestId': requestId,
        if (collectedFare != null) 'collectedFare': collectedFare,
      },
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return {'success': true};
  }

  static Future<TaxiRequest> claimBazaarReturnByCode(
    String tripCode, {
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
    String? driverPhoto,
    String? carImage,
  }) async {
    final result = await ApiClient.instance.post(
      '$_basePath/bazaar/claim-return',
      body: {
        'tripCode': tripCode.trim(),
        if (driverName != null) 'driverName': driverName,
        if (vehicleModel != null) 'vehicleModel': vehicleModel,
        if (plateNumber != null) 'plateNumber': plateNumber,
        if (driverPhoto != null) 'driverPhoto': driverPhoto,
        if (carImage != null) 'carImage': carImage,
      },
    );
    return TaxiRequest.fromMap(Map<String, dynamic>.from(result as Map));
  }
}

class TaxiCustomerHistoryStats {
  final int tripCount;
  final double totalDistanceKm;
  final int totalHours;

  const TaxiCustomerHistoryStats({
    this.tripCount = 0,
    this.totalDistanceKm = 0,
    this.totalHours = 0,
  });

  factory TaxiCustomerHistoryStats.fromMap(Map<String, dynamic> map) {
    return TaxiCustomerHistoryStats(
      tripCount: (map['tripCount'] as num?)?.toInt() ?? 0,
      totalDistanceKm: (map['totalDistanceKm'] as num?)?.toDouble() ?? 0,
      totalHours: (map['totalHours'] as num?)?.toInt() ?? 0,
    );
  }
}

class TaxiCustomerHistoryPage {
  final List<TaxiRequest> items;
  final bool hasMore;
  final int limit;
  final int offset;
  final TaxiCustomerHistoryStats? stats;

  const TaxiCustomerHistoryPage({
    required this.items,
    this.hasMore = false,
    this.limit = 10,
    this.offset = 0,
    this.stats,
  });
}
