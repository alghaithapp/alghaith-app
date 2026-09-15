import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:provider/provider.dart';

import '../../models/taxi_request.dart';
import '../../models/taxi_favorite_place.dart';
import '../../models/taxi_saved_place_use.dart';
import '../../models/taxi_trip_stop_draft.dart';
import '../../providers/taxi_provider.dart';
import 'taxi_waiting_screen.dart';
import 'taxi_live_tracking_screen.dart';
import '../../controllers/taxi_trip_draft_controller.dart';
import '../../../../services/app_config_service.dart';
import '../../../../services/app_location_service.dart';
import '../../widgets/taxi_search_bottom_sheet.dart';
import '../../widgets/taxi_place_suggestions_panel.dart';
import '../../widgets/taxi_trip_search_field.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/taxi_design_system.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../../../utils/guest_gate.dart';
import '../../services/taxi_places_service.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_type_image.dart';
import 'taxi_saved_places_screen.dart';
import 'taxi_open_trip_screen.dart';
import '../../widgets/taxi_customer_trip_actions.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_round_trip_wait_options.dart';
import '../../utils/taxi_stop_wait_options.dart';
import '../../utils/taxi_type_availability.dart';

/// هدف اختيار الموقع من الخريطة.
enum _MapPickTarget { pickup, dropoff, stop }

/// شاشة طلب التكسي (مستوى الزبون)
class TaxiRequestScreen extends StatefulWidget {
  const TaxiRequestScreen({
    super.key,
    this.onOpenCurrentOrderTab,
    this.bottomNavInset = 0,
  });

  final VoidCallback? onOpenCurrentOrderTab;
  final double bottomNavInset;

  @override
  State<TaxiRequestScreen> createState() => _TaxiRequestScreenState();
}

class _TaxiRequestScreenState extends State<TaxiRequestScreen> {
  late final TaxiTripDraftController _draft;
  final _dropoffFocus = FocusNode();
  gmaps.GoogleMapController? _mapController;
  bool _clearedForActiveTrip = false;
  bool _isGettingLocation = false;
  bool _isRequesting = false;
  /// عند التشغيل: زر تحديد الموقع يحدد موقعي الحالي تلقائياً.
  /// عند الإيقاف: يفتح البحث اليدوي لنقطة الانطلاق (لا يعتمد على الموقع الحالي).
  bool _autoLocateEnabled = true;
  /// وضع الرحلة: false = عادية (انطلاق + وصول)، true = مع نقطة توقف.
  bool _withStop = false;
  /// هل لوحة الطلب مطوية لإظهار الخريطة كاملة؟
  bool _panelCollapsed = false;
  /// وضع اختيار الموقع من الخريطة (Crosshair).
  _MapPickTarget? _mapPickTarget;
  int _mapPickStopIndex = -1;

  /// هل هناك حقل موقع قيد التحديد يستحق زر "تحديد من الخريطة"؟
  bool get _mapEditingAField =>
      (_draft.pickupCoord == null) ||
      (_draft.pickupCoord != null && _draft.dropoffCoord == null) ||
      (_draft.editingStopIndex != null &&
          _draft.editingStopIndex! < _draft.stops.length);

  /// تسمية زر "تحديد من الخريطة" حسب الحقل النشط.
  String get _mapPickButtonLabel {
    if (_draft.pickupCoord == null) return 'تحديد الانطلاق من الخريطة';
    if (_draft.editingStopIndex != null &&
        _draft.editingStopIndex! < _draft.stops.length) {
      return 'تحديد التوقف من الخريطة';
    }
    return 'تحديد الوصول من الخريطة';
  }

  bool get _hasBothLocations =>
      _draft.pickupCoord != null &&
      (_draft.isOpenTrip || _draft.dropoffCoord != null);
  bool get _hasTripDraft => _draft.hasTripDraft;
  String get _tripEtaLabel => _draft.tripEtaLabel;
  int get _selectedFare => _draft.selectedFare;

  @override
  void initState() {
    super.initState();
    _draft = TaxiTripDraftController();
    _draft.addListener(_onDraftChanged);
    unawaited(AppConfigService.instance.refreshNeighborhoods());
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrapActiveRequest());
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _bootstrapActiveRequest() async {
    if (!mounted) return;
    final taxi = context.read<TaxiProvider>();
    taxi.addListener(_onTaxiProviderChanged);
    final phone = context.authProvider.authPhone;
    if (phone != null && phone.isNotEmpty) {
      taxi.startPolling(phone: phone);
    }
    await taxi.loadActiveRequest();
    if (!mounted) return;
    _applyActiveRequestState(taxi.currentRequest);
    if (!mounted) return;
    await _applyPendingSavedPlaceIfAny();
    if (!mounted) return;
    await _applyPendingTripReplayIfAny();
    if (!mounted) return;
    await _autoSetPickupFromCurrentLocation(taxi.currentRequest);
  }

  Future<void> _applyPendingTripReplayIfAny() async {
    final trip = context.read<TaxiProvider>().takePendingTripReplay();
    if (trip == null) return;
    await _applyTripReplay(trip);
  }

  Future<void> _applyTripReplay(TaxiRequest request) async {
    if (!request.canReplayTrip) return;

    for (final stop in _draft.stops) {
      stop.dispose();
    }
    _draft.stops.clear();

    _draft.setAddressSilently(
      isPickup: true,
      address: request.pickupAddress,
    );
    _draft.setAddressSilently(
      isPickup: false,
      address: request.dropoffAddress,
    );
    _draft.pickupCoord = LatLng(request.pickupLat, request.pickupLng);
    _draft.dropoffCoord = LatLng(request.dropoffLat, request.dropoffLng);
    _draft.selectedTaxiType = request.taxiType;

    _draft.isPickupField = false;
    _draft.isSettingPickupByTap = false;
    _draft.showCarSelection = true;
    _draft.clearSuggestions();
    _draft.editingStopIndex = null;
    FocusScope.of(context).unfocus();

    await _fetchRoute(_draft.pickupCoord!, _draft.dropoffCoord!);

    if (mounted) setState(() {});
  }

  Future<void> _applyPendingSavedPlaceIfAny() async {
    final pending = context.read<TaxiProvider>().takePendingSavedPlace();
    if (pending == null) return;
    await _applySavedPlace(pending.place, pending.field);
  }

