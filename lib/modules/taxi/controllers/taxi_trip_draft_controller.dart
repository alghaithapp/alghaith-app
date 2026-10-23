import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/taxi_request.dart';
import '../models/taxi_trip_draft_step.dart';
import '../models/taxi_trip_stop_draft.dart';
import '../services/taxi_api_service.dart';
import '../services/taxi_place_search_service.dart';
import '../services/taxi_places_service.dart';
import '../utils/taxi_distance_calculator.dart';
import '../utils/taxi_fare_calculator.dart';
import '../utils/taxi_round_trip_wait_options.dart';
import '../utils/taxi_stop_wait_options.dart';
import '../utils/taxi_type_availability.dart';

/// نتيجة تطبيق اقتراح — للشاشة لتنفيذ حركة الخريطة.
class TaxiSuggestionApplyResult {
  final LatLng? animateTo;
  final bool fetchRoute;
  final bool refreshStopsRoute;
  final bool unfocusKeyboard;

  const TaxiSuggestionApplyResult({
    this.animateTo,
    this.fetchRoute = false,
    this.refreshStopsRoute = false,
    this.unfocusKeyboard = true,
  });
}

/// حالة مسودة طلب التكسي — مصدر حقيقة واحد للمنطق.
class TaxiTripDraftController extends ChangeNotifier {
  TaxiTripDraftController() {
    pickupController.addListener(_onPickupTextChanged);
    dropoffController.addListener(_onDropoffTextChanged);
  }

  final pickupController = TextEditingController();
  final dropoffController = TextEditingController();

  /// آخر نص مطابق للإحداثيات الحالية لكل حقل — لتحديد التعديل اليدوي
  /// الذي يجب أن يمسح الإحداثيات/المسافة (بدل عرض مسافة قديمة مضللة).
  String? _appliedPickupText;
  String? _appliedDropoffText;

  LatLng? pickupCoord;
  LatLng? dropoffCoord;
  List<LatLng>? routePoints;
  int? routeDurationSeconds;
  List<TaxiDrivingRoute> routeAlternatives = [];
  int selectedRouteIndex = 0;

  double distanceKm = 0;
  int fareTuktuk = 0;
  int fareWazz = 0;
  int fareEconomic = 0;
  int fareSevenSeater = 0;
  int fareStarx11 = 0;
  int _fareEstimateToken = 0;

  TaxiType selectedTaxiType = TaxiType.economic;
  bool showCarSelection = false;
  bool isRoundTrip = false;
  /// وضع "رحلة مفتوحة" (عداد): بدون وجهة — الأجرة بالمسافة + الوقت.
  bool isOpenTrip = false;

  /// حد أدنى لأجرة الرحلة المفتوحة (بادئة العداد).
  static const int openTripBaseFare = 2000;

  bool isSearching = false;
  List<TaxiPlaceSuggestion> suggestions = [];
  bool isPickupField = false;
  bool isSettingPickupByTap = true;

  final List<TaxiTripStopDraft> stops = [];
  int? editingStopIndex;
  /// مدة التوقف عند نقطة التوقف بالدقائق (15 / 30 / 60…).
  int? stopWaitMinutes;
  /// مدة انتظار الزبون في الوجهة (ذهاب وعودة): 10 / 20 / 30 / 40 د.
  int? roundTripWaitMinutes;

  Timer? _searchDebounce;
  int _searchGeneration = 0;
  /// يمنع تشغيل البحث عند تعيين النص برمجياً (خريطة / اقتراح / GPS).
  bool _ignoreTextEvents = false;
  bool _isCalculatingFares = false;

  bool get isCalculatingFares => _isCalculatingFares;

  bool get hasBothLocations => isOpenTrip
      ? pickupCoord != null
      : pickupController.text.trim().isNotEmpty &&
          dropoffController.text.trim().isNotEmpty;

  bool get hasTripDraft =>
      pickupController.text.trim().isNotEmpty ||
      dropoffController.text.trim().isNotEmpty ||
      pickupCoord != null ||
      dropoffCoord != null ||
      showCarSelection ||
      stops.isNotEmpty ||
      isRoundTrip ||
      isOpenTrip ||
      stopWaitMinutes != null ||
      roundTripWaitMinutes != null ||
      (routePoints != null && routePoints!.isNotEmpty) ||
      suggestions.isNotEmpty;

