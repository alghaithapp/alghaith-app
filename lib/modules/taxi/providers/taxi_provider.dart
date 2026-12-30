import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgresChangeEvent, RealtimeChannel;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../services/app_config_service.dart';
import '../../../services/supabase_service.dart';
import '../../../modules/notifications/services/notification_hub.dart';
import '../../../modules/notifications/services/push_notification_inbox.dart';
import '../services/taxi_socket_service.dart';
import '../models/taxi_request.dart';
import '../utils/taxi_status_confirmation.dart';
import '../utils/taxi_realtime_location_filter.dart';
import '../models/taxi_favorite_place.dart';
import '../models/taxi_saved_place_use.dart';
import '../services/taxi_active_trip_store.dart';
import '../models/driver_model.dart';
import '../services/taxi_api_service.dart';
import '../services/taxi_favorites_service.dart';
import '../utils/driver_readiness.dart';

/// مزود حالة التكسي (Provider) — يدير الطلبات، السائقين القريبين، والـ Polling
class TaxiProvider extends ChangeNotifier {
  List<TaxiRequest> _requests = [];
  TaxiRequest? _currentRequest;
  TaxiRequest? _tripAwaitingRating;
  final Set<String> _dismissedRatingIds = {};
  List<DriverModel> _nearbyDrivers = [];
  List<TaxiRequest> _incomingRequests = [];
  bool _isLoading = false;
  bool _isLoadingMoreHistory = false;
  bool _customerHistoryHasMore = false;
  TaxiCustomerHistoryStats? _customerHistoryStats;
  bool _isOnline = false;
  DriverReadinessStatus? _readinessStatus;
  String? _error;
  Timer? _pollTimer;
  Timer? _incomingPoolTimer;
  DateTime? _incomingBurstUntil;
  final List<Timer> _boostTimers = [];
  bool _activePollEnabled = false;
  bool _pollIsDriver = false;
  String? _pollPhone;
  /// هل نريد استطلاع الطلبات الواردة؟ يُوقف مؤقتاً في الخلفية لأن FCM يكفي.
  bool _incomingPollingWanted = false;
  bool _appInBackground = false;
  List<TaxiFavoritePlace> _favoritePlaces = [];
  TaxiPendingSavedPlace? _pendingSavedPlace;
  TaxiRequest? _pendingTripReplay;
  RealtimeChannel? _activeRequestChannel;
  String? _activeRealtimeKey;
  String? _lastRealtimeTripFingerprint;
  RealtimeChannel? _incomingRequestChannel;
  double? _incomingPollLat;
  double? _incomingPollLng;
  String? _incomingPollTaxiType;
  bool _requestExpired = false;
  bool _incomingSnapshotReady = false;
  final Set<String> _seenIncomingRequestIds = {};

  /// طلبات مُحقونة من الإشعارات للعرض الفوري — تبقى مؤقتاً حتى يرد الخادم.
  final Map<String, DateTime> _injectedIncomingRequests = {};
  static const Duration _injectedGracePeriod = Duration(seconds: 60);
  final Map<String, DateTime> _cancelledIncomingIds = {};

  /// طلبات «أخذها كابتن» — ليست ملغاة وقد تعود معلّقة (تحويل / إعادة إرسال).
  /// تُخفى لحظياً عن ردّ متأخر، وتظهر فوراً إن أعادتها قائمة أحدث من الخادم.
  final Map<String, DateTime> _takenIncomingIds = {};
  static const Duration _takenMemory = Duration(seconds: 20);

  /// إجراءات كابتن بانتظار تأكيد الباكند (قبول / تحديث مرحلة) — يمنع إعادة النقر.
  final Set<String> _pendingBackendActionIds = {};
  static const int _backendActionMaxAttempts = 3;

  /// يُستدعى عند ظهور طلبات واردة جديدة بعد أول لقطة (Polling / Realtime).
  void Function(List<TaxiRequest> requests)? onNewIncomingRequests;

  bool _isRememberedCancelled(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return false;
    final at = _cancelledIncomingIds[id];
    if (at == null) return false;
    if (DateTime.now().difference(at) > const Duration(minutes: 30)) {
      _cancelledIncomingIds.remove(id);
      return false;
    }
    return true;
  }

  void _rememberCancelledIncoming(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    _cancelledIncomingIds[id] = DateTime.now();
    _cancelledIncomingIds.removeWhere(
      (_, stamped) =>
          DateTime.now().difference(stamped) > const Duration(minutes: 30),
    );
  }

  bool _isRecentlyTaken(String requestId) {
    final at = _takenIncomingIds[requestId.trim()];
    if (at == null) return false;
    if (DateTime.now().difference(at) <= _takenMemory) return true;
    _takenIncomingIds.remove(requestId.trim());
    return false;
  }

  bool _isHiddenIncoming(String requestId) =>
      _isRememberedCancelled(requestId) ||
      _isRecentlyTaken(requestId) ||
      PushNotificationInbox.isDriverDeclined(requestId);

  void handleIncomingTaken(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    _takenIncomingIds[id] = DateTime.now();
    _seenIncomingRequestIds.remove(id);
    removeIncomingRequest(id);
  }

  /// عرض فوري للطلب من بيانات الإشعار دون انتظار "متصل" أو جلب الخادم.
  /// يعيد false إذا كان الطلب خارج نطاق البحث المتوسّع للكابتن.
  bool injectIncomingRequest(TaxiRequest request) {
    final id = request.id.trim();
    if (id.isEmpty) return false;
    final active = currentRequest;
    final busyOnTrip = active != null &&
        active.id.isNotEmpty &&
        !active.isCompleted &&
        !active.isCancelled;
    if (busyOnTrip) return false;
    if (_isRecentlyTaken(id) || PushNotificationInbox.isDriverDeclined(id)) {
      return false;
    }
    if (_isRememberedCancelled(id) || request.isCancelled) {
      removeIncomingRequest(id, cancelled: true);
      return false;
    }
    final index = _incomingRequests.indexWhere((r) => r.id == id);
    if (index >= 0) {
      _incomingRequests[index] = request;
    } else {
      _incomingRequests.add(request);
    }
    _injectedIncomingRequests[id] = DateTime.now();
    _sortIncomingRequests();
    notifyListeners();
    return true;
  }