  Future<void> _openSavedPlacesFromRequest() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => TaxiSavedPlacesScreen(
          onPlaceSelected: (place, field) {
            Navigator.pop(ctx);
            unawaited(_applySavedPlace(place, field));
          },
        ),
      ),
    );
  }

  void _openOpenTripFromRequest() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TaxiOpenTripScreen()),
    );
  }

  Future<void> _applySavedPlace(
    TaxiFavoritePlace place,
    TaxiSavedPlaceField field,
  ) async {
    _draft.showCarSelection = false;
    _draft.clearSuggestions();
    _draft.editingStopIndex = null;
    FocusScope.of(context).unfocus();

    if (field == TaxiSavedPlaceField.dropoff) {
      _draft.setAddressSilently(isPickup: false, address: place.address);
      _draft.dropoffCoord = place.coord;
      _draft.isPickupField = true;
      _draft.isSettingPickupByTap = true;
      final pickup = _draft.pickupCoord;
      if (pickup != null) {
        await _fetchRoute(pickup, place.coord);
      }
    } else {
      _draft.setAddressSilently(isPickup: true, address: place.address);
      _draft.pickupCoord = place.coord;
      _draft.isPickupField = false;
      _draft.isSettingPickupByTap = false;
      final dropoff = _draft.dropoffCoord;
      if (dropoff != null) {
        await _fetchRoute(place.coord, dropoff);
      }
      FocusScope.of(context).unfocus();
    }

    if (mounted) setState(() {});
  }

  /// عند فتح الخدمة: طلب إذن الموقع وتعيين الموقع الحالي كنقطة انطلاق
  /// فقط إذا كان «موقعي التلقائي» مفعّلاً.
  Future<void> _autoSetPickupFromCurrentLocation(TaxiRequest? request) async {
    if (!_autoLocateEnabled) return;
    if (_draft.pickupCoord != null || _draft.dropoffCoord != null) return;
    if (request != null &&
        !request.isCompleted &&
        !request.isCancelled &&
        (request.hasAssignedDriver || request.isPending)) {
      return;
    }
    await _getCurrentLocation(focusDropoffOnSuccess: _draft.dropoffCoord == null);
  }

  void _onTaxiProviderChanged() {
    if (!mounted) return;
    _applyActiveRequestState(context.read<TaxiProvider>().currentRequest);
    if (context.read<TaxiProvider>().pendingSavedPlace != null) {
      unawaited(_applyPendingSavedPlaceIfAny());
    }
    if (context.read<TaxiProvider>().pendingTripReplay != null) {
      unawaited(_applyPendingTripReplayIfAny());
    }
  }

  void _applyActiveRequestState(TaxiRequest? request) {
    if (request == null || request.isCompleted || request.isCancelled) {
      _clearedForActiveTrip = false;
      return;
    }
    if ((request.hasAssignedDriver || request.isPending) &&
        !_clearedForActiveTrip) {
      _clearedForActiveTrip = true;
      _draft.hideCarSelectionForActiveTrip();
    }
  }

  void _resetTripFormToEmpty({bool unfocus = true}) {
    if (unfocus && mounted) {
      FocusScope.of(context).unfocus();
    }
    _draft.reset();
  }

  void _handleBackPressed() {
    if (_hasTripDraft) {
      _resetTripFormToEmpty();
      return;
    }
    // الخروج من خدمة التكسي دون إلغاء الطلب النشط.
    Navigator.of(context).maybePop();
  }

  Future<void> _selectSuggestion(TaxiPlaceSuggestion suggestion) async {
    final result = await _draft.applySuggestion(suggestion);
    if (!mounted) return;

    final animateTo = result.animateTo;
    if (animateTo != null) {
      _mapController?.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(animateTo.latitude, animateTo.longitude),
          15.0,
        ),
      );
    }
    if (result.fetchRoute || result.refreshStopsRoute) {
      await _fitMapToLocations();
    }
    if (result.unfocusKeyboard) {
      FocusScope.of(context).unfocus();
    }
  }

  /// فتح Bottom Sheet منبثق للبحث عن الانطلاق/الوجهة (نمط أوبر).
  Future<void> _openSearchSheet({
    required bool isPickup,
    int? stopIndex,
  }) async {
    _draft.clearSuggestions();
    if (stopIndex != null) {
      _draft.focusStopSearch(stopIndex);
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TaxiSearchBottomSheet(
        draft: _draft,
        isPickup: isPickup,
        onSelected: (suggestion) {
          unawaited(_selectSuggestion(suggestion));
        },
      ),
    );
    // بعد الإغلاق: إخفاء أي اقتراحات متبقية وإغلاق لوحة المفاتيح
    _draft.clearSuggestions();
    if (mounted) FocusScope.of(context).unfocus();
  }

  Future<void> _fetchRoute(LatLng from, LatLng to) async {
    await _draft.fetchRoute(from, to);
    if (!mounted) return;
    if (_draft.routePoints != null && _draft.routePoints!.length >= 2) {
      await _fitMapToLocations();
    }
  }

  Future<void> _calculateFares() => _draft.calculateFares();

  Future<void> _fitMapToLocations() async {
    if (_mapController == null) return;
    final points = <gmaps.LatLng>[];
    if (_draft.pickupCoord != null) {
      points.add(
        gmaps.LatLng(_draft.pickupCoord!.latitude, _draft.pickupCoord!.longitude),
      );
    }
    if (_draft.dropoffCoord != null) {
      points.add(
        gmaps.LatLng(_draft.dropoffCoord!.latitude, _draft.dropoffCoord!.longitude),
      );
    }
    if (_draft.routePoints != null) {
      for (final p in _draft.routePoints!) {
        points.add(gmaps.LatLng(p.latitude, p.longitude));
      }
    }
    if (points.length < 2) return;

    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    final bounds = gmaps.LatLngBounds(
      southwest: gmaps.LatLng(minLat, minLng),
      northeast: gmaps.LatLng(maxLat, maxLng),
    );
    try {
      await _mapController!.animateCamera(
        gmaps.CameraUpdate.newLatLngBounds(bounds, 72),
      );
    } catch (_) {}
  }

  Future<void> _onRequestTrip() async {
    final error = await _draft.prepareVehicleSelection();
    if (!mounted) return;
    if (error != null) {
      _showSnackBar(error);
      return;
    }
    HapticFeedback.heavyImpact();
  }

  void _onDismissCarSelection() => _draft.dismissCarSelection();

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, style: const TextStyle(fontFamily: 'Cairo'))),
    );
  }

  Future<void> _onConfirmRequest() async {
    if (!GuestGate.requireAccount(context, message: 'سجّل دخولك لطلب التكسي.')) {
      return;
    }

    final validationError = _draft.validateConfirmRequest();
    if (validationError != null) {
      _showSnackBar(validationError);
      return;
    }

    final pickup = _draft.pickupCoord!;
    final dropoff = _draft.isOpenTrip ? null : _draft.dropoffCoord!;
    final fare = _selectedFare;

    // لقطة ثابتة قبل أي مسح لاحق لحالة الشاشة.
    if (_isRequesting) return;
    setState(() => _isRequesting = true);
    try {
      final params = TaxiTripCreateParams(
        pickupAddress: _draft.pickupController.text.trim(),
        dropoffAddress: _draft.isOpenTrip
            ? 'رحلة مفتوحة'
            : _draft.dropoffController.text.trim(),
        pickupLat: pickup.latitude,
        pickupLng: pickup.longitude,
        dropoffLat: dropoff?.latitude ?? 0,
        dropoffLng: dropoff?.longitude ?? 0,
        distanceKm: _draft.isOpenTrip ? 0 : _draft.distanceKm,
        taxiType: _draft.selectedTaxiType.toApiName,
        confirmedFare: fare,
        waypoints: _draft.isOpenTrip ? const [] : _draft.buildWaypoints(),
        isRoundTrip: _draft.isOpenTrip ? false : _draft.isRoundTrip,
        waitingMinutes: _draft.isOpenTrip
            ? null
            : _draft.isRoundTrip
                ? _draft.roundTripWaitMinutes
                : (_draft.buildWaypoints().isEmpty
                    ? null
                    : _draft.stopWaitMinutes),
        tripMode: _draft.isOpenTrip ? 'open' : null,
      );

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TaxiWaitingScreen(createParams: params),
        ),
      );
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  @override
  void dispose() {
    _draft.removeListener(_onDraftChanged);
    context.read<TaxiProvider>().removeListener(_onTaxiProviderChanged);
    _draft.dispose();
    _dropoffFocus.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeRequest = context.watch<TaxiProvider>().currentRequest;
    final hasActiveTrip = activeRequest != null &&
        !activeRequest.isCompleted &&
        !activeRequest.isCancelled;

    final tripLocked = hasActiveTrip &&
        (activeRequest.hasAssignedDriver || activeRequest.isPending);
    final showPendingBanner = hasActiveTrip && activeRequest.isPending;
    final showAcceptedBanner = hasActiveTrip && activeRequest.hasAssignedDriver;
    final topPad = MediaQuery.paddingOf(context).top;
    // إبقاء الطلب فعّالاً مع السماح بالخروج من خدمة التكسي.
    final bannerTop = topPad + 64;

    // أثناء البحث/الرحلة: اعرض مواقع الطلب النشط إن فُقدت الحالة المحلية.
    final mapPickup = _draft.pickupCoord ??
        (hasActiveTrip
            ? LatLng(activeRequest.pickupLat, activeRequest.pickupLng)
            : null);
    final mapDropoff = _draft.dropoffCoord ??
        (hasActiveTrip
            ? LatLng(activeRequest.dropoffLat, activeRequest.dropoffLng)
            : null);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !_hasTripDraft,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _handleBackPressed();
        },
        child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: TaxiD.background,
        body: Stack(
          children: [
            // ── خلفية الخريطة (مع الإحداثيات والمسار) ──
            TaxiMapWidget(
              onMapCreated: (controller) => _mapController = controller,
              pickupLocation: mapPickup,
              dropoffLocation: mapDropoff,
              waypoints: _draft.stops
                  .where((s) => s.coord != null)
                  .map((s) => s.coord!)
                  .toList(),
              routePoints: _draft.routePoints,
              showCrosshair: !tripLocked && _draft.pickupCoord == null,
              onMapLongPress: tripLocked ? null : _onMapLongPressed,
              onPickupDragEnd: tripLocked ? null : _onPickupDragEnd,
              onDropoffDragEnd: tripLocked ? null : _onDropoffDragEnd,
            ),

            // ── الرأس العائم فوق الخريطة (بدل AppBar التقليدي) ──
            Positioned(
              top: topPad + 8,
              left: 14,
              right: 14,
              child: _FloatingTopBar(
                onBack: _handleBackPressed,
                isLocating: _isGettingLocation,
                autoLocateEnabled: _autoLocateEnabled,
                onLocate: _handleLocateTap,
                showLocate: !tripLocked,
              ),
            ),

            if (showAcceptedBanner)
              Positioned(
                top: bannerTop,
                left: 20,
                right: 20,
                child: _ActiveTripBanner(
                  request: activeRequest,
                  onTrack: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TaxiLiveTrackingScreen(),
                      ),
                    );
                  },
                  onOpenOrders: widget.onOpenCurrentOrderTab,
                ),
              ),

            if (showPendingBanner)
              Positioned(
                top: bannerTop,
                left: 20,
                right: 20,
                child: _PendingTripBanner(
                  request: activeRequest,
                  onOpenWaiting: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => TaxiWaitingScreen(
                          createParams: TaxiTripCreateParams(
                            pickupAddress: activeRequest.pickupAddress.isNotEmpty
                                ? activeRequest.pickupAddress
                                : _draft.pickupController.text.trim(),
                            dropoffAddress: activeRequest.dropoffAddress.isNotEmpty
                                ? activeRequest.dropoffAddress
                                : _draft.dropoffController.text.trim(),
                            pickupLat: activeRequest.pickupLat != 0
                                ? activeRequest.pickupLat
                                : (mapPickup?.latitude ?? 0),
                            pickupLng: activeRequest.pickupLng != 0
                                ? activeRequest.pickupLng
                                : (mapPickup?.longitude ?? 0),
                            dropoffLat: activeRequest.dropoffLat != 0
                                ? activeRequest.dropoffLat
                                : (mapDropoff?.latitude ?? 0),
                            dropoffLng: activeRequest.dropoffLng != 0
                                ? activeRequest.dropoffLng
                                : (mapDropoff?.longitude ?? 0),
                            distanceKm: activeRequest.distanceKm > 0
                                ? activeRequest.distanceKm
                                : _draft.distanceKm,
                            taxiType: activeRequest.taxiType.toApiName,
                            confirmedFare: activeRequest.fare > 0
                                ? activeRequest.fare
                                : _selectedFare,
                            waypoints: const [],
                            isRoundTrip: activeRequest.isRoundTrip,
                            waitingMinutes: activeRequest.waitingMinutes,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

            // ── اللوحة السفلية الثابتة (بدون سحب) — تتغير حسب التقدم ──
            // تُخفى أثناء وضع اختيار الموقع من الخريطة حتى تظهر الخريطة كاملة.
            if (!tripLocked &&
                !_draft.showCarSelection &&
                _mapPickTarget == null)
              Positioned(
                left: 12,
                right: 12,
                bottom: widget.bottomNavInset + 8,
                child: _panelCollapsed
                    ? _CollapsedTripBar(
                        pickupAddress: _draft.pickupController.text.trim(),
                        dropoffAddress: _draft.dropoffController.text.trim(),
                        fareLabel: '${_draft.selectedFare} د.ع',
                        onExpand: () => setState(() => _panelCollapsed = false),
                      )
                    : _TaxiRequestPanel(
                  autoLocateEnabled: _autoLocateEnabled,
                  onAutoLocateChanged: (value) {
                    setState(() => _autoLocateEnabled = value);
                    if (value) {
                      unawaited(
                        _getCurrentLocation(
                          focusDropoffOnSuccess: _draft.dropoffCoord == null,
                        ),
                      );
                    }
                  },
                  withStop: _withStop,
                  stopWaitMinutes: _draft.stopWaitMinutes,
                  distanceKm: _draft.distanceKm,
                  onStopWaitChanged: _draft.setStopWaitMinutes,
                  onTripModeChanged: (value) {
                    if (_withStop != value) {
                      setState(() {
                        _withStop = value;
                        if (!value) {
                          while (_draft.stops.isNotEmpty) {
                            _draft.removeStopField(0);
                          }
                          _draft.setStopWaitMinutes(null);
                        } else {
                          if (_draft.isOpenTrip) {
                            _draft.setOpenTrip(false);
                          }
                          if (_draft.stops.isEmpty) {
                            _draft.addStopField();
                          }
                          _draft.setStopWaitMinutes(
                            _draft.stopWaitMinutes ?? 15,
                          );
                        }
                        _panelCollapsed = false;
                      });
                    }
                  },
                  mapPickLabel: _mapEditingAField ? _mapPickButtonLabel : null,
                  onMapPick: () {
                    if (_draft.pickupCoord == null) {
                      _enterMapPick(_MapPickTarget.pickup);
                    } else if (_draft.editingStopIndex != null &&
                        _draft.editingStopIndex! < _draft.stops.length) {
                      _enterMapPick(
                        _MapPickTarget.stop,
                        stopIndex: _draft.editingStopIndex!,
                      );
                    } else {
                      _enterMapPick(_MapPickTarget.dropoff);
                    }
                  },
                  pickupSet: _draft.pickupCoord != null,
                  dropoffSet: _draft.dropoffCoord != null,
                  pickupAddress: _draft.pickupController.text.trim(),
                  dropoffAddress: _draft.isOpenTrip
                      ? 'رحلة مفتوحة'
                      : _draft.dropoffController.text.trim(),
                  onReset: _resetTripData,
                  favoritesRow: _OpenTripAndSavedRow(
                    onOpenTrip: _openOpenTripFromRequest,
                    onSavedPlaces: _openSavedPlacesFromRequest,
                  ),
                  fieldsCard: TaxiTripRouteFieldsCard(
                    pickupController: _draft.pickupController,
                    dropoffController: _draft.dropoffController,
                    dropoffFocusNode: _dropoffFocus,
                    showPickup: _draft.pickupCoord == null,
                    showDropoff: !_draft.isOpenTrip &&
                        _draft.pickupCoord != null &&
                        _draft.dropoffCoord == null,
                    onPickupTap: () => _openSearchSheet(isPickup: true),
                    onDropoffTap: () => _openSearchSheet(isPickup: false),
                    onPickupLocate: _handleLocateTap,
                    isLocatingPickup: _isGettingLocation,
                    onPickupClear: () {
                      _draft.clearPickupField();
                      FocusScope.of(context).unfocus();
                    },
                    onDropoffClear: () {
                      _draft.clearDropoffField();
                      FocusScope.of(context).unfocus();
                    },
                  ),
                  requestButton: _hasBothLocations
                      ? _RequestRideButton(
                          onPressed: _onRequestTrip,
                          loading: _isRequesting,
                        )
                      : null,
                  stops: _draft.stops,
                  onStopTap: (index) => _draft.focusStopSearch(index),
                  onRemoveStop: (index) => _draft.removeStopField(index),
                  onAddStop: _draft.addStopField,
                  showCollapse: true,
                  onCollapse: () => setState(() => _panelCollapsed = true),
                  suggestionsPanel: _draft.suggestions.isNotEmpty
                      ? TaxiPlaceSuggestionsPanel(
                          suggestions: _draft.suggestions,
                          isSearching: _draft.isSearching,
                          onSelect: (suggestion) {
                            unawaited(_selectSuggestion(suggestion));
                            _draft.clearSuggestions();
                          },
                        )
                      : null,
                ),
              ),

            // ── Bottom Sheet: اختيار السيارة (بعد الضغط على "اطلب رحلة") ──
            if (!tripLocked && _draft.showCarSelection)
              Positioned(
                left: 0,
                right: 0,
                bottom: widget.bottomNavInset,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFF8FAFB),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x38000000),
                        blurRadius: 40,
                        offset: Offset(0, -8),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 42,
                            height: 5,
                            decoration: BoxDecoration(
                              color: const Color(0xFFD0D5DD),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'اختر نوع المركبة',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: _onDismissCarSelection,
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEEF2F4),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: Color(0xFF667085),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (_draft.displayedDistanceKm > 0)
                                _MetaPill(
                                  text:
                                      '${_draft.displayedDistanceKm.toStringAsFixed(1)} كم',
                                ),
                              _MetaPill(
                                text: _tripEtaLabel,
                                gold: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_draft.isOpenTrip)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.primary,
                                  width: 2,
                                ),
                              ),
                              child: const Text(
                                'تكسي اقتصادي — رحلة مفتوحة بالعداد',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            )
                          else ...[
                            _FareOptionCard(
                              type: TaxiType.economic,
                              price: '${_draft.fareEconomic} د.ع',
                              isSelected: _draft.selectedTaxiType ==
                                  TaxiType.economic,
                              onTap: () => _draft
                                  .setSelectedTaxiType(TaxiType.economic),
                            ),
                            const SizedBox(height: 8),
                            _FareOptionCard(
                              type: TaxiType.starx11,
                              price: '${_draft.fareStarx11} د.ع',
                              isSelected: _draft.selectedTaxiType ==
                                  TaxiType.starx11,
                              enabled: TaxiTypeAvailability
                                  .isCustomerSelectable(TaxiType.starx11),
                              comingSoon: TaxiTypeAvailability.starx11ComingSoon,
                              onTap: () => _draft
                                  .setSelectedTaxiType(TaxiType.starx11),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2F4),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _TripKindTab(
                                      label: 'ذهاب فقط',
                                      selected: !_draft.isRoundTrip,
                                      onTap: () {
                                        _draft.setRoundTrip(false);
                                        unawaited(_calculateFares());
                                      },
                                    ),
                                  ),
                                  Expanded(
                                    child: _TripKindTab(
                                      label: 'ذهاب وعودة',
                                      selected: _draft.isRoundTrip,
                                      onTap: () {
                                        _draft.setRoundTrip(true);
                                        unawaited(_calculateFares());
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_draft.isRoundTrip) ...[
                              const SizedBox(height: 10),
                              _RoundTripWaitPicker(
                                selectedMinutes: _draft.roundTripWaitMinutes,
                                onChanged: _draft.setRoundTripWaitMinutes,
                              ),
                            ],
                          ],
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: FilledButton(
                              onPressed: _onConfirmRequest,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text(
                                'تأكيد وطلب',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // ── Overlay اختيار الموقع من الخريطة (Crosshair + تأكيد) ──
            if (_mapPickTarget != null)
              Positioned.fill(
                child: _MapPickerOverlay(
                  onCancel: _exitMapPick,
                  onConfirm: _confirmMapPick,
                ),
              ),
          ],
        ),
      ),
    ),
  );
  }

  /// الضغط لفترة طويلة على علامة الانطلاق → تحديث الإحداثيات والعنوان
  void _onPickupDragEnd(LatLng latlng) async {
    _draft.setSettingPickupByTap(true);
    final place = await TaxiPlacesService.resolveMapTapPlace(latlng);
    if (!mounted) return;
    setState(() {
      _draft.setAddressSilently(
        isPickup: true,
        address: place.displayName,
      );
      _draft.pickupCoord = place.latLng ?? latlng;
    });
    final dropoff = _draft.dropoffCoord;
    if (dropoff != null) {
      _fetchRoute(_draft.pickupCoord!, dropoff);
    }
  }

  /// الضغط لفترة طويلة على علامة الوصول → تحديث الإحداثيات والعنوان
  void _onDropoffDragEnd(LatLng latlng) async {
    _draft.setSettingPickupByTap(false);
    final place = await TaxiPlacesService.resolveMapTapPlace(latlng);
    if (!mounted) return;
    setState(() {
      _draft.setAddressSilently(
        isPickup: false,
        address: place.displayName,
      );
      _draft.dropoffCoord = place.latLng ?? latlng;
    });
    final pickup = _draft.pickupCoord;
    if (pickup != null) {
      _fetchRoute(pickup, _draft.dropoffCoord!);
    }
  }

  /// عند النقر على الخريطة أو أيقونة مكان (مشفى/مطعم…) — يُعيَّن حسب الحقل النشط
  void _enterMapPick(_MapPickTarget target, {int stopIndex = -1}) {
    setState(() {
      _mapPickTarget = target;
      _mapPickStopIndex = stopIndex;
    });
    HapticFeedback.mediumImpact();
  }

  void _exitMapPick() {
    if (mounted) setState(() {
      _mapPickTarget = null;
      _mapPickStopIndex = -1;
    });
  }

  /// تطبيق مركز الخريطة كنقطة (عند الضغط على تأكيد في وضع الاختيار).
  Future<void> _confirmMapPick() async {
    final target = _mapPickTarget;
    final controller = _mapController;
    if (target == null || controller == null) return;
    try {
      final region = await controller.getVisibleRegion();
      final center = LatLng(
        (region.northeast.latitude + region.southwest.latitude) / 2,
        (region.northeast.longitude + region.southwest.longitude) / 2,
      );
      if (!mounted) return;
      await _applyMapPoint(center, target, stopIndex: _mapPickStopIndex);
      _exitMapPick();
    } catch (_) {
      _exitMapPick();
    }
  }

  /// تطبيق إحداثيات من الخريطة على الانطلاق/الوصول/التوقف.
  Future<void> _applyMapPoint(
    LatLng coord,
    _MapPickTarget target, {
    int stopIndex = -1,
  }) async {
    final place = await TaxiPlacesService.resolveMapTapPlace(coord);
    if (!mounted) return;
    _draft.clearSuggestions();
    final resolvedCoord = place.latLng ?? coord;
    final address = place.displayName;
    HapticFeedback.mediumImpact();

    switch (target) {
      case _MapPickTarget.pickup:
        setState(() {
          _draft.setAddressSilently(isPickup: true, address: address);
          _draft.pickupCoord = resolvedCoord;
          if (_draft.dropoffCoord == null) {
            _draft.routePoints = null;
            _draft.distanceKm = 0;
          }
        });
        if (_draft.dropoffCoord != null) {
          await _fetchRoute(resolvedCoord, _draft.dropoffCoord!);
        }
        break;
      case _MapPickTarget.dropoff:
        setState(() {
          _draft.setAddressSilently(isPickup: false, address: address);
          _draft.dropoffCoord = resolvedCoord;
        });
        if (_draft.pickupCoord != null) {
          await _fetchRoute(_draft.pickupCoord!, resolvedCoord);
        }
        break;
      case _MapPickTarget.stop:
        if (stopIndex >= 0 && stopIndex < _draft.stops.length) {
          setState(() {
            _draft.stops[stopIndex].controller.value = TextEditingValue(
              text: address,
              selection: TextSelection.collapsed(offset: address.length),
            );
            _draft.stops[stopIndex].coord = resolvedCoord;
          });
          await _draft.refreshRouteWithStops();
        }
        break;
    }
    _showSnackBar('تم تعيين الموقع: $address');
    await _fitMapToLocations();
  }

  /// عند الضغط المطوّل على الخريطة — يُعيَّن الانطلاق أو الوصول حسب الحقل النشط.
  void _onMapLongPressed(LatLng latlng) async {
    HapticFeedback.mediumImpact();
    final place = await TaxiPlacesService.resolveMapTapPlace(latlng);
    if (!mounted) return;
    _draft.clearSuggestions();
    final coord = place.latLng ?? latlng;
    final address = place.displayName;

    // تعيين نقطة توقف من الخريطة (عند تحرير حقل توقف)
    if (_draft.editingStopIndex != null) {
      final index = _draft.editingStopIndex!;
      if (index >= 0 && index < _draft.stops.length) {
        setState(() {
          _draft.stops[index].controller.value = TextEditingValue(
            text: address,
            selection: TextSelection.collapsed(offset: address.length),
          );
          _draft.stops[index].coord = coord;
        });
        await _draft.refreshRouteWithStops();
        _draft.editingStopIndex = null;
        FocusScope.of(context).unfocus();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'تم تعيين نقطة التوقف: $address',
                style: const TextStyle(fontFamily: 'Cairo'),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
      return;
    }

    if (_draft.isSettingPickupByTap) {
      setState(() {
        _draft.setAddressSilently(isPickup: true, address: address);
        _draft.pickupCoord = coord;
        // لا تمسح الوجهة إن كانت محددة — حدّث المسار فقط
        if (_draft.dropoffCoord == null) {
          _draft.routePoints = null;
          _draft.routeDurationSeconds = null;
          _draft.distanceKm = 0;
        }
      });
      _mapController?.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(coord.latitude, coord.longitude),
          16.0,
        ),
      );
      if (_draft.dropoffCoord != null) {
        _fetchRoute(coord, _draft.dropoffCoord!);
      } else {
        _draft.setSettingPickupByTap(false);
        FocusScope.of(context).unfocus();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تعيين نقطة الانطلاق: $address',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } else {
      setState(() {
        _draft.setAddressSilently(isPickup: false, address: address);
        _draft.dropoffCoord = coord;
      });
      if (_draft.pickupCoord != null) {
        _fetchRoute(_draft.pickupCoord!, coord);
      }
      _draft.setSettingPickupByTap(true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تعيين نقطة الوجهة: $address',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  /// الحصول على موقع الهاتف الحالي وتعيينه كنقطة انطلاق
  Future<void> _getCurrentLocation({bool focusDropoffOnSuccess = false}) async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى تفعيل خدمات الموقع')),
        );
      }
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم رفض الإذن، لا يمكن الحصول على الموقع')),
          );
        }
        return;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('إذن الموقع مرفوض نهائياً. الرجاء تفعيله من الإعدادات')),
        );
      }
      return;
    }

    setState(() => _isGettingLocation = true);
    try {
      // استخدم الموقع المحفوظ من فتح التطبيق إن وُجد، ثم حدّثه.
      var position = AppLocationService.instance.lastPosition;
      position ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      );
      unawaited(AppLocationService.instance.refreshIfPermitted());
      final latlng = LatLng(position.latitude, position.longitude);
      final address = await _reverseGeocode(latlng);
      if (mounted) {
        final existingDropoff = _draft.dropoffCoord;
        setState(() {
          _draft.setAddressSilently(isPickup: true, address: address);
          _draft.pickupCoord = latlng;
          _draft.isSettingPickupByTap = false;
          // لا تمسح الوجهة إن كانت محددة — فقط حدّث الانطلاق وأعد المسار.
          if (existingDropoff == null) {
            _draft.dropoffCoord = null;
            _draft.routePoints = null;
            _draft.routeDurationSeconds = null;
            _draft.distanceKm = 0;
          }
        });
        _mapController?.animateCamera(
          gmaps.CameraUpdate.newLatLngZoom(
            gmaps.LatLng(latlng.latitude, latlng.longitude),
            15.0,
          ),
        );
        if (existingDropoff != null) {
          unawaited(_fetchRoute(latlng, existingDropoff));
        } else {
          FocusScope.of(context).unfocus();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحديد موقعك. حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGettingLocation = false);
    }
  }

  /// معالج زر تحديد الانطلاق: تلقائي (موقعي) أو يدوي (بحث) حسب المفتاح.
  void _handleLocateTap() {
    if (_autoLocateEnabled) {
      unawaited(_getCurrentLocation(focusDropoffOnSuccess: true));
    } else {
      _openSearchSheet(isPickup: true);
    }
  }

  /// تصفير بيانات الرحلة بالكامل (الانطلاق + الوصول + المسار).
  /// بعد التصفير يعود اختيار الانطلاق (تلقائي أو يدوي عبر المفتاح).
  void _resetTripData() {
    _draft.reset();
    _draft.showCarSelection = false;
    _withStop = false;
    _panelCollapsed = false;
    // بعد التصفير: الوضع اليدوي حتى لا يُعاد ملء الانطلاق تلقائياً فوراً.
    _autoLocateEnabled = false;
    if (mounted) {
      setState(() {});
      FocusScope.of(context).unfocus();
    }
  }

  /// تحويل الإحداثيات إلى عنوان نصي (Google Geocoding).
  Future<String> _reverseGeocode(LatLng latlng) =>
      TaxiPlacesService.reverseGeocode(latlng);
}