  TaxiTripDraftStep get step {
    if (showCarSelection) return TaxiTripDraftStep.selectingVehicle;
    if (hasBothLocations) return TaxiTripDraftStep.reviewingRoute;
    if (hasTripDraft) return TaxiTripDraftStep.editingLocations;
    return TaxiTripDraftStep.idle;
  }

  int get tripDurationSeconds {
    final routeDuration = routeDurationSeconds;
    if (routeDuration != null && routeDuration > 0) return routeDuration;
    if (distanceKm > 0) {
      return TaxiDistanceCalculator.estimateDrivingDurationSeconds(distanceKm);
    }
    return 60;
  }

  String get tripEtaLabel =>
      'وقت الوصول: ${TaxiDistanceCalculator.formatDrivingDurationAr(tripDurationSeconds)}';

  bool get isEconomicOnlyTrip =>
      TaxiFareCalculator.isEconomicOnlyDistance(displayedDistanceKm);

  /// المسافة المعروضة للزبون: ذهاب وعودة = ضعف مسار الذهاب.
  double get displayedDistanceKm => TaxiDistanceCalculator.billedDistanceKm(
        distanceKm,
        isRoundTrip: isRoundTrip,
      );

  /// رسوم الانتظار حسب مدة التوقف المختارة.
  int get stopFee =>
      TaxiStopWaitOptions.feeForMinutes(stopWaitMinutes, distanceKm: distanceKm);

  /// رسوم انتظار الزبون في رحلة ذهاب وعودة.
  int get roundTripWaitFee =>
      TaxiRoundTripWaitOptions.feeForMinutes(roundTripWaitMinutes);

  int get extraWaitFee => isRoundTrip ? roundTripWaitFee : stopFee;

  int get selectedFare {
    if (isOpenTrip) return openTripBaseFare;
    switch (selectedTaxiType) {
      case TaxiType.tuktuk:
        return fareTuktuk;
      case TaxiType.wazz:
        return fareWazz;
      case TaxiType.economic:
        return fareEconomic;
      case TaxiType.sevenSeater:
        return fareSevenSeater;
      case TaxiType.starx11:
        return fareStarx11;
    }
  }

  void setPickupFieldActive({int? stopIndex}) {
    editingStopIndex = stopIndex;
    isPickupField = stopIndex == null ? isPickupField : false;
    notifyListeners();
  }

  void focusPickupSearch() {
    editingStopIndex = null;
    isPickupField = true;
    isSettingPickupByTap = true;
    notifyListeners();
  }

  void focusDropoffSearch() {
    editingStopIndex = null;
    isPickupField = false;
    isSettingPickupByTap = false;
    notifyListeners();
  }

  void focusStopSearch(int index) {
    editingStopIndex = index;
    isPickupField = false;
    notifyListeners();
  }

  void reset() {
    _cancelSuggestionSearch();
    _ignoreTextEvents = true;
    pickupController.clear();
    dropoffController.clear();
    _ignoreTextEvents = false;
    _appliedPickupText = null;
    _appliedDropoffText = null;
    for (final stop in stops) {
      stop.dispose();
    }
    stops.clear();
    editingStopIndex = null;
    pickupCoord = null;
    dropoffCoord = null;
    routePoints = null;
    routeDurationSeconds = null;
    routeAlternatives = [];
    selectedRouteIndex = 0;
    showCarSelection = false;
    distanceKm = 0;
    fareTuktuk = 0;
    fareWazz = 0;
    fareEconomic = 0;
    fareSevenSeater = 0;
    fareStarx11 = 0;
    selectedTaxiType = TaxiType.economic;
    isRoundTrip = false;
    isOpenTrip = false;
    stopWaitMinutes = null;
    roundTripWaitMinutes = null;
    isPickupField = false;
    isSettingPickupByTap = true;
    notifyListeners();
  }

  void dismissCarSelection() {
    showCarSelection = false;
    notifyListeners();
  }

  void setSelectedTaxiType(TaxiType type) {
    if (!TaxiTypeAvailability.isCustomerSelectable(type)) {
      selectedTaxiType = TaxiType.economic;
    } else if (type == TaxiType.tuktuk || type == TaxiType.wazz) {
      selectedTaxiType = TaxiType.economic;
    } else if (isEconomicOnlyTrip &&
        !TaxiFareCalculator.isAllowedOnLongDistance(type)) {
      selectedTaxiType = TaxiType.economic;
    } else {
      selectedTaxiType = type;
    }
    notifyListeners();
  }

