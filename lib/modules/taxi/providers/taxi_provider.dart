import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgresChangeEvent, RealtimeChannel;

import '../../../services/app_config_service.dart';
import '../../../services/supabase_service.dart';
import '../models/taxi_request.dart';
import '../models/taxi_favorite_place.dart';
import '../models/taxi_saved_place_use.dart';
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
  bool _isOnline = false;
  DriverReadinessStatus? _readinessStatus;
  String? _error;
  Timer? _pollTimer;
  Timer? _incomingPoolTimer;
  List<TaxiFavoritePlace> _favoritePlaces = [];
  TaxiPendingSavedPlace? _pendingSavedPlace;
  TaxiRequest? _pendingTripReplay;
  RealtimeChannel? _activeRequestChannel;
  RealtimeChannel? _incomingRequestChannel;
  double? _incomingPollLat;
  double? _incomingPollLng;
  String? _incomingPollTaxiType;
  bool _requestExpired = false;

  // ── Getters ──

  List<TaxiRequest> get requests => List.unmodifiable(_requests);

  TaxiRequest? get currentRequest => _currentRequest;

  TaxiRequest? get tripAwaitingRating => _tripAwaitingRating;

  List<TaxiRequest> get incomingRequests => List.unmodifiable(_incomingRequests);

  List<TaxiRequest> get activeRequests =>
      _requests.where((r) => !r.isCompleted && !r.isCancelled).toList();

  List<TaxiRequest> get completedRequests =>
      _requests.where((r) => r.isCompleted).toList();

  List<TaxiRequest> get completedTrips => completedRequests;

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

  bool get isOnline => _isOnline;

  DriverReadinessStatus? get readinessStatus => _readinessStatus;

  String? get error => _error;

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

  Future<void> setOnline(bool value) async {
    if (_isOnline == value) return;
    final previous = _isOnline;
    _isOnline = value;
    _error = null;
    notifyListeners();

    try {
      await TaxiApiService.setDriverOnlineStatus(value, manual: true);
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
        await TaxiApiService.cancelRequest(_currentRequest!.id);
      } catch (_) {}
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
      );
      _currentRequest = request;
      _requests.insert(0, request);
      return request;
    } catch (e) {
      _error = e.toString();
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── قبول الطلب ──

  Future<bool> acceptRequest(
    String requestId, {
    String? driverName,
    String? vehicleModel,
    String? plateNumber,
  }) async {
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
      final accepted = await TaxiApiService.acceptRequest(
        trimmedId,
        driverName: driverName,
        vehicleModel: vehicleModel,
        plateNumber: plateNumber,
      );
      _currentRequest = accepted;
      _incomingRequests.removeWhere((r) => r.id == trimmedId);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('ApiException: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── رفض الطلب ──

  Future<bool> rejectRequest(String requestId) async {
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
      await TaxiApiService.rejectRequest(trimmedId);
      _incomingRequests.removeWhere((r) => r.id == trimmedId);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('ApiException: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  bool _isActiveCustomerTrip(TaxiRequest? request) {
    if (request == null) return false;
    return !request.isCompleted && !request.isCancelled;
  }

  /// يدمج الرد البعيد مع الطلب المحلي حتى لا تُمسَح العناوين/الأجرة عند payload ناقص.
  TaxiRequest _mergeActiveTrip(TaxiRequest? previous, TaxiRequest active) {
    if (previous == null || previous.id != active.id) return active;
    return active.copyWith(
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

    // رد فارغ من الاستطلاع — لا تمسح الطلب المحلي النشط (فجوة شبكة لحظية).
    if (remote == null) {
      if (previous != null && _isActiveCustomerTrip(previous)) {
        return;
      }
      _currentRequest = null;
      return;
    }

    // حالة نهائية صريحة (ملغى / مكتمل).
    final wasInProgress = previous != null && _isActiveCustomerTrip(previous);
    _requestExpired = wasInProgress && remote.isCancelled;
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

  Future<bool> completeTrip(String requestId) async {
    final trimmedId = requestId.trim();
    if (trimmedId.isEmpty) {
      _error = 'معرّف الطلب غير صالح';
      notifyListeners();
      return false;
    }
    return updateStatus(trimmedId, 'completed');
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
    } catch (_) {}
  }

  // ── تحميل الطلب النشط للزبون ──

  Future<void> loadActiveRequest() async {
    try {
      final previous = _currentRequest;
      final remote = await TaxiApiService.getActiveRequest();
      await _applyCustomerActiveRequest(previous: previous, remote: remote);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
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

  Future<void> loadDriverActiveRequest() async {
    try {
      final request = await TaxiApiService.getDriverActiveRequest();
      _currentRequest = request;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  // ── تحميل تاريخ الطلبات للزبون ──

  Future<void> loadHistory() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final history = await TaxiApiService.getHistory();
      _requests = history;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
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

  void startPolling({bool isDriver = false, String? phone}) {
    stopPolling();
    // Realtime هو المصدر الأساسي؛ الاستطلاع الاحتياطي من config.
    final interval = AppConfigService.instance.pollingIntervalSeconds;
    _pollTimer = Timer.periodic(Duration(seconds: interval), (_) async {
      if (isDriver) {
        await loadDriverActiveRequest();
      } else {
        await loadActiveRequest();
      }
    });
    if (isDriver) {
      loadDriverActiveRequest();
    } else {
      loadActiveRequest();
    }
    _startRealtime(isDriver: isDriver, phone: phone);
  }

  void updateIncomingPollLocation({double? lat, double? lng}) {
    if (lat != null) _incomingPollLat = lat;
    if (lng != null) _incomingPollLng = lng;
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
  Future<void> fetchIncomingRequests() async {
    try {
      final requests = await TaxiApiService.getIncomingRequests(
        lat: _incomingPollLat,
        lng: _incomingPollLng,
        taxiType: _incomingPollTaxiType,
      );
      _incomingRequests = _dedupeTaxiRequestsList(requests);
      notifyListeners();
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
    _incomingPoolTimer?.cancel();
    fetchIncomingRequests();
    _incomingPoolTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      await fetchIncomingRequests();
    });
    _startIncomingRealtime(phone: phone);
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _incomingPoolTimer?.cancel();
    _incomingPoolTimer = null;
    _incomingRequests = [];
    _stopRealtime();
  }

  // ── Supabase Realtime ──

  void _startRealtime({bool isDriver = false, String? phone}) {
    _activeRequestChannel?.unsubscribe();
    _activeRequestChannel = null;
    if (phone == null || phone.isEmpty) return;
    final table = 'taxi_requests';
    final column = isDriver ? 'driver_phone' : 'phone';
    _activeRequestChannel = SupabaseService.realtime.subscribeToTable(
      table: table,
      filterColumn: column,
      filterValue: phone,
      event: PostgresChangeEvent.update,
      onData: (_) {
        if (isDriver) {
          loadDriverActiveRequest();
        } else {
          loadActiveRequest();
        }
      },
    );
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
    _incomingRequestChannel?.unsubscribe();
    _incomingRequestChannel = null;
  }

  @override
  void dispose() {
    stopPolling();
    _stopRealtime();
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
}