/// لوحة الطلب السفلية — تدفق خطوة-بخطوة:
/// انطلاق ← وصول ← زر طلب رحلة، مع تبديل الموقع التلقائي وزر تصفير.
class _TaxiRequestPanel extends StatelessWidget {
  const _TaxiRequestPanel({
    required this.autoLocateEnabled,
    required this.onAutoLocateChanged,
    required this.withStop,
    required this.onTripModeChanged,
    this.stopWaitMinutes,
    this.onStopWaitChanged,
    this.distanceKm = 0,
    required this.pickupSet,
    required this.dropoffSet,
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.onReset,
    required this.favoritesRow,
    required this.fieldsCard,
    this.requestButton,
    this.suggestionsPanel,
    this.mapPickLabel,
    this.onMapPick,
    this.stops = const [],
    this.onStopTap,
    this.onRemoveStop,
    this.onAddStop,
    this.showCollapse = false,
    this.onCollapse,
  });

  final bool autoLocateEnabled;
  final ValueChanged<bool> onAutoLocateChanged;
  final bool withStop;
  final ValueChanged<bool> onTripModeChanged;
  final int? stopWaitMinutes;
  final ValueChanged<int?>? onStopWaitChanged;
  final double distanceKm;
  final bool pickupSet;
  final bool dropoffSet;
  final String pickupAddress;
  final String dropoffAddress;
  final VoidCallback onReset;
  final Widget favoritesRow;
  final Widget fieldsCard;
  final Widget? requestButton;
  final Widget? suggestionsPanel;
  final String? mapPickLabel;
  final VoidCallback? onMapPick;
  final List<TaxiTripStopDraft> stops;
  final ValueChanged<int>? onStopTap;
  final ValueChanged<int>? onRemoveStop;
  final VoidCallback? onAddStop;
  final bool showCollapse;
  final VoidCallback? onCollapse;