  void setRoundTrip(bool value) {
    isRoundTrip = value;
    if (value) {
      roundTripWaitMinutes =
          TaxiRoundTripWaitOptions.optionForMinutes(roundTripWaitMinutes)
                  ?.minutes ??
              TaxiRoundTripWaitOptions.defaultMinutes;
    } else {
      roundTripWaitMinutes = null;
    }
    notifyListeners();
    unawaited(calculateFares());
  }

  void setRoundTripWaitMinutes(int? minutes) {
    final next =
        TaxiRoundTripWaitOptions.optionForMinutes(minutes)?.minutes;
    if (roundTripWaitMinutes == next) return;
    roundTripWaitMinutes = next;
    notifyListeners();
    unawaited(calculateFares());
  }

  void setStopWaitMinutes(int? minutes) {
    final next = TaxiStopWaitOptions.optionForMinutes(minutes)?.minutes;
    if (stopWaitMinutes == next) return;
    stopWaitMinutes = next;
    notifyListeners();
    unawaited(calculateFares());
  }

  /// تفعيل/إيقاف وضع الرحلة المفتوحة (عداد).
  void setOpenTrip(bool value) {
    if (isOpenTrip == value) return;
    isOpenTrip = value;
    isRoundTrip = false;
    if (value) {
      // إلغاء الوجهة والمسار والتوقفات — الرحلة المفتوحة لا تحتاجها.
      _cancelSuggestionSearch();
      _ignoreTextEvents = true;
      dropoffController.clear();
      _ignoreTextEvents = false;
      dropoffCoord = null;
      for (final stop in stops) {
        stop.dispose();
      }
      stops.clear();
      editingStopIndex = null;
      stopWaitMinutes = null;
      _clearRouteState();
      selectedTaxiType = TaxiType.economic;
      fareEconomic = openTripBaseFare;
      fareTuktuk = 0;
      fareWazz = 0;
      fareSevenSeater = 0;
      fareStarx11 = 0;
      showCarSelection = false;
    } else {
      if (pickupCoord != null && dropoffCoord != null) {
        unawaited(calculateFares());
      }
    }
    notifyListeners();
  }

  void setSettingPickupByTap(bool value) {
    isSettingPickupByTap = value;
    notifyListeners();
  }

  void sync() => notifyListeners();

  void hideCarSelectionForActiveTrip() {
    if (showCarSelection) {
      showCarSelection = false;
      notifyListeners();
    }
  }

  void _onPickupTextChanged() => _onLocationTextChanged(isPickup: true);
  void _onDropoffTextChanged() => _onLocationTextChanged(isPickup: false);

  /// تعيين عنوان دون إظهار قائمة المقترحات (خريطة / GPS / أماكن محفوظة).
  void setAddressSilently({
    required bool isPickup,
    required String address,
  }) {
    _cancelSuggestionSearch();
    _ignoreTextEvents = true;
    final controller = isPickup ? pickupController : dropoffController;
    controller.value = TextEditingValue(
      text: address,
      selection: TextSelection.collapsed(offset: address.length),
    );
    _ignoreTextEvents = false;
    if (isPickup) {
      _appliedPickupText = address;
    } else {
      _appliedDropoffText = address;
    }
  }

  void _cancelSuggestionSearch() {
    _searchDebounce?.cancel();
    _searchGeneration++;
    suggestions = [];
    isSearching = false;
  }