  void removeIncomingRequest(String requestId, {bool cancelled = false}) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    if (cancelled) _rememberCancelledIncoming(id);
    final existed = _incomingRequests.any((r) => r.id.trim() == id) ||
        _injectedIncomingRequests.containsKey(id);
    _incomingRequests.removeWhere((r) => r.id.trim() == id);
    _injectedIncomingRequests.remove(id);
    if (id.isNotEmpty) {
      PushNotificationInbox.cancelTaxiRequestNotification(id);
    }
    if (existed) notifyListeners();
  }

  void handleIncomingCancelled(String requestId) {
    final id = requestId.trim();
    removeIncomingRequest(id, cancelled: true);
    // مهم: إزالة الرحلة النشطة فوراً إن أُلغيت — لا ننتظر مزامنة الشبكة.
    if (id.isNotEmpty && _currentRequest?.id.trim() == id) {
      _currentRequest = null;
      unawaited(TaxiActiveTripStore.instance.clear());
      _syncedDriverAssignedRequests = _syncedDriverAssignedRequests
          .where((r) => r.id.trim() != id)
          .toList();
      notifyListeners();
    }
  }

  void _sortIncomingRequests() {
    _incomingRequests.sort((a, b) {
      if (a.isAdminCustomer == b.isAdminCustomer) return 0;
      return a.isAdminCustomer ? -1 : 1;
    });
  }

  // ── Getters ──

  List<TaxiRequest> get requests => List.unmodifiable(_requests);

  TaxiRequest? get currentRequest => _currentRequest;

  /// تحديث موقع الكابتن من Socket فوراً بدون إعادة جلب الطلب كاملاً.
  void applySocketLocationUpdate(Map<String, dynamic> data) {
    final current = _currentRequest;
    if (current == null) return;
    final id = (data['id'] ?? data['requestId'] ?? '').toString().trim();
    if (id.isEmpty || id != current.id.trim()) return;
    if (current.isCompleted || current.isCancelled) return;

    final lat = (data['driverLat'] as num?)?.toDouble();
    final lng = (data['driverLng'] as num?)?.toDouble();
    if (lat == null || lng == null || lat == 0 || lng == 0) return;

    final eta = (data['liveEtaSeconds'] as num?)?.toInt();
    final etaKm = (data['liveEtaDistanceKm'] as num?)?.toDouble();
    DateTime? updatedAt;
    final rawUpdated = data['updatedAt'] ?? data['driverLocationUpdatedAt'];
    if (rawUpdated != null) {
      updatedAt = DateTime.tryParse(rawUpdated.toString());
    }
    if (updatedAt != null) {
      final age = DateTime.now().difference(updatedAt);
      if (age > const Duration(seconds: 90) ||
          age < const Duration(seconds: -10)) return;
      final previousAt = current.driverLocationUpdatedAt;
      if (previousAt != null && updatedAt.isBefore(previousAt)) return;
    }

    _currentRequest = current.copyWith(
      driverLat: lat,
      driverLng: lng,
      liveEtaSeconds: eta ?? current.liveEtaSeconds,
      liveEtaDistanceKm: etaKm ?? current.liveEtaDistanceKm,
      driverLocationUpdatedAt: updatedAt ?? DateTime.now(),
    );
    notifyListeners();
  }

  TaxiRequest? get tripAwaitingRating => _tripAwaitingRating;

  List<TaxiRequest> get incomingRequests => List.unmodifiable(_incomingRequests);

  /// آخر موقع معروف للكابتن أثناء استطلاع الطلبات الواردة.
  double? get incomingPollLat => _incomingPollLat;
  double? get incomingPollLng => _incomingPollLng;

  List<TaxiRequest> get activeRequests =>
      _requests.where((r) => !r.isCompleted && !r.isCancelled).toList();

  List<TaxiRequest> get completedRequests =>
      _requests.where((r) => r.isCompleted).toList();

  List<TaxiRequest> get completedTrips => completedRequests;

  /// آخر رحلات السجل للزبون (مكتمل + ملغي) — الأحدث أولاً.
  List<TaxiRequest> get customerHistoryRequests {
    final list = _requests
        .where((r) => r.isCompleted || r.isCancelled)
        .toList();
    list.sort((a, b) {
      final aAt = a.completedAt ?? a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bAt = b.completedAt ?? b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bAt.compareTo(aAt);
    });
    return list;
  }

  static const int customerHistoryDisplayLimit = 10;

  List<TaxiRequest> get customerHistoryRecent =>
      customerHistoryRequests.take(customerHistoryDisplayLimit).toList();

  /// عدد الرحلات المكتملة (مع الغيث).
  int get customerCompletedTripCount =>
      _customerHistoryStats?.tripCount ?? completedRequests.length;

  /// مجموع كيلومترات الرحلات المكتملة.
  double get customerTotalDistanceKm =>
      _customerHistoryStats?.totalDistanceKm ??
      completedRequests.fold<double>(
        0,
        (sum, r) => sum + (r.billedDistanceKm > 0 ? r.billedDistanceKm : 0),
      );

  /// مجموع ساعات الرحلات المكتملة (مقرب لأقرب ساعة).
  int get customerTotalTripHours {
    if (_customerHistoryStats != null) {
      return _customerHistoryStats!.totalHours;
    }
    final seconds = completedRequests.fold<int>(
      0,
      (sum, r) => sum + r.completedTripDurationSeconds,
    );
    if (seconds <= 0) return 0;
    return (seconds / 3600).round().clamp(0, 999999);
  }

  int get todayEarnings =>
      _requests.where((r) => r.isCompleted && r.completedAt != null && _isSameDay(r.completedAt!)).fold(0, (sum, r) => sum + r.fare);

  int get weeklyEarnings =>
      _requests.where((r) => r.isCompleted && r.completedAt != null && _isSameWeek(r.completedAt!)).fold(0, (sum, r) => sum + r.fare);

  int get monthlyEarnings =>
      _requests.where((r) => r.isCompleted && r.completedAt != null && _isSameMonth(r.completedAt!)).fold(0, (sum, r) => sum + r.fare);

  int get totalEarnings =>
      _requests.where((r) => r.isCompleted).fold(0, (sum, r) => sum + r.fare);

  double get todayDistanceKm =>
      _requests.where((r) => r.isCompleted && r.completedAt != null && _isSameDay(r.completedAt!))
          .fold<double>(0, (sum, r) => sum + r.distanceKm);

  List<TaxiRequest> get pendingRequests =>
      _requests.where((r) => r.isPending).toList();

  List<DriverModel> get nearbyDrivers => List.unmodifiable(_nearbyDrivers);

  bool get isLoading => _isLoading;

  bool get isLoadingMoreHistory => _isLoadingMoreHistory;

  bool get customerHistoryHasMore => _customerHistoryHasMore;

  TaxiCustomerHistoryStats? get customerHistoryStats => _customerHistoryStats;

  bool get isOnline => _isOnline;

  DriverReadinessStatus? get readinessStatus => _readinessStatus;

  String? get error => _error;

  /// هل يوجد إجراء (قبول/تحديث حالة) بانتظار تأكيد السيرفر لهذا الطلب؟
  bool isBackendActionPending(String? requestId) {
    final id = (requestId ?? '').trim();
    if (id.isEmpty) return false;
    return _pendingBackendActionIds.contains(id);
  }

  void _beginBackendAction(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    if (_pendingBackendActionIds.add(id)) {
      notifyListeners();
    }
  }

  void _endBackendAction(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    if (_pendingBackendActionIds.remove(id)) {
      notifyListeners();
    }
  }

  List<TaxiFavoritePlace> get favoritePlaces =>
      List<TaxiFavoritePlace>.unmodifiable(_favoritePlaces);

  TaxiPendingSavedPlace? get pendingSavedPlace => _pendingSavedPlace;

  void setPendingSavedPlace(TaxiFavoritePlace place, TaxiSavedPlaceField field) {
    _pendingSavedPlace = TaxiPendingSavedPlace(place: place, field: field);
    notifyListeners();
  }

  TaxiPendingSavedPlace? takePendingSavedPlace() {
    final pending = _pendingSavedPlace;
    _pendingSavedPlace = null;
    return pending;
  }

  bool get hasExpired => _requestExpired;

  TaxiRequest? get pendingTripReplay => _pendingTripReplay;

  void setPendingTripReplay(TaxiRequest request) {
    _pendingTripReplay = request;
    notifyListeners();
  }

  TaxiRequest? takePendingTripReplay() {
    final trip = _pendingTripReplay;
    _pendingTripReplay = null;
    return trip;
  }

  Future<void> loadFavoritePlaces() async {
    try {
      _favoritePlaces = await TaxiFavoritesService.loadPlaces();
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> saveFavoritePlace(TaxiFavoritePlace place) async {
    try {
      _favoritePlaces = await TaxiFavoritesService.savePlace(place);
      _error = null;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteFavoritePlace(String id) async {
    try {
      _favoritePlaces = await TaxiFavoritesService.deletePlace(id);
      _error = null;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  int get todayTrips => completedRequests.length;

  void hydrateOnlineFromProfile(Map<String, dynamic>? profile) {
    final available = profile?['available'];
    if (available is bool) {
      _isOnline = available;
      notifyListeners();
    }
  }

  void hydrateOnline(bool value) {
    if (_isOnline == value) return;
    _isOnline = value;
    notifyListeners();
  }

  void setReadinessStatus(DriverReadinessStatus status) {
    _readinessStatus = status;
    notifyListeners();
  }

  // ── Toggle حالة الاتصال ──

  Future<void> toggleOnline() async {
    final previous = _isOnline;
    final next = !previous;
    _isOnline = next;
    _error = null;
    notifyListeners();

    try {
      await TaxiApiService.setDriverOnlineStatus(next, manual: true);
    } catch (e) {
      _isOnline = previous;
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> setOnline(bool value, {bool force = false}) async {
    if (!force && _isOnline == value) return;
    if (value) {
      await refreshDriverPenaltyStatus();
      if (isDriverPenaltyFrozen) {
        final raw = _driverPenaltyStatus?['remainingMs'];
        final ms = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
        final mins = (ms / 60000).ceil().clamp(1, 999);
        _error =
            'حسابك محظور مؤقتاً بسبب عقوبات الإلغاء. حاول بعد حوالي $mins دقيقة.';
        notifyListeners();
        throw Exception(_error);
      }
    }
    final previous = _isOnline;
    _isOnline = value;
    _error = null;
    notifyListeners();

    try {
      await TaxiApiService.setDriverOnlineStatus(value, manual: true);
      if (value) {
        // بعد الاتصال: أعد لقطة القائمة ليُعرض أي طلب معلّق فات الكابتن وهو غير متصل.
        _incomingSnapshotReady = false;
        _seenIncomingRequestIds.clear();
        unawaited(fetchIncomingRequests());
      }
    } catch (e) {
      _isOnline = previous;
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// إلغاء أي طلب نشط قديم (في حال فشل الرد من المحاولة السابقة).
  Future<void> _cancelActiveRequestIfAny() async {
    if (_currentRequest != null && _currentRequest!.canCustomerCancel) {
      try {
        await TaxiApiService.cancelRequest(
          _currentRequest!.id,
          reason: 'تم استبداله بطلب جديد',
        );
      } catch (_) {}
    }
  }

  bool _isTransientTaxiApiError(Object error) {
    if (error is ApiException) {
      final code = error.statusCode ?? 0;
      if (code == 429 || code == 408 || code == 502 || code == 503 || code == 504) {
        return true;
      }
    }
    final text = error.toString().toLowerCase();
    return text.contains('too many requests') ||
        text.contains('timeout') ||
        text.contains('timed out') ||
        text.contains('socket') ||
        text.contains('connection') ||
        text.contains('network') ||
        text.contains('failed host lookup');
  }

  String _customerCreateErrorMessage(Object error) {
    final raw = error.toString().replaceFirst('ApiException: ', '').trim();
    if (_isTransientTaxiApiError(error)) {
      return 'السيرفر مشغول لحظياً. إن كان طلبك قد أُرسل ستظهر شاشة الانتظار تلقائياً، وإلا أعد المحاولة بعد لحظات.';
    }
    return raw.isNotEmpty ? raw : 'تعذّر إنشاء الطلب. حاول مجدداً.';
  }

  Future<TaxiRequest?> _recoverActiveCustomerRequest() async {
    try {
      final active = await TaxiApiService.getActiveRequest();
      if (_isActiveCustomerTrip(active)) return active;
    } catch (_) {}
    return null;
  }

  void _adoptCreatedCustomerRequest(TaxiRequest request) {
    _currentRequest = request;
    _error = null;
    final existing = _requests.indexWhere((r) => r.id == request.id);
    if (existing >= 0) {
      _requests[existing] = request;
    } else {
      _requests.insert(0, request);
    }
    if (_activePollEnabled && !_pollIsDriver) {
      _restartActiveRealtime(
        isDriver: false,
        phone: _pollPhone,
        requestId: request.id,
      );
      boostCustomerTripPolling(phone: _pollPhone);
    }
  }

  // ── إنشاء طلب ──

  Future<TaxiRequest?> createTaxiRequest({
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
    _isLoading = true;
    _error = null;
    notifyListeners();

    // إلغاء أي طلب نشط قديم (في حال فشل الرد من المحاولة السابقة)
    try {
      await _cancelActiveRequestIfAny();
    } catch (_) {}

    try {
      final request = await TaxiApiService.createRequest(
        pickupAddress: pickupAddress,
        dropoffAddress: dropoffAddress,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        dropoffLat: dropoffLat,
        dropoffLng: dropoffLng,
        distanceKm: distanceKm,
        confirmedFare: confirmedFare,
        taxiType: taxiType,
        waypoints: waypoints,
        isRoundTrip: isRoundTrip,
        waitingMinutes: waitingMinutes,
        serviceKind: serviceKind,
        tripMode: tripMode,
      );
      _adoptCreatedCustomerRequest(request);
      return request;
    } catch (e) {
      // الطلب قد يُحفظ على السيرفر حتى لو فشل الرد (شبكة/ازدحام).
      // نستعيد الطلب النشط بدل إظهار خطأ مضلل للمستخدم.
      final recovered = await _recoverActiveCustomerRequest();
      if (recovered != null) {
        _adoptCreatedCustomerRequest(recovered);
        return recovered;
      }
      _error = _customerCreateErrorMessage(e);
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── قبول الطلب ──

  Future<bool> acceptRequest(
    String requestId, {
    TaxiRequest? requestSnapshot,
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
    String? driverPhoto,
    String? carImage,
  }) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }

    if (_pendingBackendActionIds.contains(trimmedId)) {
      return false;
    }

    TaxiRequest? pending = _findTaxiRequest(trimmedId);
    if (pending == null) {
      for (final r in _incomingRequests) {
        if (r.id == trimmedId) {
          pending = r;
          break;
        }
      }
    }
    pending ??= requestSnapshot;
    if (pending == null || pending.id.trim() != trimmedId) {
      _error = 'الطلب غير موجود في قائمتك';
      notifyListeners();
      return false;
    }

    // لا تظهر الرحلة قبل تأكيد الخادم: قد يكون كابتن آخر قبلها في اللحظة نفسها.
    _error = null;
    _beginBackendAction(trimmedId);

    try {
      final accepted = await _acceptRequestWithRetries(
        trimmedId,
        driverName: driverName,
        vehicleModel: vehicleModel,
        plateNumber: plateNumber,
        driverPhoto: driverPhoto,
        carImage: carImage,
      );
      _currentRequest = accepted;
      unawaited(TaxiActiveTripStore.instance.save(accepted));
      _incomingRequests.removeWhere((r) => r.id == trimmedId);
      _injectedIncomingRequests.remove(trimmedId);
      _syncedDriverAssignedRequests = _dedupeTaxiByStatusSource([
        ..._syncedDriverAssignedRequests.where((r) => r.id != accepted.id),
        accepted,
      ]);
      _error = null;
      _endBackendAction(trimmedId);
      unawaited(refreshTaxiRequests());
      notifyListeners();
      return true;
    } catch (e) {
      final message = _driverAcceptErrorMessage(e);
      final gone = _isTaxiRequestGoneError(message);

      if (_isTransientTaxiApiError(e) && !gone) {
        // ربما وصل القبول وضاع الرد — الخادم هو من يحدد هل الرحلة لهذا الكابتن.
        await loadDriverActiveRequest();
        if (_currentRequest?.id == trimmedId) {
          _incomingRequests.removeWhere((r) => r.id == trimmedId);
          _injectedIncomingRequests.remove(trimmedId);
          _error = null;
          _endBackendAction(trimmedId);
          notifyListeners();
          return true;
        }
        _error = 'تعذر تأكيد القبول. تحقق من الشبكة وحاول مرة أخرى.';
        _endBackendAction(trimmedId);
        notifyListeners();
        return false;
      }

      _error = message;
      if (gone) {
        if (message == 'ألغى الزبون الطلب.') {
          removeIncomingRequest(trimmedId, cancelled: true);
        } else {
          handleIncomingTaken(trimmedId);
        }
      }
      _endBackendAction(trimmedId);
      notifyListeners();
      return false;
    }
  }

  Future<TaxiRequest> _acceptRequestWithRetries(
    String trimmedId, {
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
    String? driverPhoto,
    String? carImage,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < _backendActionMaxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
      }
      try {
        return await _acceptRequestOnce(
          trimmedId,
          driverName: driverName,
          vehicleModel: vehicleModel,
          plateNumber: plateNumber,
          driverPhoto: driverPhoto,
          carImage: carImage,
        );
      } catch (e) {
        lastError = e;
        final message = _driverAcceptErrorMessage(e);
        if (_isTaxiRequestGoneError(message) || !_isTransientTaxiApiError(e)) {
          rethrow;
        }
      }
    }
    throw lastError ?? Exception('تعذر قبول الطلب');
  }

  Future<TaxiRequest> _acceptRequestOnce(
    String trimmedId, {
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
    String? driverPhoto,
    String? carImage,
  }) async {
    TaxiRequest? accepted;
    try {
      final token = _trimmedOrNull(ApiClient.instance.sessionToken);
      if (token != null &&
          token.isNotEmpty &&
          TaxiSocketService.instance.isConnected) {
        final result = await TaxiSocketService.instance.sendDriverAction(
          token: token,
          requestId: trimmedId,
          statusKey: 'accepted',
          statusAr: 'مقبول',
          statusEn: 'Accepted',
          driverName: driverName,
          vehicleModel: vehicleModel,
          plateNumber: plateNumber,
          driverPhoto: driverPhoto,
          carImage: carImage,
        );
        final data = result['data'];
        if (data is Map) {
          accepted = TaxiRequest.fromMap(Map<String, dynamic>.from(data));
        }
      }
    } catch (_) {
      accepted = null;
    }
    accepted ??= await TaxiApiService.acceptRequest(
      trimmedId,
      driverName: driverName,
      vehicleModel: vehicleModel,
      plateNumber: plateNumber,
      driverPhoto: driverPhoto,
      carImage: carImage,
    );
    return accepted;
  }


  // ── رفض الطلب ──

  Future<bool> rejectRequest(String requestId) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }

    final previousIncoming = List<TaxiRequest>.from(_incomingRequests);
    final hadInjected = _injectedIncomingRequests.containsKey(trimmedId);
    final injectedAt = _injectedIncomingRequests[trimmedId];

    _error = null;
    _incomingRequests.removeWhere((r) => r.id == trimmedId);
    _injectedIncomingRequests.remove(trimmedId);
    PushNotificationInbox.markDriverDeclined(trimmedId);
    notifyListeners();

    try {
      await TaxiApiService.rejectRequest(trimmedId);
      return true;
    } catch (e) {
      PushNotificationInbox.unmarkDriverDeclined(trimmedId);
      _error = e.toString().replaceFirst('ApiException: ', '');
      _incomingRequests = previousIncoming;
      if (hadInjected && injectedAt != null) {
        _injectedIncomingRequests[trimmedId] = injectedAt;
      }
      notifyListeners();
      return false;
    }
  }

  /// تحويل الرحلة بعد القبول إلى كباتن آخرين (إعادة للـ pool).
  Future<bool> transferRequest(String requestId, {String? reason}) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }

    final previousCurrent = _currentRequest;
    final previousAssigned =
        List<TaxiRequest>.from(_syncedDriverAssignedRequests);
    final removedAssigned = previousAssigned
        .where((r) => r.id == trimmedId)
        .toList(growable: false);

    _error = null;
    if (_currentRequest?.id == trimmedId) {
      _currentRequest = null;
      unawaited(TaxiActiveTripStore.instance.clear());
    }
    _syncedDriverAssignedRequests = _syncedDriverAssignedRequests
        .where((r) => r.id != trimmedId)
        .toList(growable: false);
    _incomingRequests.removeWhere((r) => r.id == trimmedId);
    PushNotificationInbox.markDriverDeclined(trimmedId);
    notifyListeners();

    try {
      await TaxiApiService.transferRequest(trimmedId, reason: reason);
      unawaited(fetchIncomingRequests());
      unawaited(refreshTaxiRequests());
      return true;
    } catch (e) {
      PushNotificationInbox.unmarkDriverDeclined(trimmedId);
      _error = e.toString().replaceFirst('ApiException: ', '');
      _currentRequest = previousCurrent;
      _syncedDriverAssignedRequests = previousAssigned;
      if (previousCurrent != null && previousCurrent.id == trimmedId) {
        unawaited(TaxiActiveTripStore.instance.save(previousCurrent));
      } else if (removedAssigned.isNotEmpty && _currentRequest == null) {
        // أعد الرحلة للقائمة المعيّنة حتى لو لم تكن current
      }
      notifyListeners();
      return false;
    }
  }

  /// إلغاء الرحلة من الكابتن بعد القبول — تُلغى فوراً ويحتاج الزبون طلب جديد.
  Future<bool> driverCancelRequest(String requestId, {required String reason}) async {
    final trimmedId = requestId.trim();
    final trimmedReason = reason.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }
    if (trimmedReason.length < 3) {
      _error = 'يرجى كتابة سبب الإلغاء';
      notifyListeners();
      return false;
    }

    final previousCurrent = _currentRequest;
    final previousAssigned =
        List<TaxiRequest>.from(_syncedDriverAssignedRequests);
    final before = _findTaxiRequest(trimmedId);

    _error = null;
    _applyLocalStatusChange(trimmedId, 'cancelled', 'ملغي');
    if (_currentRequest?.id == trimmedId) {
      _currentRequest = null;
      unawaited(TaxiActiveTripStore.instance.clear());
    }
    _syncedDriverAssignedRequests = _syncedDriverAssignedRequests
        .where((r) => r.id != trimmedId)
        .toList(growable: false);
    _incomingRequests.removeWhere((r) => r.id == trimmedId);
    PushNotificationInbox.markDriverDeclined(trimmedId);
    notifyListeners();

    try {
      await TaxiApiService.driverCancelRequest(trimmedId, reason: trimmedReason);
      unawaited(refreshTaxiRequests());
      unawaited(loadDriverHistory());
      return true;
    } catch (e) {
      PushNotificationInbox.unmarkDriverDeclined(trimmedId);
      _error = e.toString().replaceFirst('ApiException: ', '');
      _currentRequest = previousCurrent;
      _syncedDriverAssignedRequests = previousAssigned;
      if (before != null && previousCurrent?.id == trimmedId) {
        unawaited(TaxiActiveTripStore.instance.save(previousCurrent!));
      }
      notifyListeners();
      return false;
    }
  }

  Map<String, dynamic>? _driverPenaltyStatus;
  Map<String, dynamic>? get driverPenaltyStatus => _driverPenaltyStatus;

  bool get isDriverPenaltyFrozen {
    final status = _driverPenaltyStatus;
    if (status == null) return false;
    if (status['frozen'] == true) return true;
    final until = DateTime.tryParse('${status['freezeUntil'] ?? ''}');
    return until != null && until.isAfter(DateTime.now());
  }

  Future<Map<String, dynamic>?> refreshDriverPenaltyStatus() async {
    try {
      final status = await TaxiApiService.getDriverPenaltyStatus();
      _driverPenaltyStatus = status;
      notifyListeners();
      return status;
    } catch (_) {
      return _driverPenaltyStatus;
    }
  }

  bool _isActiveCustomerTrip(TaxiRequest? request) {
    if (request == null) return false;
    return !request.isCompleted && !request.isCancelled;
  }

  /// يدمج الرد البعيد مع الطلب المحلي حتى لا تُمسَح العناوين/الأجرة عند payload ناقص.
  TaxiRequest _mergeActiveTrip(TaxiRequest? previous, TaxiRequest active) {
    if (previous == null || previous.id != active.id) return active;
    final previousLocationAt = previous.driverLocationUpdatedAt;
    final remoteLocationAt = active.driverLocationUpdatedAt;
    final keepNewerLocalLocation = previous.driverPhone == active.driverPhone &&
        previous.hasDriverLocation &&
        previousLocationAt != null &&
        (remoteLocationAt == null ||
            previousLocationAt.isAfter(remoteLocationAt));
    return active.copyWith(
      driverLat: keepNewerLocalLocation ? previous.driverLat : active.driverLat,
      driverLng: keepNewerLocalLocation ? previous.driverLng : active.driverLng,
      driverLocationUpdatedAt: keepNewerLocalLocation
          ? previousLocationAt
          : remoteLocationAt,
      pickupAddress: active.pickupAddress.trim().isNotEmpty
          ? active.pickupAddress
          : previous.pickupAddress,
      dropoffAddress: active.dropoffAddress.trim().isNotEmpty
          ? active.dropoffAddress
          : previous.dropoffAddress,
      fare: active.fare > 0 ? active.fare : previous.fare,
      fareEconomic:
          active.fareEconomic > 0 ? active.fareEconomic : previous.fareEconomic,
      fareSuper: active.fareSuper > 0 ? active.fareSuper : previous.fareSuper,
      distanceKm:
          active.distanceKm > 0 ? active.distanceKm : previous.distanceKm,
      pickupLat: active.pickupLat != 0 ? active.pickupLat : previous.pickupLat,
      pickupLng: active.pickupLng != 0 ? active.pickupLng : previous.pickupLng,
      dropoffLat:
          active.dropoffLat != 0 ? active.dropoffLat : previous.dropoffLat,
      dropoffLng:
          active.dropoffLng != 0 ? active.dropoffLng : previous.dropoffLng,
      waypoints:
          active.waypoints.isNotEmpty ? active.waypoints : previous.waypoints,
      isRoundTrip: active.isRoundTrip || previous.isRoundTrip,
      waitingMinutes: active.waitingMinutes ?? previous.waitingMinutes,
    );
  }

  Future<void> _applyCustomerActiveRequest({
    required TaxiRequest? previous,
    required TaxiRequest? remote,
  }) async {
    if (_isActiveCustomerTrip(remote)) {
      _currentRequest = _mergeActiveTrip(previous, remote!);
      return;
    }

    // لا يوجد طلب نشط من السيرفر (null أو مكتمل/ملغى).
    // لا نُبقي الرحلة المحلية معلّقة — فشل الشبكة يُعالَج في catch دون استدعاء هذه الدالة.
    final wasInProgress = previous != null && _isActiveCustomerTrip(previous);
    _requestExpired = wasInProgress && (remote?.isCancelled ?? false);
    _currentRequest = null;
    if (wasInProgress) {
      await _refreshPendingRating();
    }
  }

  // ── تحديث الحالة ──

  Future<bool> updateStatus(
    String requestId,
    String statusKey,
  ) async {
    if (_currentRequest == null || _currentRequest!.id != requestId) return false;
    final previous = _currentRequest;
    final next = _currentRequest!.copyWith(statusKey: statusKey);

    // Optimistically update status
    await _applyCustomerActiveRequest(previous: previous, remote: next);
    _error = null;
    notifyListeners();

    try {
      await TaxiApiService.updateStatus(requestId, statusKey);
      return true;
    } catch (e) {
      // Rollback on failure
      await _applyCustomerActiveRequest(previous: next, remote: previous);
      _error = e.toString().replaceFirst('ApiException: ', '');
      notifyListeners();
      return false;
    }
  }

  // ── إلغاء الطلب ──

  Future<bool> cancelRequest(String requestId, {String? reason}) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final updated = await TaxiApiService.cancelRequest(trimmedId, reason: reason);
      if (updated == null || updated.isCancelled) {
        _currentRequest = null;
        unawaited(TaxiActiveTripStore.instance.clear());
        _requests.removeWhere((r) => r.id == trimmedId);
        return true;
      }
      _currentRequest = updated;
      _error = 'لم يتم إلغاء الطلب';
      return false;
    } catch (e) {
      _error = e.toString().replaceFirst('ApiException: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// رفع أجرة الطلب المعلّق (+1000) — «أنا مستعجل».
  Future<bool> bumpHurryFare(String requestId) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final updated = await TaxiApiService.bumpFare(trimmedId);
      _currentRequest = updated;
      final idx = _requests.indexWhere((r) => r.id == trimmedId);
      if (idx >= 0) {
        _requests[idx] = updated;
      }
      unawaited(TaxiActiveTripStore.instance.save(updated));
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('ApiException: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> completeTrip(String requestId) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }
    return updateStatus(trimmedId, 'completed');
  }

  /// الزبون يبدأ عداد الرحلة المفتوحة إذا نسي الكابتن (arrived → picked_up).
  Future<bool> startOpenTripMeter(String requestId) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }
    if (_currentRequest == null || _currentRequest!.id != trimmedId) {
      return false;
    }
    final previous = _currentRequest!;
    final next = previous.copyWith(
      statusKey: 'picked_up',
      meterStartedAt: DateTime.now(),
    );
    await _applyCustomerActiveRequest(previous: previous, remote: next);
    _error = null;
    notifyListeners();

    try {
      await TaxiApiService.updateStatus(trimmedId, 'picked_up');
      unawaited(loadActiveRequest());
      return true;
    } catch (e) {
      await _applyCustomerActiveRequest(previous: next, remote: previous);
      _error = e.toString().replaceFirst('ApiException: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> requestTripCancellation(String requestId, {String? reason}) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final updated = await TaxiApiService.requestTripCancellation(
        trimmedId,
        reason: reason,
      );
      if (updated != null) {
        _currentRequest = updated;
      }
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('ApiException: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateDriverTripLocation({
    required String requestId,
    required double lat,
    required double lng,
  }) async {
    try {
      final updated = await TaxiApiService.updateDriverTripLocation(
        requestId: requestId,
        lat: lat,
        lng: lng,
      );
      if (updated != null && _currentRequest?.id == requestId) {
        final previous = _currentRequest;
        await _applyCustomerActiveRequest(previous: previous, remote: updated);
        notifyListeners();
      }
    } catch (error) {
      debugPrint('TaxiProvider: trip location update failed: $error');
    }
  }

  // ── تحميل الطلب النشط للزبون ──

  bool _activeRequestInFlight = false;

  Future<void> loadActiveRequest() async {
    // منع تداخل الطلبات المتزامنة (polling + realtime + boost timers)
    // — هذا التداخل هو سبب التجمّد والانسحاب المتكرر.
    if (_activeRequestInFlight) return;
    _activeRequestInFlight = true;
    try {
      final previous = _currentRequest;
      final remote = await TaxiApiService.getActiveRequest();
      await _applyCustomerActiveRequest(previous: previous, remote: remote);
      _reschedulePollIfNeeded();
      notifyListeners();
    } catch (e) {
      // بعد إنشاء طلب ناجح، فشل التحديث التالي (429/شبكة) لا يجب أن
      // يظهر كفشل إنشاء الطلب أو يمسح الرحلة المحلية النشطة.
      if (_isActiveCustomerTrip(_currentRequest)) {
        _reschedulePollIfNeeded();
        return;
      }
      _error = e.toString().replaceFirst('ApiException: ', '');
      notifyListeners();
    } finally {
      _activeRequestInFlight = false;
    }
  }

  Future<void> checkPendingRating() => _refreshPendingRating();

  Future<void> _refreshPendingRating() async {
    try {
      final pending = await TaxiApiService.getPendingRatingRequest();
      if (pending != null &&
          pending.driverRating <= 0 &&
          !_dismissedRatingIds.contains(pending.id)) {
        _tripAwaitingRating = pending;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<bool> rateTrip({
    required String requestId,
    required int rating,
    String? comment,
  }) async {
    _error = null;
    try {
      final updated = await TaxiApiService.rateTrip(
        requestId: requestId,
        rating: rating,
        comment: comment,
      );
      _tripAwaitingRating = null;
      _dismissedRatingIds.remove(updated.id);
      _currentRequest = null;
      unawaited(TaxiActiveTripStore.instance.clear());
      final index = _requests.indexWhere((r) => r.id == updated.id);
      if (index >= 0) {
        _requests[index] = updated;
      } else {
        _requests.insert(0, updated);
      }
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> submitComplaint({
    required String requestId,
    required String note,
  }) async {
    _error = null;
    try {
      final updated = await TaxiApiService.submitComplaint(
        requestId: requestId,
        note: note,
      );
      final index = _requests.indexWhere((r) => r.id == updated.id);
      if (index >= 0) {
        _requests[index] = updated;
      } else {
        _requests.insert(0, updated);
      }
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  void clearTripAwaitingRating({String? requestId}) {
    final id = (requestId ?? _tripAwaitingRating?.id)?.trim();
    if (id != null && id.isNotEmpty) {
      _dismissedRatingIds.add(id);
    }
    if (_tripAwaitingRating == null) return;
    _tripAwaitingRating = null;
    notifyListeners();
  }

  // ── تحميل الطلب النشط للسائق ──

  bool _driverActiveRequestInFlight = false;

  Future<void> loadDriverActiveRequest() async {
    if (_driverActiveRequestInFlight) return;
    _driverActiveRequestInFlight = true;
    try {
      // عرض فوري من التخزين المحلي فقط إن لم تكن هناك رحلة ظاهرة بعد.
      if (_currentRequest == null ||
          _currentRequest!.isCompleted ||
          _currentRequest!.isCancelled) {
        await _restoreLocalActiveTrip();
      }
      final request = await TaxiApiService.getDriverActiveRequest();
      // الخادم هو المصدر النهائي — حتى لو كانت هناك رحلة «شبح» محلياً.
      _currentRequest = request;
      if (request != null) {
        await TaxiActiveTripStore.instance.save(request);
      } else {
        await TaxiActiveTripStore.instance.clear();
      }
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    } finally {
      _driverActiveRequestInFlight = false;
    }
  }

  /// استعادة الرحلة النشطة المحفوظة محلياً (تظهر فوراً ثم تُحل مع الخادم).
  Future<void> _restoreLocalActiveTrip() async {
    if (_currentRequest != null && !_currentRequest!.isCompleted && !_currentRequest!.isCancelled) {
      return;
    }
    try {
      final local = await TaxiActiveTripStore.instance.read();
      if (local != null && !local.isCompleted && !local.isCancelled) {
        _currentRequest = local;
        notifyListeners();
      }
    } catch (_) {}
  }

  // ── تحميل تاريخ الطلبات للزبون ──

  Future<void> loadHistory() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final page = await TaxiApiService.getHistory(
        limit: customerHistoryDisplayLimit,
        offset: 0,
      );
      _requests = page.items;
      _customerHistoryHasMore = page.hasMore;
      if (page.stats != null) {
        _customerHistoryStats = page.stats;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// جلب صفحة إضافية من سجل الزبون (بعد أول 10).
  Future<void> loadMoreCustomerHistory() async {
    if (_isLoadingMoreHistory || !_customerHistoryHasMore) return;
    _isLoadingMoreHistory = true;
    notifyListeners();
    try {
      final page = await TaxiApiService.getHistory(
        limit: customerHistoryDisplayLimit,
        offset: customerHistoryRequests.length,
      );
      if (page.items.isEmpty) {
        _customerHistoryHasMore = false;
      } else {
        final existingIds = _requests.map((r) => r.id).toSet();
        final fresh = page.items.where((r) => !existingIds.contains(r.id));
        _requests = [..._requests, ...fresh];
        _customerHistoryHasMore = page.hasMore;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingMoreHistory = false;
      notifyListeners();
    }
  }

  // ── تحميل تاريخ الطلبات للسائق ──

  Future<void> loadDriverHistory() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final history = await TaxiApiService.getDriverHistory();
      _requests = _dedupeTaxiRequestsList(history);
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── جلب السائقين القريبين ──

  Future<void> fetchNearbyDrivers(
    double lat,
    double lng,
    String taxiType,
  ) async {
    try {
      final drivers = await TaxiApiService.getNearbyDrivers(lat, lng, taxiType);
      _nearbyDrivers = drivers;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  // ── Polling للطلبات النشطة ──

  int _pollIntervalSeconds({required bool isDriver}) {
    final config = AppConfigService.instance;
    final socketLive = TaxiSocketService.instance.isConnected;

    if (isDriver) {
      final request = _currentRequest;
      if (request != null && !request.isCompleted && !request.isCancelled) {
        // مع السوكت: الاستطلاع احتياطي أبطأ لحالة الرحلة فقط.
        if (socketLive) return 12.clamp(10, 15);
        return config.activeTripPollIntervalSeconds.clamp(3, 15);
      }
      return config.pollingIntervalSeconds.clamp(5, 30);
    }

    final request = _currentRequest;
    if (request == null) {
      return config.pollingIntervalSeconds.clamp(5, 30);
    }
    if (request.isPending || request.isCancelRequested) {
      // انتظار الكابتن ما زال يحتاج استطلاعاً أسرع نسبياً حتى مع السوكت.
      if (socketLive) return config.pendingPollIntervalSeconds.clamp(4, 10);
      return config.pendingPollIntervalSeconds.clamp(2, 10);
    }
    if (request.hasAssignedDriver) {
      // الموقع يأتي عبر taxi:location — HTTP كل 12ث كاحتياطي فقط.
      if (socketLive) return 12.clamp(10, 15);
      return config.activeTripPollIntervalSeconds.clamp(3, 15);
    }
    return config.pollingIntervalSeconds.clamp(5, 30);
  }

  void _cancelBoostTimers() {
    for (final timer in _boostTimers) {
      timer.cancel();
    }
    _boostTimers.clear();
  }

  void _scheduleNextPoll() {
    if (!_activePollEnabled) return;
    _pollTimer?.cancel();
    final seconds = _pollIntervalSeconds(isDriver: _pollIsDriver);
    _pollTimer = Timer(Duration(seconds: seconds), () async {
      if (!_activePollEnabled) return;
      if (_pollIsDriver) {
        await loadDriverActiveRequest();
      } else {
        await loadActiveRequest();
      }
      if (_activePollEnabled) {
        _scheduleNextPoll();
      }
    });
  }

  void _reschedulePollIfNeeded() {
    if (!_activePollEnabled) return;
    _scheduleNextPoll();
    final requestId = _currentRequest?.id.trim();
    if (!_pollIsDriver && requestId != null && requestId.isNotEmpty) {
      _restartActiveRealtime(
        isDriver: false,
        phone: _pollPhone,
        requestId: requestId,
      );
    }
  }

  /// استطلاع سريع بعد إنشاء الطلب أو أثناء انتظار الكابتن.
  void boostCustomerTripPolling({String? phone}) {
    if (phone != null && phone.trim().isNotEmpty) {
      _pollPhone = phone.trim();
    }
    _cancelBoostTimers();
    unawaited(loadActiveRequest());
    for (final delay in const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
    ]) {
      _boostTimers.add(Timer(delay, () {
        if (!_activePollEnabled || _pollIsDriver) return;
        unawaited(loadActiveRequest());
      }));
    }
    if (!_activePollEnabled) {
      startPolling(phone: _pollPhone);
      return;
    }
    _restartActiveRealtime(
      isDriver: false,
      phone: _pollPhone,
      requestId: _currentRequest?.id,
    );
    _scheduleNextPoll();
  }

  void startPolling({bool isDriver = false, String? phone}) {
    stopActivePolling();
    _activePollEnabled = true;
    _pollIsDriver = isDriver;
    _pollPhone = phone?.trim();
    if (!isDriver) {
      TaxiSocketService.instance.addConnectionListener(_onTaxiSocketConnectionChanged);
    }
    if (isDriver) {
      unawaited(loadDriverActiveRequest());
    } else {
      unawaited(loadActiveRequest());
    }
    _scheduleNextPoll();
    _restartActiveRealtime(
      isDriver: isDriver,
      phone: _pollPhone,
      requestId: isDriver ? null : _currentRequest?.id,
    );
  }

  void _onTaxiSocketConnectionChanged(bool connected) {
    if (!_activePollEnabled || _pollIsDriver) return;
    // عند الاتصال/الانقطاع نعيد جدولة الاستطلاع (سريع بدون سوكت، أبطأ معه).
    _scheduleNextPoll();
  }

  void updateIncomingPollTaxiType(String? taxiType) {
    final next = (taxiType ?? '').trim();
    if (next.isEmpty || next == _incomingPollTaxiType) return;
    _incomingPollTaxiType = next;
  }

  void updateIncomingPollLocation({double? lat, double? lng}) {
    final hadLocation = _incomingPollLat != null && _incomingPollLng != null;
    var changed = false;
    if (lat != null && lat != _incomingPollLat) {
      _incomingPollLat = lat;
      changed = true;
    }
    if (lng != null && lng != _incomingPollLng) {
      _incomingPollLng = lng;
      changed = true;
    }
    if (!changed) return;
    notifyListeners();
    // أول موقع بعد فتح التطبيق: جلب فوري حتى تظهر الطلبات ضمن النطاق بلا انتظار المؤقت.
    if (!hadLocation &&
        _incomingPollingWanted &&
        _incomingPollLat != null &&
        _incomingPollLng != null) {
      unawaited(fetchIncomingRequests());
    }
  }

  List<TaxiRequest> _dedupeTaxiRequestsList(List<TaxiRequest> requests) {
    final byId = <String, TaxiRequest>{};
    for (final request in requests) {
      final id = request.id.trim();
      if (id.isEmpty) continue;
      byId[id] = request;
    }
    return byId.values.toList();
  }

  /// جلب الطلبات الواردة للسائق من الخادم (حسب الموقع والنوع)
  Future<void>? _incomingRead;
  bool _incomingReadAgain = false;

  Future<void> fetchIncomingRequests() async {
    final pending = _incomingRead;
    if (pending != null) {
      _incomingReadAgain = true;
      return pending;
    }
    final load = _drainIncomingReads();
    _incomingRead = load;
    try {
      await load;
    } finally {
      if (identical(_incomingRead, load)) _incomingRead = null;
    }
  }

  Future<void> _drainIncomingReads() async {
    do {
      _incomingReadAgain = false;
      await _fetchIncomingRequestsOnce();
    } while (_incomingReadAgain);
  }

  Future<void> _fetchIncomingRequestsOnce() async {
    try {
      final startedAt = DateTime.now();
      final requests = await TaxiApiService.getIncomingRequests(
        lat: _incomingPollLat,
        lng: _incomingPollLng,
        taxiType: _incomingPollTaxiType,
      );
      // قائمة طُلبت بعد أخذ الطلب وتعيده معلّقاً: عاد متاحاً.
      for (final r in requests) {
        if (!r.isPending) continue;
        final takenAt = _takenIncomingIds[r.id.trim()];
        if (takenAt != null && !takenAt.isAfter(startedAt)) {
          _takenIncomingIds.remove(r.id.trim());
        }
      }
      var next = _dedupeTaxiRequestsList(requests)
          .where((r) => !_isHiddenIncoming(r.id) && !r.isCancelled)
          .toList();

      // دمج الطلبات المحقونة من الإشعارات مؤقتاً (حتى يرد الخادم بحالتها).
      if (_injectedIncomingRequests.isNotEmpty) {
        final now = DateTime.now();
        _injectedIncomingRequests.removeWhere(
          (_, injectedAt) => now.difference(injectedAt) > _injectedGracePeriod,
        );
        final liveIds = next.map((r) => r.id.trim()).toSet();
        final retained = _injectedIncomingRequests.keys
            .where((id) => !liveIds.contains(id) && !_isHiddenIncoming(id))
            .toList();
        if (retained.isNotEmpty) {
          final kept = _incomingRequests
              .where((r) => retained.contains(r.id.trim()))
              .toList();
          if (kept.isNotEmpty) next = [...kept, ...next];
        }
      }

      // أزل إشعارات الطلبات التي اختفت (قبلها كابتن آخر / أُلغي الطلب).
      if (_incomingRequests.isNotEmpty) {
        final liveIds = next.map((r) => r.id.trim()).where((id) => id.isNotEmpty).toSet();
        for (final old in _incomingRequests) {
          final oldId = old.id.trim();
          if (oldId.isNotEmpty && !liveIds.contains(oldId)) {
            PushNotificationInbox.cancelTaxiRequestNotification(oldId);
          }
        }
      }

      next = _dedupeTaxiRequestsList(next);
      next.sort((a, b) {
        if (a.isAdminCustomer == b.isAdminCustomer) return 0;
        return a.isAdminCustomer ? -1 : 1;
      });

      if (!_incomingSnapshotReady) {
        _seenIncomingRequestIds
          ..clear()
          ..addAll(next.map((r) => r.id.trim()).where((id) => id.isNotEmpty));
        _incomingSnapshotReady = true;
        _incomingRequests = next;
        notifyListeners();
        // أول لقطة: اعرض الطلبات المعلقة فوراً حتى لو تأخر «متصل»/FCM.
        if (next.isNotEmpty) {
          onNewIncomingRequests?.call(List<TaxiRequest>.unmodifiable(next));
        }
        return;
      }

      final fresh = next
          .where((r) {
            final id = r.id.trim();
            return id.isNotEmpty && !_seenIncomingRequestIds.contains(id);
          })
          .toList();
      for (final request in next) {
        final id = request.id.trim();
        if (id.isNotEmpty) _seenIncomingRequestIds.add(id);
      }
      // تنظيف المعرّفات القديمة غير الموجودة حالياً لتقليل نمو المجموعة.
      final liveIds = next.map((r) => r.id.trim()).where((id) => id.isNotEmpty).toSet();
      _seenIncomingRequestIds.removeWhere((id) => !liveIds.contains(id));

      _incomingRequests = next;
      notifyListeners();
      if (fresh.isNotEmpty) {
        onNewIncomingRequests?.call(List<TaxiRequest>.unmodifiable(fresh));
      }
    } catch (_) {}
  }

  void startIncomingPolling({
    String? phone,
    double? lat,
    double? lng,
    String? taxiType,
  }) {
    _incomingPollLat = lat;
    _incomingPollLng = lng;
    _incomingPollTaxiType = taxiType ?? 'economic';
    _incomingPollingWanted = true;
    _incomingSnapshotReady = false;
    _seenIncomingRequestIds.clear();
    _incomingBurstUntil = DateTime.now().add(const Duration(seconds: 10));
    _incomingPoolTimer?.cancel();
    TaxiSocketService.instance
        .removeConnectionListener(_onIncomingSocketConnectionChanged);
    TaxiSocketService.instance
        .addConnectionListener(_onIncomingSocketConnectionChanged);
    fetchIncomingRequests();
    _startIncomingRealtime(phone: phone);
    if (!_appInBackground) {
      _restartIncomingPoolTimer();
    }
  }

  void _restartIncomingPoolTimer() {
    _incomingPoolTimer?.cancel();
    if (!_incomingPollingWanted || _appInBackground) return;
    final inBurst = _incomingBurstUntil != null &&
        DateTime.now().isBefore(_incomingBurstUntil!);
    // أول 10 ثوانٍ بعد الفتح: استطلاع سريع (1–2 ثانية) لالتقاط الطلب المعلّق.
    final configured =
        AppConfigService.instance.driverIncomingPollIntervalSeconds.clamp(5, 30);
    final incomingSeconds = inBurst
        ? 2
        : (TaxiSocketService.instance.isConnected
            ? configured.clamp(12, 30)
            : configured.clamp(5, 8));
    _incomingPoolTimer = Timer.periodic(Duration(seconds: incomingSeconds), (_) async {
      await fetchIncomingRequests();
      final burstEnded = _incomingBurstUntil != null &&
          DateTime.now().isAfter(_incomingBurstUntil!);
      if (burstEnded) {
        _incomingBurstUntil = null;
        _restartIncomingPoolTimer();
      }
    });
  }

  void _onIncomingSocketConnectionChanged(bool connected) {
    if (!_incomingPollingWanted || _appInBackground) return;
    if (connected) {
      // بعد إعادة الاتصال: جلب فوري لأي طلب فات أثناء الانقطاع.
      unawaited(fetchIncomingRequests());
    }
    _restartIncomingPoolTimer();
  }

  /// عند إطفاء الشاشة/الخلفية: أوقف استطلاع الطلبات الواردة واعتمد إشعار النظام.
  /// عند العودة: استئناف الاستطلاع + جلب فوري.
  void setAppInBackground(bool inBackground) {
    if (_appInBackground == inBackground) return;
    _appInBackground = inBackground;
    if (inBackground) {
      _incomingPoolTimer?.cancel();
      _incomingPoolTimer = null;
      return;
    }
    if (_incomingPollingWanted) {
      unawaited(fetchIncomingRequests());
      _restartIncomingPoolTimer();
    }
  }

  void stopActivePolling() {
    _activePollEnabled = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _cancelBoostTimers();
    _activeRequestChannel?.unsubscribe();
    _activeRequestChannel = null;
    _activeRealtimeKey = null;
    _lastRealtimeTripFingerprint = null;
    TaxiSocketService.instance
        .removeConnectionListener(_onTaxiSocketConnectionChanged);
  }

  void stopIncomingPolling() {
    _incomingPollingWanted = false;
    _incomingReadAgain = false;
    TaxiSocketService.instance
        .removeConnectionListener(_onIncomingSocketConnectionChanged);
    _incomingPoolTimer?.cancel();
    _incomingPoolTimer = null;
    _incomingRequests = [];
    _injectedIncomingRequests.clear();
    _incomingRequestChannel?.unsubscribe();
    _incomingRequestChannel = null;
  }

  void stopPolling() {
    stopActivePolling();
    stopIncomingPolling();
  }

  // ── Supabase Realtime ──

  void _restartActiveRealtime({
    required bool isDriver,
    String? phone,
    String? requestId,
  }) {
    final trimmedRequestId = requestId?.trim() ?? '';
    final trimmedPhone = phone?.trim() ?? '';
    final byRequest = !isDriver && trimmedRequestId.isNotEmpty;
    final column = byRequest ? 'id' : (isDriver ? 'driver_phone' : 'phone');
    final value = byRequest ? trimmedRequestId : trimmedPhone;
    final key = '$isDriver:$column:$value';
    if (value.isNotEmpty &&
        _activeRealtimeKey == key &&
        _activeRequestChannel != null) {
      return;
    }
    _activeRequestChannel?.unsubscribe();
    _activeRequestChannel = null;
    _activeRealtimeKey = null;
    _lastRealtimeTripFingerprint = null;
    if (value.isEmpty) return;
    _activeRequestChannel = SupabaseService.realtime.subscribeToTable(
      table: 'taxi_requests',
      filterColumn: column,
      filterValue: value,
      event: PostgresChangeEvent.all,
      onData: (row) => _onActiveRequestRealtime(isDriver: isDriver, row: row),
    );
    _activeRealtimeKey = key;
  }

  void _onActiveRequestRealtime({
    required bool isDriver,
    required Map<String, dynamic> row,
  }) {
    if (isDriver) {
      unawaited(loadDriverActiveRequest());
      return;
    }
    final fingerprint = taxiTripNonLocationFingerprint(row);
    final previous = _lastRealtimeTripFingerprint;
    _lastRealtimeTripFingerprint = fingerprint;
    final current = _currentRequest;
    final locationAt = taxiTripLocationTimestamp(row);
    final shownAt = current?.driverLocationUpdatedAt;
    // Cloudflare already delivered this exact location. Other changes and
    // missed or disconnected socket events still refresh from the API.
    if (TaxiSocketService.instance.isConnected &&
        fingerprint != null && fingerprint == previous &&
        current != null && row['id'].toString() == current.id &&
        locationAt != null && shownAt != null &&
        !shownAt.isBefore(locationAt)) {
      return;
    }
    unawaited(loadActiveRequest());
  }

  void _startIncomingRealtime({String? phone}) {
    _incomingRequestChannel?.unsubscribe();
    _incomingRequestChannel = null;

    _incomingRequestChannel =
        SupabaseService.realtime.subscribeToTable(
      table: 'taxi_requests',
      filterColumn: 'status_key',
      filterValue: 'pending',
      event: PostgresChangeEvent.all,
      onData: (_) {
        fetchIncomingRequests();
      },
    );
  }

  void _stopRealtime() {
    _activeRequestChannel?.unsubscribe();
    _activeRequestChannel = null;
    _activeRealtimeKey = null;
    _lastRealtimeTripFingerprint = null;
    _incomingRequestChannel?.unsubscribe();
    _incomingRequestChannel = null;
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void clearExpired() {
    _requestExpired = false;
    notifyListeners();
  }

  void clear() {
    _requests = [];
    _currentRequest = null;
    _tripAwaitingRating = null;
    _nearbyDrivers = [];
    _isOnline = false;
    _readinessStatus = null;
    _requestExpired = false;
    _error = null;
    _favoritePlaces = [];
    _pendingSavedPlace = null;
    _pendingTripReplay = null;
    notifyListeners();
  }

  List<TaxiRequest> _syncedCustomerRequests = [];
  List<TaxiRequest> _syncedPoolRequests = [];
  List<TaxiRequest> _syncedDriverAssignedRequests = [];
  String? _authPhone;
  String? _userRole;

  bool get _isDriverRole => _userRole == 'driver';
  bool get _isCustomerRole => _userRole == 'customer';

  /// يُحدَّث من [AppProvider] عند تغيّر الجلسة/الدور.
  void updateSession({String? authPhone, String? userRole}) {
    final nextPhone = authPhone?.trim();
    final nextRole = userRole?.trim();
    final changed = _authPhone != nextPhone || _userRole != nextRole;
    _authPhone = nextPhone;
    _userRole = nextRole;
    if (changed &&
        _trimmedOrNull(_authPhone) != null &&
        _isDriverRole &&
        SupabaseService.isConfigured) {
      unawaited(refreshDriverTaxiRequests());
    }
  }

  List<TaxiRequest> get syncedCustomerRequests =>
      List<TaxiRequest>.unmodifiable(_syncedCustomerRequests);

  List<TaxiRequest> get visibleTaxiIncomingRequests {
    if (_isDriverRole) {
      return List<TaxiRequest>.unmodifiable(_syncedPoolRequests);
    }
    return List<TaxiRequest>.unmodifiable(
      _syncedCustomerRequests.where(
        (r) => r.statusKey == 'pending' || r.statusKey == 'new',
      ),
    );
  }

  static const _activeTaxiStatusKeys = {
    'accepted',
    'on_way',
    'arrived',
    'picked_up',
    'in_progress',
    'cancel_requested',
    'return_waiting',
    'return_on_way',
    'return_arrived',
  };

  List<TaxiRequest> get visibleTaxiActiveRequests {
    final source =
        _isDriverRole ? _syncedDriverAssignedRequests : _syncedCustomerRequests;
    final merged = <TaxiRequest>[
      ...source,
      if (_isDriverRole &&
          _currentRequest != null &&
          _activeTaxiStatusKeys.contains(_currentRequest!.statusKey))
        _currentRequest!,
    ];
    return List<TaxiRequest>.unmodifiable(_dedupeTaxiByStatusSource(merged.where(
      (r) => _activeTaxiStatusKeys.contains(r.statusKey),
    )));
  }

  List<TaxiRequest> get visibleTaxiCompletedRequests {
    final source =
        _isDriverRole ? _syncedDriverAssignedRequests : _syncedCustomerRequests;
    return List<TaxiRequest>.unmodifiable(_dedupeTaxiByStatusSource(source.where(
      (r) => const {'completed', 'done', 'finished'}.contains(r.statusKey),
    )));
  }

  List<TaxiRequest> get visibleTaxiCancelledRequests {
    final source =
        _isDriverRole ? _syncedDriverAssignedRequests : _syncedCustomerRequests;
    return List<TaxiRequest>.unmodifiable(_dedupeTaxiByStatusSource(source.where(
      (r) => const {
        'cancelled',
        'cancelled_by_driver',
        'cancelled_by_customer',
      }.contains(r.statusKey),
    )));
  }

  List<TaxiRequest> _dedupeTaxiByStatusSource(Iterable<TaxiRequest> requests) {
    final byId = <String, TaxiRequest>{};
    for (final request in requests) {
      final id = request.id.trim();
      if (id.isEmpty) continue;
      byId[id] = request;
    }
    return byId.values.toList();
  }

  Future<void> refreshTaxiRequests() async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null || !SupabaseService.isConfigured) return;
    try {
      if (_isDriverRole) {
        final results = await Future.wait([
          SupabaseService.loadTaxiPool(phone),
          SupabaseService.loadDriverTaxiOrders(phone),
        ]);
        _syncedPoolRequests = _dedupeTaxiByStatusSource(results[0]);
        _syncedDriverAssignedRequests = _dedupeTaxiByStatusSource(results[1]);
      } else if (_isCustomerRole) {
        _syncedCustomerRequests =
            await SupabaseService.loadCustomerTaxiRequests(phone);
      }
      notifyListeners();
    } catch (error) {
      debugPrint('TAXI_REQUESTS_LOAD_ERROR: $error');
    }
  }

  Future<void> refreshDriverTaxiRequests() => refreshTaxiRequests();

  List<RoleBannerData> pollTaxiBanners() => const [];

  Future<void> markTaxiOnWay(String id) =>
      _updateSyncedTaxiStatus(id, 'on_way', 'في الطريق', 'On the way');

  Future<void> markTaxiArrived(String id) =>
      _updateSyncedTaxiStatus(id, 'arrived', 'وصل السائق', 'Driver arrived');

  Future<void> markTaxiPickedUp(String id) =>
      _updateSyncedTaxiStatus(id, 'picked_up', 'تمت الركوب', 'Picked up');

  Future<void> markTaxiReturnWaiting(String id) => _updateSyncedTaxiStatus(
        id,
        'return_waiting',
        'بانتظار العودة',
        'Return waiting',
      );

  Future<void> markTaxiReturnOnWay(String id) => _updateSyncedTaxiStatus(
        id,
        'return_on_way',
        'في طريق العودة',
        'Return on way',
      );

  /// إكمال رحلة الذهاب عند البازار — يحرّر الكابتن ويُنشئ طلب عودة مستقلاً
  /// يُستلم حصرياً بكود الرحلة من أي كابتن بازار.
  Future<bool> completeBazaarOutbound(String id, {int? collectedFare}) async {
    final before = _findTaxiRequest(id);
    final prevKey = before?.statusKey;
    final prevAr = before?.statusAr;
    _applyLocalStatusChange(id, 'completed', 'مكتمل');
    if (_currentRequest?.id == id) {
      _currentRequest = null;
      unawaited(TaxiActiveTripStore.instance.clear());
    }
    notifyListeners();

    try {
      final result =
          await TaxiApiService.completeBazaarOutbound(id, collectedFare: collectedFare);
      unawaited(_refreshAfterOptimisticStatus(id, isFinal: true));
      return result['success'] != false;
    } catch (error) {
      debugPrint('completeBazaarOutbound error: $error');
      if (prevKey != null && prevKey.isNotEmpty) {
        _applyLocalStatusChange(id, prevKey, prevAr ?? '');
        if (_currentRequest == null &&
            before != null &&
            _activeTaxiStatusKeys.contains(prevKey)) {
          _currentRequest = before.copyWith(
            statusKey: prevKey,
            statusAr: prevAr ?? before.statusAr,
          );
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> markTaxiReturnArrived(String id) => _updateSyncedTaxiStatus(
        id,
        'return_arrived',
        'وصل للعودة',
        'Return arrived',
      );

  Future<void> completeTaxiRequest(String id, {int? collectedFare}) =>
      _updateSyncedTaxiStatus(
        id,
        'completed',
        'مكتمل',
        'Completed',
        collectedFare: collectedFare,
      );

  Future<List<TaxiRequest>> fetchBazaarIncomingRequests() async {
    final list = await TaxiApiService.getBazaarIncomingRequests();
    return list;
  }

  Future<TaxiRequest?> getTaxiRequestById(String requestId) =>
      TaxiApiService.getTaxiRequestById(requestId);

  Future<Map<int, int>> getNearbyDriverCounts({
    required double lat,
    required double lng,
    String taxiType = 'economic',
  }) =>
      TaxiApiService.getNearbyDriverCounts(
        lat: lat,
        lng: lng,
        taxiType: taxiType,
      );

  Future<bool> isDesignatedBazaarDriver() =>
      TaxiApiService.isDesignatedBazaarDriver();

  Future<TaxiRequest?> claimBazaarReturnByCode(
    String tripCode, {
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
    String? driverPhoto,
    String? carImage,
  }) async {
    try {
      final request = await TaxiApiService.claimBazaarReturnByCode(
        tripCode,
        driverName: driverName,
        vehicleModel: vehicleModel,
        plateNumber: plateNumber,
        driverPhoto: driverPhoto,
        carImage: carImage,
      );
      _currentRequest = request;
      notifyListeners();
      return request;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> approveTaxiCancellationByDriver(String requestId) =>
      _updateSyncedTaxiStatus(
        requestId,
        'cancelled',
        'ملغي بموافقة السائق',
        'Cancelled by driver',
      );

  Future<void> rejectTaxiCancellationByDriver(String requestId) =>
      _updateSyncedTaxiStatus(requestId, 'accepted', 'مقبول', 'Accepted');

  Future<String?> cancelTaxiRequestByCustomer(String requestId) async {
    TaxiRequest? request;
    for (final r in _syncedCustomerRequests) {
      if (r.id == requestId) {
        request = r;
        break;
      }
    }
    if (request == null) return 'الطلب غير موجود';
    if (request.statusKey == 'completed' || request.statusKey == 'cancelled') {
      return 'لا يمكن إلغاء هذا الطلب';
    }
    if (request.statusKey == 'picked_up') {
      return 'لا يمكن الإلغاء بعد بدء الرحلة';
    }
    await _updateSyncedTaxiStatus(requestId, 'cancelled', 'ملغي', 'Cancelled');
    return null;
  }

  static const Set<String> _finalTaxiStatusKeys = {
    'completed',
    'done',
    'finished',
    'cancelled',
    'cancelled_by_driver',
    'cancelled_by_customer',
  };

  /// مراحل الذهاب والعودة لا تتغير محلياً قبل تأكيد الخادم.
  Future<void> _confirmRoundTripStatus(
    String phone,
    String requestId,
    TaxiRequest before,
    String statusKey,
    String statusAr,
    String statusEn, {
    int? collectedFare,
  }) async {
    if (statusKey == 'completed' && !before.isReturnArrived) {
      throw Exception('أكمل مراحل العودة إلى نقطة الانطلاق أولاً.');
    }
    if (isBackendActionPending(requestId)) {
      throw Exception('جاري تأكيد مرحلة الرحلة…');
    }
    _beginBackendAction(requestId);
    try {
      try {
        await confirmTaxiStatus(
          expectedStatus: statusKey,
          send: () async {
            final socketSent = await _sendStatusViaSocket(
              phone, requestId, statusKey, statusAr, statusEn,
              collectedFare: collectedFare,
            );
            if (!socketSent) {
              await _updateStatusWithRetry(
                phone, requestId, statusKey: statusKey, statusAr: statusAr,
                statusEn: statusEn, collectedFare: collectedFare,
              );
            }
          },
          readStatus: () async =>
              (await TaxiApiService.getTaxiRequestById(requestId))?.statusKey,
        );
      } catch (_) {
        unawaited(refreshTaxiRequests());
        rethrow;
      }
      _applyLocalStatusChange(requestId, statusKey, statusAr);
      final isFinal = _finalTaxiStatusKeys.contains(statusKey);
      if (_currentRequest?.id == requestId) {
        if (isFinal) {
          _currentRequest = null;
          await TaxiActiveTripStore.instance.clear();
        } else {
          await TaxiActiveTripStore.instance.save(_currentRequest!);
        }
      }
      _error = null;
      unawaited(_refreshAfterOptimisticStatus(requestId, isFinal: isFinal));
    } finally {
      _endBackendAction(requestId);
    }
  }

  Future<void> _updateSyncedTaxiStatus(
    String requestId,
    String statusKey,
    String statusAr,
    String statusEn, {
    int? collectedFare,
  }) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) throw Exception('رقم الهاتف غير متوفر');
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) throw Exception('معرّف الطلب غير صالح');

    if (_pendingBackendActionIds.contains(trimmedId)) {
      throw Exception('جاري تأكيد التحديث… الاتصال ضعيف');
    }

    // التحديث التفاؤلي الفوري: الواجهة تتغيّر قبل انتظار الشبكة.
    final before = _findTaxiRequest(trimmedId);
    if (_isDriverRole && before != null && before.isStandardRoundTrip) {
      await _confirmRoundTripStatus(phone, trimmedId, before, statusKey,
          statusAr, statusEn, collectedFare: collectedFare);
      return;
    }
    final prevKey = before?.statusKey;
    final prevAr = before?.statusAr;
    final isFinal = _finalTaxiStatusKeys.contains(statusKey);

    _beginBackendAction(trimmedId);
    _applyLocalStatusChange(trimmedId, statusKey, statusAr);
    if (isFinal && _currentRequest?.id == trimmedId) {
      _currentRequest = null;
      unawaited(TaxiActiveTripStore.instance.clear());
    }
    notifyListeners();

    try {
      await _pushStatusWithRetries(
        phone,
        trimmedId,
        statusKey: statusKey,
        statusAr: statusAr,
        statusEn: statusEn,
        collectedFare: collectedFare,
      );
      _error = null;
      _endBackendAction(trimmedId);
    } catch (e) {
      final transient = _isTransientTaxiApiError(e);
      if (transient) {
        _error = 'جاري تأكيد التحديث… الاتصال ضعيف';
        notifyListeners();
        unawaited(
          _retryStatusInBackground(
            phone,
            trimmedId,
            statusKey: statusKey,
            statusAr: statusAr,
            statusEn: statusEn,
            collectedFare: collectedFare,
            isFinal: isFinal,
            prevKey: prevKey,
            prevAr: prevAr,
            before: before,
          ),
        );
        // لا نرمي — الواجهة تبقى على الحالة الجديدة دون إعادة الزر السابق.
        unawaited(_refreshAfterOptimisticStatus(trimmedId, isFinal: isFinal));
        return;
      }

      // فشل حاسم: غير النهائية تتراجع؛ النهائية تبقى تفاؤلياً.
      if (!isFinal) {
        if (prevKey != null && prevKey.isNotEmpty) {
          _applyLocalStatusChange(trimmedId, prevKey, prevAr ?? '');
          if (_currentRequest == null &&
              before != null &&
              _activeTaxiStatusKeys.contains(prevKey)) {
            _currentRequest = before.copyWith(
              statusKey: prevKey,
              statusAr: prevAr ?? before.statusAr,
            );
          }
        }
      } else {
        debugPrint('taxi status: final optimistic kept after error: $e');
      }
      _error = e.toString().replaceFirst('ApiException: ', '');
      _endBackendAction(trimmedId);
      notifyListeners();
      rethrow;
    }

    // مزامنة القوائم من الخادم في الخلفية — لا تؤخّر زر الكابتن.
    unawaited(_refreshAfterOptimisticStatus(trimmedId, isFinal: isFinal));
  }

  Future<void> _pushStatusWithRetries(
    String phone,
    String requestId, {
    required String statusKey,
    required String statusAr,
    required String statusEn,
    int? collectedFare,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < _backendActionMaxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
      }
      try {
        final socketSent = await _sendStatusViaSocket(
          phone,
          requestId,
          statusKey,
          statusAr,
          statusEn,
          collectedFare: collectedFare,
        );
        if (!socketSent) {
          await _updateStatusWithRetry(
            phone,
            requestId,
            statusKey: statusKey,
            statusAr: statusAr,
            statusEn: statusEn,
            collectedFare: collectedFare,
          );
        }
        return;
      } catch (e) {
        lastError = e;
        if (!_isTransientTaxiApiError(e)) rethrow;
      }
    }
    throw lastError ?? Exception('تعذر تحديث حالة الرحلة');
  }

  Future<void> _retryStatusInBackground(
    String phone,
    String requestId, {
    required String statusKey,
    required String statusAr,
    required String statusEn,
    int? collectedFare,
    required bool isFinal,
    String? prevKey,
    String? prevAr,
    TaxiRequest? before,
  }) async {
    try {
      await _pushStatusWithRetries(
        phone,
        requestId,
        statusKey: statusKey,
        statusAr: statusAr,
        statusEn: statusEn,
        collectedFare: collectedFare,
      );
      _error = null;
      _endBackendAction(requestId);
      unawaited(_refreshAfterOptimisticStatus(requestId, isFinal: isFinal));
      notifyListeners();
    } catch (e) {
      if (_isTransientTaxiApiError(e)) {
        // أبقِ الحالة التفاؤلية — لا تُرجع الزر السابق.
        _error =
            'تعذر تأكيد التحديث بسبب ضعف الاتصال. الحالة محفوظة محلياً — تحقق من الشبكة.';
        _endBackendAction(requestId);
        notifyListeners();
        return;
      }
      if (!isFinal) {
        if (prevKey != null && prevKey.isNotEmpty) {
          _applyLocalStatusChange(requestId, prevKey, prevAr ?? '');
          if (_currentRequest == null &&
              before != null &&
              _activeTaxiStatusKeys.contains(prevKey)) {
            _currentRequest = before.copyWith(
              statusKey: prevKey,
              statusAr: prevAr ?? before.statusAr,
            );
          }
        }
      }
      _error = e.toString().replaceFirst('ApiException: ', '');
      _endBackendAction(requestId);
      notifyListeners();
    }
  }

  Future<void> _refreshAfterOptimisticStatus(
    String requestId, {
    required bool isFinal,
  }) async {
    try {
      await refreshTaxiRequests();
      if (_currentRequest?.id == requestId) {
        if (_isDriverRole) {
          await loadDriverActiveRequest();
        } else if (_isCustomerRole) {
          await loadActiveRequest();
        }
      }
      if (isFinal && _isDriverRole) {
        unawaited(loadDriverHistory());
      }
    } catch (_) {
      // الحالة محفوظة على الخادم — فشل إعادة التحميل لا يُفشل العملية.
    }
  }

  /// إعادة محاولة إرسال تحديث الحالة عبر HTTP (مرة واحدة إضافية) —
  /// يقلّل فشل الإنهاء على الشبكات البطيئة/الـ iPhone.
  Future<void> _updateStatusWithRetry(
    String phone,
    String requestId, {
    required String statusKey,
    required String statusAr,
    required String statusEn,
    int? collectedFare,
  }) async {
    try {
      await SupabaseService.updateTaxiRequestStatus(
        phone,
        requestId,
        statusKey: statusKey,
        statusAr: statusAr,
        statusEn: statusEn,
        collectedFare: collectedFare,
      );
    } catch (firstError) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await SupabaseService.updateTaxiRequestStatus(
        phone,
        requestId,
        statusKey: statusKey,
        statusAr: statusAr,
        statusEn: statusEn,
        collectedFare: collectedFare,
      );
    }
  }

  /// محاولة إرسال تحديث الحالة عبر الـ Socket. يعيد false إن لم يكن السوكيت
  /// متصلاً أو فشل الإرسال — ليتحول المتصل إلى HTTP.
  Future<bool> _sendStatusViaSocket(
    String phone,
    String requestId,
    String statusKey,
    String statusAr,
    String statusEn, {
    int? collectedFare,
  }) async {
    try {
      final token = _trimmedOrNull(ApiClient.instance.sessionToken);
      if (token == null || token.isEmpty) return false;
      await TaxiSocketService.instance.sendDriverAction(
        token: token,
        requestId: requestId,
        statusKey: statusKey,
        statusAr: statusAr,
        statusEn: statusEn,
        collectedFare: collectedFare,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  TaxiRequest? _findTaxiRequest(String requestId) {
    if (_currentRequest?.id == requestId) return _currentRequest;
    for (final r in _syncedDriverAssignedRequests) {
      if (r.id == requestId) return r;
    }
    for (final r in _syncedPoolRequests) {
      if (r.id == requestId) return r;
    }
    for (final r in _syncedCustomerRequests) {
      if (r.id == requestId) return r;
    }
    return null;
  }

  void _applyLocalStatusChange(
    String requestId,
    String statusKey,
    String statusAr,
  ) {
    TaxiRequest? patch(TaxiRequest? r) {
      if (r == null || r.id != requestId) return r;
      return r.copyWith(statusKey: statusKey, statusAr: statusAr);
    }

    final patchedCurrent = patch(_currentRequest);
    if (patchedCurrent != null) _currentRequest = patchedCurrent;

    for (var i = 0; i < _syncedDriverAssignedRequests.length; i++) {
      final p = patch(_syncedDriverAssignedRequests[i]);
      if (p != null) _syncedDriverAssignedRequests[i] = p;
    }
    for (var i = 0; i < _syncedPoolRequests.length; i++) {
      final p = patch(_syncedPoolRequests[i]);
      if (p != null) _syncedPoolRequests[i] = p;
    }
    for (var i = 0; i < _syncedCustomerRequests.length; i++) {
      final p = patch(_syncedCustomerRequests[i]);
      if (p != null) _syncedCustomerRequests[i] = p;
    }
    for (var i = 0; i < _incomingRequests.length; i++) {
      final p = patch(_incomingRequests[i]);
      if (p != null) _incomingRequests[i] = p;
    }
  }

  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  static bool _isSameDay(DateTime a) {
    final now = DateTime.now();
    return a.year == now.year && a.month == now.month && a.day == now.day;
  }

  static bool _isSameWeek(DateTime a) {
    final now = DateTime.now();
    final diff = now.difference(a).inDays;
    return diff >= 0 && diff <= 7 && a.isBefore(now.add(const Duration(days: 1)));
  }

  static bool _isSameMonth(DateTime a) {
    final now = DateTime.now();
    return a.year == now.year && a.month == now.month;
  }

  static bool _isTaxiRequestGoneError(String? error) {
    final text = (error ?? '').toLowerCase();
    return text.contains('not available') ||
        text.contains('request_not_pending') ||
        text.contains('request_cancelled') ||
        text.contains('request_taken') ||
        text.contains('ألغى الزبون') ||
        text.contains('قبله كابتن') ||
        text.contains('أخذه كابتن') ||
        text.contains('لم يعد الطلب');
  }

  static String _driverAcceptErrorMessage(Object error) {
    final raw = error.toString().replaceFirst('ApiException: ', '').trim();
    final lower = raw.toLowerCase();
    if (lower.contains('request_cancelled_by_customer') ||
        (raw.contains('ألغى الزبون') && !raw.contains('أخذه كابتن'))) {
      return 'ألغى الزبون الطلب.';
    }
    if (lower.contains('request_taken_by_other_driver') ||
        raw.contains('قبله كابتن') ||
        raw.contains('أخذه كابتن آخر')) {
      return 'قبله كابتن آخر.';
    }
    if (raw.contains('ألغى الزبون الطلب أو أخذه كابتن آخر')) {
      // توافق مؤقت مع باكند قديم لم يُحدَّث بعد.
      return 'لم يعد الطلب متاحاً (أُلغي أو قبله كابتن آخر).';
    }
    if (_isTaxiRequestGoneError(raw)) {
      return 'لم يعد الطلب متاحاً.';
    }
    return raw;
  }
}