  @override
  Widget build(BuildContext context) {
    // لوحة ثابتة بلا سحب — تتغير محتواها حسب التقدم بحركة ناعمة.
    final showStops = withStop && pickupSet;
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF7FAFB),
          borderRadius: BorderRadius.circular(24),
          boxShadow: TaxiD.shadowFloating,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D5DD),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            if (showCollapse && onCollapse != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: _CollapsePanelButton(onTap: onCollapse!),
              ),
            ],
            const SizedBox(height: 10),
            // ═══ اختيار نوع الرحلة ═══
            _TripModeSelector(
              withStop: withStop,
              onChanged: onTripModeChanged,
            ),
            const SizedBox(height: 8),
            favoritesRow,
            if (withStop) ...[
              const SizedBox(height: 10),
              _StopWaitDurationPicker(
                selectedMinutes: stopWaitMinutes,
                distanceKm: distanceKm,
                onChanged: onStopWaitChanged,
              ),
            ],
            const SizedBox(height: 12),

            // ═══ حالة A: لا انطلاق ← اختيار الانطلاق (تلقائي/يدوي) ═══
            if (!pickupSet) ...[
              _AutoLocateToggle(
                enabled: autoLocateEnabled,
                onChanged: onAutoLocateChanged,
              ),
              const SizedBox(height: 8),
              fieldsCard,
              if (suggestionsPanel != null) ...[
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: suggestionsPanel!,
                ),
              ],
              if (mapPickLabel != null && onMapPick != null) ...[
                const SizedBox(height: 8),
                _MapPickInlineButton(label: mapPickLabel!, onTap: onMapPick!),
              ],
            ]

            // ═══ حالة B: انطلاق محدد + لا وصول ← وصول فقط + تصفير بجانب تحديد الخريطة ═══
            else if (!dropoffSet) ...[
              fieldsCard,
              if (suggestionsPanel != null) ...[
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: suggestionsPanel!,
                ),
              ],
              const SizedBox(height: 8),
              _MapPickAndResetRow(
                mapPickLabel: mapPickLabel,
                onMapPick: onMapPick,
                onReset: onReset,
              ),
            ]

            // ═══ حالة C: اكتمل ← ملخص المسار + التوقفات + زر الطلب ═══
            else ...[
              if (showStops && onAddStop != null) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: _AddStopButton(
                    onTap: onAddStop!,
                    enabled: stops.length < 3,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              _TripHeroRow(
                pickupAddress: pickupAddress,
                dropoffAddress: dropoffAddress,
                onReset: onReset,
              ),
              if (showStops) ...[
                const SizedBox(height: 12),
                for (var i = 0; i < stops.length; i++) ...[
                  _StopFieldRow(
                    controller: stops[i].controller,
                    hasCoord: stops[i].coord != null,
                    index: i,
                    onTap: onStopTap != null ? () => onStopTap!(i) : null,
                    onRemove:
                        onRemoveStop != null ? () => onRemoveStop!(i) : null,
                  ),
                  const SizedBox(height: 8),
                ],
                if (mapPickLabel != null && onMapPick != null) ...[
                  const SizedBox(height: 8),
                  _MapPickInlineButton(label: mapPickLabel!, onTap: onMapPick!),
                ],
              ],
              // اقتراحات البحث عند الكتابة في حقل التوقف
              if (suggestionsPanel != null) ...[
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: suggestionsPanel!,
                ),
              ],
              if (requestButton != null) ...[
                const SizedBox(height: 14),
                requestButton!,
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// صف تحت حقل الانطلاق/الوصول: تحديد من الخريطة (يمين) + تصفير على يسار الشاشة.
class _MapPickAndResetRow extends StatelessWidget {
  const _MapPickAndResetRow({
    required this.mapPickLabel,
    required this.onMapPick,
    required this.onReset,
  });

  final String? mapPickLabel;
  final VoidCallback? onMapPick;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final showMapPick = mapPickLabel != null && onMapPick != null;
    return Row(
      textDirection: TextDirection.rtl,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (showMapPick)
          Flexible(
            child: _MapPickInlineButton(
              label: mapPickLabel!,
              onTap: onMapPick!,
            ),
          )
        else
          const SizedBox.shrink(),
        _ResetButton(onTap: onReset),
      ],
    );
  }
}