  void _onLocationTextChanged({required bool isPickup}) {
    if (_ignoreTextEvents) return;

    final controller = isPickup ? pickupController : dropoffController;
    final query = controller.text.trim();
    isPickupField = isPickup;
    _searchDebounce?.cancel();

    // التعديل اليدوي: إن تغيّر النص عن النص المطابق للإحداثيات الحالية،
    // نمسح إحداثيات ذلك الحقل والمسار حتى لا تُعرض مسافة قديمة مضللة.
    final appliedText = isPickup ? _appliedPickupText : _appliedDropoffText;
    if (query.isNotEmpty &&
        appliedText != null &&
        appliedText.isNotEmpty &&
        appliedText != query) {
      if (isPickup) {
        if (pickupCoord != null) {
          pickupCoord = null;
          _clearRouteState();
        }
      } else {
        if (dropoffCoord != null) {
          dropoffCoord = null;
          _clearRouteState();
        }
      }
      notifyListeners();
    }

    if (query.isEmpty) {
      var changed = suggestions.isNotEmpty;
      if (suggestions.isNotEmpty) {
        suggestions = [];
      }
      if (isPickup) {
        if (pickupCoord != null ||
            routePoints != null ||
            routeAlternatives.isNotEmpty ||
            routeDurationSeconds != null ||
            showCarSelection) {
          pickupCoord = null;
          _clearRouteState();
          changed = true;
        }
      } else {
        if (dropoffCoord != null ||
            routePoints != null ||
            routeAlternatives.isNotEmpty ||
            routeDurationSeconds != null ||
            showCarSelection) {
          dropoffCoord = null;
          _clearRouteState();
          changed = true;
        }
      }
      if (changed) notifyListeners();
      return;
    }

    // الكتابة فقط → مقترحات المناطق المسجّلة + نتائج البحث
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(fetchSuggestions(query));
    });
  }

  void _clearRouteState() {
    routePoints = null;
    routeDurationSeconds = null;
    routeAlternatives = [];
    selectedRouteIndex = 0;
    distanceKm = 0;
    fareTuktuk = 0;
    fareWazz = 0;
    fareEconomic = 0;
    fareSevenSeater = 0;
    showCarSelection = false;
  }

  /// مسح حقل الوجهة بالكامل (نص + إحداثيات + مسار الخريطة).
  void clearDropoffField() {
    _cancelSuggestionSearch();
    _ignoreTextEvents = true;
    dropoffController.clear();
    _ignoreTextEvents = false;
    dropoffCoord = null;
    _appliedDropoffText = null;
    _clearRouteState();
    notifyListeners();
  }

  /// مسح حقل الانطلاق بالكامل (نص + إحداثيات + مسار الخريطة).
  void clearPickupField() {
    _cancelSuggestionSearch();
    _ignoreTextEvents = true;
    pickupController.clear();
    _ignoreTextEvents = false;
    pickupCoord = null;
    _appliedPickupText = null;
    _clearRouteState();
    notifyListeners();
  }

  Future<void> fetchSuggestions(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _cancelSuggestionSearch();
      notifyListeners();
      return;
    }

    final generation = ++_searchGeneration;
    isSearching = true;
    notifyListeners();

    // نقطة المرجع للمسافة: من الانطلاق عند اختيار الوجهة، وإلا موقع الانطلاق الحالي.
    final bias = pickupCoord;
    final results = await TaxiPlaceSearchService.search(
      query: trimmed,
      bias: bias,
    );

    if (generation != _searchGeneration) return;
    isSearching = false;
    suggestions = results;
    notifyListeners();
  }

  void clearSuggestions() {
    _cancelSuggestionSearch();
    notifyListeners();
  }

  Future<TaxiSuggestionApplyResult> applySuggestion(
    TaxiPlaceSuggestion suggestion,
  ) async {
    final stopIndex = editingStopIndex;
    final applyingPickup = isPickupField;

    final resolved = await TaxiPlaceSearchService.resolve(suggestion);
    final coord = resolved.coord;
    final address = resolved.address;

    showCarSelection = false;
    _cancelSuggestionSearch();
    editingStopIndex = null;

    if (stopIndex != null) {
      _ignoreTextEvents = true;
      stops[stopIndex].controller.value = TextEditingValue(
        text: address,
        selection: TextSelection.collapsed(offset: address.length),
      );
      _ignoreTextEvents = false;
      stops[stopIndex].coord = coord;
      notifyListeners();
      await refreshRouteWithStops();
      return const TaxiSuggestionApplyResult(refreshStopsRoute: true);
    }

    if (applyingPickup) {
      setAddressSilently(isPickup: true, address: address);
      pickupCoord = coord;
      dropoffCoord = null;
      routePoints = null;
      routeDurationSeconds = null;
      notifyListeners();
      return TaxiSuggestionApplyResult(animateTo: coord);
    }

    setAddressSilently(isPickup: false, address: address);
    dropoffCoord = coord;
    notifyListeners();

    final pickup = pickupCoord;
    if (pickup != null && coord != null) {
      await fetchRoute(pickup, coord);
      return TaxiSuggestionApplyResult(fetchRoute: true);
    }
    return TaxiSuggestionApplyResult(animateTo: coord);
  }

  void addStopField() {
    if (stops.length >= 3) return; // الحد الأقصى 3 توقفات (كما في الخادم)
    final index = stops.length;
    final stop = TaxiTripStopDraft();
    stops.add(stop);
    // الكتابة في حقل التوقف → اقتراحات فورية (نفس سلوك الانطلاق/الوصول)
    stop.controller.addListener(() => _onStopTextChanged(index));
    notifyListeners();
  }

  void _onStopTextChanged(int index) {
    if (index < 0 || index >= stops.length) return;
    if (_ignoreTextEvents) return;
    editingStopIndex = index;
    isPickupField = false;
    final text = stops[index].controller.text.trim();
    if (text.isEmpty) {
      _cancelSuggestionSearch();
      return;
    }
    unawaited(fetchSuggestions(text));
    notifyListeners();
  }

  void removeStopField(int index) {
    if (index < 0 || index >= stops.length) return;
    stops[index].dispose();
    stops.removeAt(index);
    if (editingStopIndex == index) editingStopIndex = null;
    notifyListeners();
    unawaited(refreshRouteWithStops());
  }

  /// هل يوجد توقف واحد على الأقل بإحداثيات وعنوان؟
  bool get hasConfiguredStops => buildWaypoints().isNotEmpty;

  /// اكتملت مرحلة التوقفات وجاهزون لتحديد الوصول.
  bool get isStopPhaseComplete =>
      hasConfiguredStops &&
      TaxiStopWaitOptions.optionForMinutes(stopWaitMinutes) != null;

  int get firstIncompleteStopIndex {
    for (var i = 0; i < stops.length; i++) {
      if (stops[i].coord == null ||
          stops[i].controller.text.trim().isEmpty) {
        return i;
      }
    }
    return stops.isEmpty ? 0 : stops.length - 1;
  }

  List<TaxiWaypoint> buildWaypoints() {
    final result = <TaxiWaypoint>[];
    for (final stop in stops) {
      final coord = stop.coord;
      final address = stop.controller.text.trim();
      if (coord != null && address.isNotEmpty) {
        result.add(TaxiWaypoint(
          address: address,
          lat: coord.latitude,
          lng: coord.longitude,
        ));
      }
    }
    return result;
  }

  Future<void> fetchRoute(LatLng from, LatLng to) async {
    final alternatives =
        await TaxiPlacesService.fetchDrivingRouteAlternatives(from, to);
    final primary =
        alternatives.isNotEmpty ? alternatives[0] : const TaxiDrivingRoute();
    final altList =
        alternatives.length > 1 ? [alternatives[1]] : <TaxiDrivingRoute>[];

    final routeDistanceKm = primary.distanceKm;
    routePoints = primary.points.length >= 2 ? primary.points : null;
    routeDurationSeconds = primary.durationSeconds;
    routeAlternatives = altList;
    selectedRouteIndex = 0;
    if (routeDistanceKm != null && routeDistanceKm > 0) {
      distanceKm = routeDistanceKm;
    }
    ensureDistanceReady();
    notifyListeners();
    unawaited(calculateFares());
  }

  Future<void> refreshRouteWithStops() async {
    final pickup = pickupCoord;
    final dropoff = dropoffCoord;
    if (pickup == null || dropoff == null) return;

    final stopCoords =
        stops.map((s) => s.coord).whereType<LatLng>().toList();
    if (stopCoords.isEmpty) {
      await fetchRoute(pickup, dropoff);
      return;
    }

    // جلب المسار عبر التوقفات (قطعة لكل مقطع) ودمجه — المسار يمر بالتوقف
    // ويُعرض على الخريطة، والمسافة تُحسب بالمسار الفعلي.
    final chain = <LatLng>[pickup, ...stopCoords, dropoff];
    final allPoints = <LatLng>[];
    var totalKm = 0.0;
    var totalSeconds = 0;
    for (var i = 0; i < chain.length - 1; i++) {
      final legs = await TaxiPlacesService.fetchDrivingRouteAlternatives(
        chain[i],
        chain[i + 1],
      );
      final leg = legs.isNotEmpty ? legs.first : const TaxiDrivingRoute();
      if (leg.points.length >= 2) {
        allPoints.addAll(leg.points);
      } else {
        totalKm += TaxiDistanceCalculator.calculateDistance(
          chain[i].latitude,
          chain[i].longitude,
          chain[i + 1].latitude,
          chain[i + 1].longitude,
        );
      }
      totalKm += leg.distanceKm ?? 0;
      totalSeconds += leg.durationSeconds ?? 0;
    }

    if (allPoints.length >= 2) routePoints = allPoints;
    distanceKm = totalKm;
    routeDurationSeconds = totalSeconds > 0 ? totalSeconds : null;
    notifyListeners();
    unawaited(calculateFares());
  }

  void selectRouteAlternative(int index) {
    final routes = [
      if (routePoints != null)
        TaxiDrivingRoute(
          points: routePoints!,
          durationSeconds: routeDurationSeconds,
          distanceMeters: distanceKm * 1000,
        ),
      ...routeAlternatives,
    ];
    if (index < 0 || index >= routes.length) return;

    final selected = routes[index];
    final routeDistanceKm = selected.distanceKm;
    selectedRouteIndex = index;
    routePoints =
        selected.points.length >= 2 ? selected.points : routePoints;
    routeDurationSeconds =
        selected.durationSeconds ?? routeDurationSeconds;
    if (routeDistanceKm != null && routeDistanceKm > 0) {
      distanceKm = routeDistanceKm;
    }
    notifyListeners();
    unawaited(calculateFares());
  }

  double straightLineDistanceKm() {
    final pickup = pickupCoord;
    final dropoff = dropoffCoord;
    if (pickup == null || dropoff == null) return 0;

    final chain = <LatLng>[pickup];
    for (final stop in stops) {
      final coord = stop.coord;
      if (coord != null) chain.add(coord);
    }
    chain.add(dropoff);

    var total = 0.0;
    for (var i = 0; i < chain.length - 1; i++) {
      total += TaxiDistanceCalculator.calculateDistance(
        chain[i].latitude,
        chain[i].longitude,
        chain[i + 1].latitude,
        chain[i + 1].longitude,
      );
    }
    return total;
  }

  void ensureDistanceReady() {
    if (distanceKm > 0) return;
    final fallback = straightLineDistanceKm();
    if (fallback > 0) distanceKm = fallback;
  }

  Future<void> calculateFares() async {
    _isCalculatingFares = true;
    notifyListeners();
    ensureDistanceReady();
    final distance = distanceKm;
    if (!TaxiDistanceCalculator.isValidTripDistance(distance)) {
      _isCalculatingFares = false;
      notifyListeners();
      return;
    }

    if (isEconomicOnlyTrip &&
        !TaxiFareCalculator.isAllowedOnLongDistance(selectedTaxiType)) {
      selectedTaxiType = TaxiType.economic;
    }

    final roundTrip = isRoundTrip;
    final token = ++_fareEstimateToken;
    final waitFee = extraWaitFee;
    final pickup = pickupCoord;
    final dropoff = dropoffCoord;

    // المصدر الوحيد للأجرة: الباكند — لا حساب محلي يسبق الاستجابة.
    if (token != _fareEstimateToken) return;
    fareTuktuk = 0;
    fareWazz = 0;
    fareEconomic = 0;
    fareSevenSeater = 0;
    fareStarx11 = 0;
    notifyListeners();

    try {
      final fares = await TaxiApiService.estimateFares(
        distanceKm: distance,
        isRoundTrip: roundTrip,
        pickupAddress: pickupController.text,
        dropoffAddress: dropoffController.text,
        pickupLat: pickup?.latitude,
        pickupLng: pickup?.longitude,
        dropoffLat: dropoff?.latitude,
        dropoffLng: dropoff?.longitude,
      );
      if (token != _fareEstimateToken || fares.isEmpty) return;
      if (fares.containsKey('economic')) {
        fareEconomic = (fares['economic'] ?? 0) + waitFee;
      }
      if (fares.containsKey('starx11')) {
        fareStarx11 = (fares['starx11'] ?? 0) + waitFee;
      } else if (fares.containsKey('economic')) {
        fareStarx11 = (fares['economic'] ?? 0) + waitFee;
      }
      if (fares.containsKey('seven_seater')) {
        fareSevenSeater = (fares['seven_seater'] ?? 0) + waitFee;
      }
      notifyListeners();
    } catch (error) {
      // بدون تسعير محلي بديل — تبقى الأجرة 0 حتى إعادة المحاولة.
      // نسجّل السبب الحقيقي (401/شبكة/سيرفر) بدل إخفائه خلف رسالة عامة.
      debugPrint('estimateFares failed: $error');
    } finally {
      if (token == _fareEstimateToken) {
        _isCalculatingFares = false;
        notifyListeners();
      }
    }
  }

  Future<String?> prepareVehicleSelection() async {
    if (pickupController.text.trim().isEmpty) {
      return 'يرجى تحديد نقطة الانطلاق أولاً.';
    }
    final pickup = pickupCoord;
    if (pickup == null) {
      return 'يرجى تحديد نقطة الانطلاق على الخريطة.';
    }
    if (!isOpenTrip) {
      if (dropoffController.text.trim().isEmpty) {
        return 'يرجى تحديد الوجهة أولاً.';
      }
      final dropoff = dropoffCoord;
      if (dropoff == null) {
        return 'يرجى تحديد موقع الوصول على الخريطة.';
      }
      if (stops.isNotEmpty && buildWaypoints().isEmpty) {
        return 'حدد موقع نقطة التوقف على الخريطة.';
      }
      if (TaxiStopWaitOptions.optionForMinutes(stopWaitMinutes) != null &&
          buildWaypoints().isEmpty) {
        return 'حدد موقع نقطة التوقف على الخريطة.';
      }
      if (buildWaypoints().isNotEmpty &&
          TaxiStopWaitOptions.optionForMinutes(stopWaitMinutes) == null) {
        return 'اختر مدة التوقف عند نقطة التوقف.';
      }
      if (routePoints == null || routePoints!.length < 2) {
        await fetchRoute(pickup, dropoff);
      }
      ensureDistanceReady();
      if (!TaxiDistanceCalculator.isValidTripDistance(distanceKm)) {
        return TaxiDistanceCalculator.tooShortDistanceMessage(
          distanceKm: distanceKm,
        );
      }
    }
    if (isOpenTrip) {
      selectedTaxiType = TaxiType.economic;
      fareEconomic = openTripBaseFare;
    } else {
      if (selectedTaxiType == TaxiType.tuktuk ||
          selectedTaxiType == TaxiType.wazz ||
          !TaxiTypeAvailability.isCustomerSelectable(selectedTaxiType)) {
        selectedTaxiType = TaxiType.economic;
      }
      await calculateFares();
    }
    if (selectedFare <= 0) {
      return 'تعذّر حساب الأجرة. حاول مجدداً.';
    }
    showCarSelection = true;
    notifyListeners();
    return null;
  }

  String? validateConfirmRequest() {
    final pickup = pickupCoord;
    if (pickup == null) {
      return 'يرجى تحديد نقطة الانطلاق على الخريطة.';
    }
    if (isOpenTrip) {
      if (selectedFare <= 0) {
        return 'تعذّر تأكيد الأجرة. أعد حساب الرحلة.';
      }
      return null;
    }
    final dropoff = dropoffCoord;
    if (dropoff == null) {
      return 'يرجى تحديد موقعي الانطلاق والوصول على الخريطة.';
    }
    ensureDistanceReady();
    if (isEconomicOnlyTrip &&
        !TaxiFareCalculator.isAllowedOnLongDistance(selectedTaxiType)) {
      selectedTaxiType = TaxiType.economic;
    }
    if (!TaxiDistanceCalculator.isValidTripDistance(distanceKm) ||
        selectedFare <= 0) {
      if (!TaxiDistanceCalculator.isValidTripDistance(distanceKm)) {
        return TaxiDistanceCalculator.tooShortDistanceMessage(
          distanceKm: distanceKm,
        );
      }
      return 'تعذّر تأكيد الأجرة. أعد حساب الرحلة.';
    }
    if (isRoundTrip &&
        TaxiRoundTripWaitOptions.optionForMinutes(roundTripWaitMinutes) ==
            null) {
      return 'اختر مدة الانتظار في الوجهة لرحلة ذهاب وعودة.';
    }
    if (TaxiStopWaitOptions.optionForMinutes(stopWaitMinutes) != null &&
        buildWaypoints().isEmpty) {
      return 'حدد موقع نقطة التوقف على الخريطة.';
    }
    if (buildWaypoints().isNotEmpty &&
        TaxiStopWaitOptions.optionForMinutes(stopWaitMinutes) == null) {
      return 'اختر مدة التوقف عند نقطة التوقف.';
    }
    return null;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    pickupController.removeListener(_onPickupTextChanged);
    dropoffController.removeListener(_onDropoffTextChanged);
    pickupController.dispose();
    dropoffController.dispose();
    for (final stop in stops) {
      stop.dispose();
    }
    super.dispose();
  }
}