/// صف الـ Hero المطوي — ملخص الرحلة (انطلاق → وصول) + زر تصفير.
class _TripHeroRow extends StatelessWidget {
  const _TripHeroRow({
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.onReset,
  });

  final String pickupAddress;
  final String dropoffAddress;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // مسار عمودي (انطلاق → وصول) مع خط رابط
        SizedBox(
          width: 18,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: TaxiD.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: TaxiD.primary.withValues(alpha: 0.35),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              Container(
                width: 2,
                height: 26,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      TaxiD.primary.withValues(alpha: 0.4),
                      TaxiD.accent.withValues(alpha: 0.7),
                    ],
                  ),
                ),
              ),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: TaxiD.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pickupAddress.trim().isNotEmpty
                    ? pickupAddress
                    : 'نقطة الانطلاق',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TaxiText.h3,
              ),
              const SizedBox(height: 8),
              Text(
                dropoffAddress.trim().isNotEmpty
                    ? dropoffAddress
                    : 'نقطة الوصول',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TaxiText.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        // زر تصفير — ظاهر دائماً دون تمرير
        _ResetButton(onTap: onReset),
      ],
    );
  }
}


/// زر طيّ اللوحة — يطوي لوحة الطلب لإظهار الخريطة كاملة.
class _CollapsePanelButton extends StatelessWidget {
  const _CollapsePanelButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: TaxiD.primary.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: TaxiD.primary.withValues(alpha: 0.18),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.keyboard_arrow_down_rounded,
                  color: TaxiD.primary, size: 20),
              SizedBox(width: 4),
              Text(
                'إخفاء اللوحة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: TaxiD.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شريط عائم عند طيّ اللوحة — يظهر الخريطة كاملة مع ملخص الرحلة.
class _CollapsedTripBar extends StatelessWidget {
  const _CollapsedTripBar({
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.fareLabel,
    required this.onExpand,
  });

  final String pickupAddress;
  final String dropoffAddress;
  final String fareLabel;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onExpand,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: TaxiD.surfaceCard(radius: 20),
          child: Row(
            children: [
              const Icon(Icons.keyboard_arrow_up_rounded,
                  color: TaxiD.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'عرض تفاصيل الرحلة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: TaxiD.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pickupAddress.trim().isNotEmpty
                          ? (dropoffAddress.trim().isNotEmpty &&
                                  dropoffAddress.trim() != 'رحلة مفتوحة'
                              ? '$pickupAddress ← $dropoffAddress'
                              : pickupAddress)
                          : 'رحلة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                fareLabel,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: TaxiD.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// زر مدمج داخل النافذة: تحديد الموقع من الخريطة.
class _MapPickInlineButton extends StatelessWidget {
  const _MapPickInlineButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TaxiD.radiusPill),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: TaxiD.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(TaxiD.radiusPill),
              border: Border.all(
                color: TaxiD.primary.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add_location_alt_rounded,
                    size: 16, color: TaxiD.primary),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: TaxiD.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Overlay اختيار الموقع من الخريطة — تقاطع مركزي + تعليمات + زر تأكيد.
class _MapPickerOverlay extends StatelessWidget {
  const _MapPickerOverlay({required this.onCancel, required this.onConfirm});

  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Center(
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: TaxiD.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: TaxiD.primary, width: 2.5),
            ),
            child: const Icon(Icons.location_on_rounded,
                color: TaxiD.primary, size: 22),
          ),
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 74,
          left: 0,
          right: 0,
          child: Center(
            child: TaxiFloatingPanel(
              radius: TaxiD.radiusPill,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: const Text(
                'حرّك الخريطة لتحديد الموقع',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: TaxiD.textPrimary,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: MediaQuery.of(context).padding.bottom + 24,
          child: Row(
            children: [
              Expanded(
                child: Material(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: onCancel,
                    borderRadius: BorderRadius.circular(16),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        'إلغاء',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: Material(
                  color: TaxiD.primary,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: onConfirm,
                    borderRadius: BorderRadius.circular(16),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        'تأكيد الموقع',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// رأس عائم فوق الخريطة (بدل AppBar التقليدي) — زجاج مصنفر.
class _FloatingTopBar extends StatelessWidget {
  const _FloatingTopBar({
    required this.onBack,
    required this.isLocating,
    required this.autoLocateEnabled,
    required this.onLocate,
    this.showLocate = true,
  });

  final VoidCallback onBack;
  final bool isLocating;
  final bool autoLocateEnabled;
  final VoidCallback onLocate;
  final bool showLocate;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _roundMapButton(
          onTap: onBack,
          child: const Icon(
            Icons.arrow_forward_rounded,
            size: 18,
            color: AppColors.textPrimary,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 8, color: AppColors.accent),
              SizedBox(width: 8),
              Text(
                'الغيث تكسي',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        if (showLocate)
          _roundMapButton(
            onTap: isLocating ? null : onLocate,
            background: autoLocateEnabled ? AppColors.primary : Colors.white,
            child: isLocating
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color:
                          autoLocateEnabled ? Colors.white : AppColors.primary,
                    ),
                  )
                : Icon(
                    autoLocateEnabled
                        ? Icons.my_location_rounded
                        : Icons.search_rounded,
                    size: 18,
                    color: autoLocateEnabled
                        ? Colors.white
                        : AppColors.textPrimary,
                  ),
          )
        else
          const SizedBox(width: 44),
      ],
    );
  }

  Widget _roundMapButton({
    required Widget child,
    VoidCallback? onTap,
    Color background = Colors.white,
  }) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      elevation: 3,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(child: child),
        ),
      ),
    );
  }
}

/// اختيار نوع الرحلة: عادية / مع نقطة توقف.
class _TripModeSelector extends StatelessWidget {
  const _TripModeSelector({
    required this.withStop,
    required this.onChanged,
  });

  final bool withStop;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF68C828).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeOption(
              label: 'رحلة عادية',
              selected: !withStop,
              onTap: () => onChanged(false),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ModeOption(
              label: 'مع نقطة توقف',
              selected: withStop,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

/// زر اختيار مدة التوقف عند نقطة التوقف.
class _StopWaitDurationPicker extends StatelessWidget {
  const _StopWaitDurationPicker({
    required this.selectedMinutes,
    this.distanceKm = 0,
    this.onChanged,
  });

  final int? selectedMinutes;
  final double distanceKm;
  final ValueChanged<int?>? onChanged;

  Future<void> _openOptions(BuildContext context) async {
    final options = TaxiStopWaitOptions.optionsForDistance(distanceKm);
    final longTrip = TaxiStopWaitOptions.isLongTripWait(distanceKm);
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) {
        return SafeArea(
          child: Directionality(
            textDirection: ui.TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'مدة التوقف',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                  if (longTrip) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'للرحلات من 20 كم: أول 4 ساعات مجانية، بعدها 4,000 د.ع لكل ساعة تُضاف لأجور الرحلة.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF5B6B73),
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final fee = option.extraFareFor(distanceKm);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Material(
                            color: selectedMinutes == option.minutes
                                ? AppColors.primary.withValues(alpha: 0.1)
                                : const Color(0xFFF4F7F8),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () =>
                                  Navigator.of(context).pop(option.minutes),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      selectedMinutes == option.minutes
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      size: 20,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        option.labelAr,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF68C828),
                                        ),
                                      ),
                                    ),
                                    Text(
                                      TaxiStopWaitOptions.extraFareText(fee),
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (selected != null) onChanged?.call(selected);
  }

  @override
  Widget build(BuildContext context) {
    final option = TaxiStopWaitOptions.optionForMinutes(selectedMinutes);
    final fee = option == null
        ? null
        : TaxiStopWaitOptions.feeForMinutes(
            option.minutes,
            distanceKm: distanceKm,
          );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onChanged == null ? null : () => _openOptions(context),
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF68C828).withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.18),
            ),
          ),
          child: Row(
            children: [
              Text(
                option == null
                    ? 'مدة التوقف: اختر المدة'
                    : 'مدة التوقف: ${option.labelAr}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF68C828),
                ),
              ),
              const Spacer(),
              if (fee != null)
                Text(
                  TaxiStopWaitOptions.extraFareText(fee),
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Colors.grey.shade600,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// اختيار مدة انتظار الزبون في الوجهة (ذهاب وعودة — إجباري).
class _RoundTripWaitPicker extends StatelessWidget {
  const _RoundTripWaitPicker({
    required this.selectedMinutes,
    required this.onChanged,
  });

  final int? selectedMinutes;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          TaxiRoundTripWaitOptions.waitHintAr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.grey.shade700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: TaxiRoundTripWaitOptions.options.map((option) {
            final selected = selectedMinutes == option.minutes;
            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onChanged(option.minutes),
                borderRadius: BorderRadius.circular(12),
                child: Ink(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary.withValues(alpha: 0.12)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected
                          ? AppColors.primary
                          : const Color(0xFFD0D5DD),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        option.labelAr,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: selected
                              ? AppColors.primary
                              : const Color(0xFF344054),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        TaxiRoundTripWaitOptions.extraFareText(option.extraFare),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? AppColors.accent
                              : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.activeColor,
    this.activeForeground,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? activeColor;
  final Color? activeForeground;

  @override
  Widget build(BuildContext context) {
    final bg = activeColor ?? AppColors.primary;
    final fg = activeForeground ?? Colors.white;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected ? bg : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? fg : AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// حقل نقطة توقف وسيطة — يدعم الكتابة المباشرة (اقتراحات) والنقر على الخريطة.
class _StopFieldRow extends StatelessWidget {
  const _StopFieldRow({
    required this.controller,
    required this.hasCoord,
    required this.index,
    this.onTap,
    this.onRemove,
  });

  final TextEditingController controller;
  final bool hasCoord;
  final int index;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasCoord
              ? AppColors.accent.withValues(alpha: 0.5)
              : const Color(0xFFE2E8F0),
          width: 1.3,
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasCoord ? Icons.flag_circle_rounded : Icons.flag_outlined,
            size: 20,
            color: hasCoord ? AppColors.accent : Colors.grey.shade400,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: TextField(
                controller: controller,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  hintText: 'نقطة توقف ${index + 1}',
                  hintStyle: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: Colors.grey.shade400,
                  ),
                  isDense: true,
                  border: InputBorder.none,
                  suffixIcon: IconButton(
                    onPressed: onRemove,
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: Colors.grey),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'حذف التوقف',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// زر إضافة نقطة توقف.
class _AddStopButton extends StatelessWidget {
  const _AddStopButton({required this.onTap, required this.enabled});

  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: enabled
                    ? AppColors.primary.withValues(alpha: 0.4)
                    : Colors.grey.shade300,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_location_alt_outlined,
                  size: 16,
                  color: enabled ? AppColors.primary : Colors.grey.shade400,
                ),
                const SizedBox(width: 6),
                Text(
                  enabled ? 'إضافة نقطة توقف' : 'الحد الأقصى 3 توقفات',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: enabled ? AppColors.primary : Colors.grey.shade400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// زر تبديل "الموقع التلقائي" — تشغيل/إيقاف لتحديد الانطلاق من موقعي أو يدوياً.
class _AutoLocateToggle extends StatelessWidget {
  const _AutoLocateToggle({required this.enabled, required this.onChanged});

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(!enabled),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: enabled
                ? AppColors.primary.withValues(alpha: 0.1)
                : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: enabled ? AppColors.primary : Colors.grey.shade300,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                enabled ? Icons.my_location_rounded : Icons.location_searching,
                size: 15,
                color: enabled ? AppColors.primary : Colors.grey.shade500,
              ),
              const SizedBox(width: 6),
              Text(
                enabled ? 'موقعي التلقائي: تشغيل' : 'تحديد يدوي',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: enabled ? AppColors.primary : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// زر تصفير بيانات الرحلة عند الخطأ في التحديد.
class _ResetButton extends StatelessWidget {
  const _ResetButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.refresh_rounded, size: 15, color: Colors.red.shade400),
              const SizedBox(width: 5),
              Text(
                'تصفير الرحلة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.red.shade400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صف: رحلة مفتوحة + عناويني المحفوظة — بنفس حجم أزرار نوع الرحلة.
/// في الواجهة RTL: «عناويني» على يسار «رحلة مفتوحة».
class _OpenTripAndSavedRow extends StatelessWidget {
  const _OpenTripAndSavedRow({
    required this.onOpenTrip,
    required this.onSavedPlaces,
  });

  final VoidCallback onOpenTrip;
  final VoidCallback onSavedPlaces;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF68C828).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          // يمين الشاشة في RTL
          Expanded(
            child: _ModeOption(
              label: 'رحلة مفتوحة',
              selected: true,
              activeColor: AppColors.accent,
              activeForeground: const Color(0xFF1A1205),
              onTap: onOpenTrip,
            ),
          ),
          const SizedBox(width: 4),
          // يسار الشاشة في RTL
          Expanded(
            child: _ModeOption(
              label: 'عناويني المحفوظة',
              selected: false,
              onTap: onSavedPlaces,
            ),
          ),
        ],
      ),
    );
  }
}

/// زر "اطلب رحلة" — تركوازي بنص أبيض وتصميم عصري.
class _RequestRideButton extends StatelessWidget {
  const _RequestRideButton({
    required this.onPressed,
    this.loading = false,
  });

  final VoidCallback onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: TaxiD.primary,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: loading ? null : onPressed,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: loading
                  ? const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      ),
                    )
                  : const Center(
                      child: Text(
                        'اطلب رحلة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveTripBanner extends StatelessWidget {
  final TaxiRequest request;
  final VoidCallback onTrack;
  final VoidCallback? onOpenOrders;

  const _ActiveTripBanner({
    required this.request,
    required this.onTrack,
    this.onOpenOrders,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle, color: AppColors.success, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  request.isPickedUp
                      ? 'رحلتك جارية الآن'
                      : '${TaxiLabels.theCaptain} قبل طلبك',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: onTrack,
              icon: const Icon(Icons.map_rounded, color: Colors.white),
              label: const Text(
                'تتبع ${TaxiLabels.theCaptain}',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (request.canCustomerCancel ||
              request.canCustomerCompleteTrip ||
              request.canCustomerStartMeter) ...[
            const SizedBox(height: 10),
            TaxiCustomerTripActions(request: request),
          ],
          if (onOpenOrders != null) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: onOpenOrders,
              child: const Text(
                'تفاصيل الطلب',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PendingTripBanner extends StatelessWidget {
  final TaxiRequest request;
  final VoidCallback onOpenWaiting;

  const _PendingTripBanner({
    required this.request,
    required this.onOpenWaiting,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.hourglass_top, color: AppColors.accent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'جارٍ البحث عن ${TaxiLabels.captain}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (request.fare > 0)
                Text(
                  '${request.fare} د.ع',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
          if (request.pickupAddress.isNotEmpty ||
              request.dropoffAddress.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (request.pickupAddress.isNotEmpty)
              Text(
                'من: ${request.pickupAddress}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: Colors.grey.shade700,
                ),
              ),
            if (request.dropoffAddress.isNotEmpty)
              Text(
                'إلى: ${request.dropoffAddress}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: Colors.grey.shade700,
                ),
              ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: onOpenWaiting,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'عرض شاشة الانتظار',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.text, this.gold = false});

  final String text;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: gold
            ? AppColors.accent.withValues(alpha: 0.14)
            : AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: gold ? const Color(0xFFB45309) : AppColors.primary,
        ),
      ),
    );
  }
}

class _TripKindTab extends StatelessWidget {
  const _TripKindTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.primary : const Color(0xFF98A2B3),
          ),
        ),
      ),
    );
  }
}

class _FareOptionCard extends StatelessWidget {
  final TaxiType type;
  final String price;
  final bool isSelected;
  final VoidCallback onTap;
  final bool enabled;
  final bool comingSoon;

  const _FareOptionCard({
    required this.type,
    required this.price,
    required this.isSelected,
    required this.onTap,
    this.enabled = true,
    this.comingSoon = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = !enabled
        ? const Color(0xFFE2E8F0)
        : (isSelected ? TaxiD.primary : const Color(0xFFE2E8F0));
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: enabled ? 1 : 0.5,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: borderColor,
              width: isSelected && enabled ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Opacity(
                opacity: enabled ? 1 : 0.55,
                child: TaxiTypeImage(
                  type: type,
                  width: 56,
                  height: 56,
                  fit: BoxFit.contain,
                  showBackground: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.labelAr,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: enabled ? TaxiD.textPrimary : TaxiD.textMuted,
                      ),
                    ),
                    if (enabled) ...[
                      const SizedBox(height: 2),
                      Text(
                        type.subtitleAr,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF667085),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2F4),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          comingSoon ? 'قريباً' : 'غير متاح حالياً',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF667085),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                price,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: enabled
                      ? (isSelected ? AppColors.primary : TaxiD.textPrimary)
                      : TaxiD.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
