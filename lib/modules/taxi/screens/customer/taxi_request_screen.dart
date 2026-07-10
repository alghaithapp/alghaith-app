import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:provider/provider.dart';

import '../../models/taxi_request.dart';
import '../../models/taxi_favorite_place.dart';
import '../../models/taxi_saved_place_use.dart';
import '../../providers/taxi_provider.dart';
import 'taxi_waiting_screen.dart';
import 'taxi_live_tracking_screen.dart';
import '../../controllers/taxi_trip_draft_controller.dart';
import '../../models/taxi_trip_stop_draft.dart';
import '../../../../services/app_config_service.dart';
import '../../widgets/taxi_place_suggestions_panel.dart';
import '../../widgets/taxi_trip_search_field.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../../../utils/guest_gate.dart';
import '../../services/taxi_places_service.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_type_image.dart';
import '../../widgets/taxi_favorite_places_row.dart';
import '../../widgets/taxi_saved_place_role_sheet.dart';
import '../../widgets/taxi_party_contact_buttons.dart';
import '../../widgets/taxi_customer_trip_actions.dart';
import '../../utils/taxi_labels.dart';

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

  bool get _hasBothLocations => _draft.hasBothLocations;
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

    _draft.pickupController.text = request.pickupAddress;
    _draft.dropoffController.text = request.dropoffAddress;
    _draft.pickupCoord = LatLng(request.pickupLat, request.pickupLng);
    _draft.dropoffCoord = LatLng(request.dropoffLat, request.dropoffLng);
    _draft.selectedTaxiType = request.taxiType;

    for (final wp in request.waypoints) {
      if (wp.address.trim().isEmpty || wp.lat.abs() <= 0.001 || wp.lng.abs() <= 0.001) {
        continue;
      }
      final draft = TaxiTripStopDraft();
      draft.controller.text = wp.address;
      draft.coord = LatLng(wp.lat, wp.lng);
      _draft.stops.add(draft);
    }

    _draft.isPickupField = false;
    _draft.isSettingPickupByTap = false;
    _draft.showCarSelection = true;
    _draft.suggestions = [];
    _draft.editingStopIndex = null;
    FocusScope.of(context).unfocus();

    if (_draft.stops.isEmpty) {
      await _fetchRoute(_draft.pickupCoord!, _draft.dropoffCoord!);
    } else {
      await _refreshRouteWithStops();
    }

    if (mounted) setState(() {});
  }

  Future<void> _applyPendingSavedPlaceIfAny() async {
    final pending = context.read<TaxiProvider>().takePendingSavedPlace();
    if (pending == null) return;
    await _applySavedPlace(pending.place, pending.field);
  }

  Future<void> _promptAndApplySavedPlace(TaxiFavoritePlace place) async {
    final field = await showTaxiSavedPlaceRoleSheet(context, place: place);
    if (field == null || !mounted) return;
    await _applySavedPlace(place, field);
  }

  Future<void> _applySavedPlace(
    TaxiFavoritePlace place,
    TaxiSavedPlaceField field,
  ) async {
    _draft.showCarSelection = false;
    _draft.suggestions = [];
    _draft.editingStopIndex = null;
    FocusScope.of(context).unfocus();

    if (field == TaxiSavedPlaceField.dropoff) {
      _draft.dropoffController.text = place.address;
      _draft.dropoffCoord = place.coord;
      _draft.isPickupField = true;
      _draft.isSettingPickupByTap = true;
      final pickup = _draft.pickupCoord;
      if (pickup != null) {
        await _fetchRoute(pickup, place.coord);
      }
    } else {
      _draft.pickupController.text = place.address;
      _draft.pickupCoord = place.coord;
      _draft.isPickupField = false;
      _draft.isSettingPickupByTap = false;
      final dropoff = _draft.dropoffCoord;
      if (dropoff != null) {
        await _fetchRoute(place.coord, dropoff);
      } else {
        _dropoffFocus.requestFocus();
      }
    }

    if (mounted) setState(() {});
  }

  /// عند فتح الخدمة: طلب إذن الموقع وتعيين الموقع الحالي كنقطة انطلاق.
  Future<void> _autoSetPickupFromCurrentLocation(TaxiRequest? request) async {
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

  Future<void> _refreshRouteWithStops() => _draft.refreshRouteWithStops();

  void _addStopField() => _draft.addStopField();

  void _removeStopField(int index) => _draft.removeStopField(index);

  List<TaxiWaypoint> _buildWaypoints() => _draft.buildWaypoints();

  Future<void> _fetchRoute(LatLng from, LatLng to) async {
    await _draft.fetchRoute(from, to);
    if (!mounted) return;
    if (_draft.routePoints != null && _draft.routePoints!.length >= 2) {
      await _fitMapToLocations();
    }
  }

  void _selectRouteAlternative(int index) => _draft.selectRouteAlternative(index);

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
    }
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
    final dropoff = _draft.dropoffCoord!;
    final fare = _selectedFare;

    // لقطة ثابتة قبل أي مسح لاحق لحالة الشاشة.
    final params = TaxiTripCreateParams(
      pickupAddress: _draft.pickupController.text.trim(),
      dropoffAddress: _draft.dropoffController.text.trim(),
      pickupLat: pickup.latitude,
      pickupLng: pickup.longitude,
      dropoffLat: dropoff.latitude,
      dropoffLng: dropoff.longitude,
      distanceKm: _draft.distanceKm,
      taxiType: _draft.selectedTaxiType.toApiName,
      confirmedFare: fare,
      waypoints: _buildWaypoints(),
      isRoundTrip: _draft.isRoundTrip,
      waitingMinutes: _draft.isRoundTrip ? _draft.waitingMinutes : null,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TaxiWaitingScreen(createParams: params),
      ),
    );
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
        canPop: !_hasTripDraft && !tripLocked,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _handleBackPressed();
        },
        child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: const Text('طلب تكسي'),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: _TaxiBackButton(onPressed: _handleBackPressed),
          actions: [
            if (!tripLocked)
              GestureDetector(
                onTap: _isGettingLocation ? null : () => _getCurrentLocation(),
                child: Container(
                  margin: const EdgeInsets.all(8),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: _isGettingLocation
                      ? const Padding(
                          padding: EdgeInsets.all(10),
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.my_location, size: 20, color: Colors.white),
                ),
              ),
          ],
        ),
        body: Stack(
          children: [
            // ── خلفية الخريطة (مع الإحداثيات والمسار) ──
            TaxiMapWidget(
              onMapCreated: (controller) => _mapController = controller,
              pickupLocation: mapPickup,
              dropoffLocation: mapDropoff,
              routePoints: _draft.routePoints,
              showCrosshair: !tripLocked && _draft.pickupCoord == null,
              onMapTap: tripLocked ? null : _onMapTapped,
              onPickupDragEnd: tripLocked ? null : _onPickupDragEnd,
              onDropoffDragEnd: tripLocked ? null : _onDropoffDragEnd,
            ),

            if (showAcceptedBanner)
              Positioned(
                top: 16,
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
                top: 16,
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
                            waypoints: activeRequest.waypoints.isNotEmpty
                                ? activeRequest.waypoints
                                : _buildWaypoints(),
                            isRoundTrip: activeRequest.isRoundTrip,
                            waitingMinutes: activeRequest.waitingMinutes,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

            // ── حقول البحث العائمة ──
            if (!tripLocked)
            Positioned(
              top: 16, left: 20, right: 20,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // حقل "من أين؟"
                  TaxiTripSearchField(
                    controller: _draft.pickupController,
                    hint: 'من أين؟',
                    icon: Icons.my_location,
                    iconColor: AppColors.primary,
                    onTap: _draft.focusPickupSearch,
                  ),
                  const SizedBox(height: 8),
                  TaxiTripSearchField(
                    controller: _draft.dropoffController,
                    hint: 'إلى أين؟',
                    icon: Icons.search,
                    iconColor: AppColors.primary,
                    focusNode: _dropoffFocus,
                    onTap: _draft.focusDropoffSearch,
                  ),
                  const SizedBox(height: 8),
                  TaxiFavoritePlacesRow(
                    onSelected: (place) => _promptAndApplySavedPlace(place),
                  ),
                  // ── نقاط التوقف الوسيطة ──
                  if (_draft.stops.isNotEmpty || _draft.stops.length < 3)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.accent.withValues(alpha: 0.12)),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < _draft.stops.length; i++) ...[
                            if (i > 0) const SizedBox(height: 4),
                            Row(
                              children: [
                                Container(
                                  width: 22, height: 22,
                                  decoration: BoxDecoration(
                                    color: AppColors.accent,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Center(child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, fontFamily: 'Cairo'))),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TaxiTripSearchField(
                                    controller: _draft.stops[i].controller,
                                    hint: 'نقطة توقف ${i + 1}',
                                    icon: Icons.add_location_alt_outlined,
                                    iconColor: AppColors.accent,
                                    onTap: () => _draft.focusStopSearch(i),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => _removeStopField(i),
                                  child: Container(
                                    width: 28, height: 28,
                                    decoration: BoxDecoration(
                                      color: Colors.red.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.close, size: 14, color: Colors.red),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (_draft.stops.length < 3)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _addStopField,
                                icon: const Icon(Icons.add, size: 16, color: AppColors.accent),
                                label: Text(
                                  'إضافة توقف',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.accent, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  TaxiPlaceSuggestionsPanel(
                    suggestions: _draft.suggestions,
                    isSearching: _draft.isSearching,
                    onSelect: _selectSuggestion,
                  ),
                ],
              ),
            ),

            // ── زر "اطلب رحلة" (يظهر بعد تحديد الوجهة) ──
            if (!tripLocked && _hasBothLocations && !_draft.showCarSelection)
              Positioned(
                bottom: 0, left: 0, right: 0,
                child: ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + widget.bottomNavInset),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        border: Border(
                          top: BorderSide(color: Colors.grey.shade200, width: 0.5),
                        ),
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton(
                          onPressed: _onRequestTrip,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: Colors.white,
                            elevation: 6,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: const Text(
                            'اطلب رحلة 🌍',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // ── Bottom Sheet: اختيار السيارة (بعد الضغط على "اطلب رحلة") ──
            if (!tripLocked && _draft.showCarSelection)
              Positioned(
                bottom: 0, left: 0, right: 0,
                child: ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.82),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(28),
                          topRight: Radius.circular(28),
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 30,
                            offset: Offset(0, -6),
                          ),
                        ],
                      ),
                      child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // ── شريط تدرج علوي ──
                          Container(
                            height: 4,
                            width: 60,
                            margin: const EdgeInsets.only(top: 10, bottom: 14),
                            decoration: BoxDecoration(
                              gradient: AppColors.accentGradientLinear,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),

                          // ── العنوان مع زر الخروج ──
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.local_taxi, color: AppColors.primary, size: 22),
                                  SizedBox(width: 8),
                                  Text(
                                    'اختر نوع السيارة',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              GestureDetector(
                                onTap: _onDismissCarSelection,
                                child: Container(
                                  width: 32, height: 32,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF2F2F2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // ── صف المسافة ووقت الوصول ──
                          Row(
                            children: [
                              if (_draft.distanceKm > 0) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.straighten, size: 14, color: AppColors.primary),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${_draft.distanceKm.toStringAsFixed(1)} كم',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: AppColors.accent.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.access_time, size: 14, color: AppColors.accent),
                                    const SizedBox(width: 4),
                                    Text(
                                      _tripEtaLabel,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          _FareOptionCard(
                            type: TaxiType.tuktuk,
                            price: '${_draft.fareTuktuk} د.ع',
                            isSelected: _draft.selectedTaxiType == TaxiType.tuktuk,
                            onTap: () => _draft.setSelectedTaxiType(TaxiType.tuktuk),
                          ),
                          const SizedBox(height: 10),
                          _FareOptionCard(
                            type: TaxiType.wazz,
                            price: '${_draft.fareWazz} د.ع',
                            isSelected: _draft.selectedTaxiType == TaxiType.wazz,
                            onTap: () => _draft.setSelectedTaxiType(TaxiType.wazz),
                          ),
                          const SizedBox(height: 10),
                          _FareOptionCard(
                            type: TaxiType.economic,
                            price: '${_draft.fareEconomic} د.ع',
                            isSelected: _draft.selectedTaxiType == TaxiType.economic,
                            onTap: () => _draft.setSelectedTaxiType(TaxiType.economic),
                          ),
                          // ── Toggle: ذهاب فقط / ذهاب وعودة ──
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF2F2F7),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      _draft.setRoundTrip(false);
                                      unawaited(_calculateFares());
                                    },
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: !_draft.isRoundTrip ? Colors.white : Colors.transparent,
                                        borderRadius: BorderRadius.circular(11),
                                        boxShadow: !_draft.isRoundTrip
                                            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))]
                                            : null,
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.arrow_forward, size: 16, color: !_draft.isRoundTrip ? AppColors.primary : Colors.grey),
                                          const SizedBox(width: 4),
                                          Text('ذهاب فقط',
                                            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w700,
                                              color: !_draft.isRoundTrip ? AppColors.primary : Colors.grey),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      _draft.setRoundTrip(true);
                                      unawaited(_calculateFares());
                                    },
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _draft.isRoundTrip ? Colors.white : Colors.transparent,
                                        borderRadius: BorderRadius.circular(11),
                                        boxShadow: _draft.isRoundTrip
                                            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))]
                                            : null,
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.replay, size: 16, color: AppColors.primary),
                                          const SizedBox(width: 4),
                                          Text('ذهاب وعودة',
                                            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w700,
                                              color: _draft.isRoundTrip ? AppColors.primary : Colors.grey),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // ── Waiting time selector (only for round trip) ──
                          if (_draft.isRoundTrip) ...[
                            SizedBox(
                              height: 34,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                itemCount: TaxiTripDraftController.waitingOptions.length,
                                separatorBuilder: (_, __) => const SizedBox(width: 8),
                                itemBuilder: (context, index) {
                                  final min = TaxiTripDraftController.waitingOptions[index];
                                  final selected = _draft.waitingMinutes == min;
                                  return GestureDetector(
                                    onTap: () => _draft.setWaitingMinutes(min),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: selected ? AppColors.primary : const Color(0xFFF2F2F7),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$min دقيقة',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: selected ? Colors.white : Colors.grey.shade600,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],

                          // ── Route alternatives ──
                          if (_draft.routeAlternatives.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF2F2F7),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () => _selectRouteAlternative(0),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        decoration: BoxDecoration(
                                          color: _draft.selectedRouteIndex == 0 ? Colors.white : Colors.transparent,
                                          borderRadius: BorderRadius.circular(9),
                                          boxShadow: _draft.selectedRouteIndex == 0
                                              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))]
                                              : null,
                                        ),
                                        child: Column(
                                          children: [
                                            Text('المسار الأول', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w700,
                                              color: _draft.selectedRouteIndex == 0 ? AppColors.primary : Colors.grey)),
                                            Text('${_draft.distanceKm.toStringAsFixed(1)} كم', style: TextStyle(fontFamily: 'Cairo', fontSize: 10,
                                              color: _draft.selectedRouteIndex == 0 ? AppColors.primary : Colors.grey.shade500)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () => _selectRouteAlternative(1),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        decoration: BoxDecoration(
                                          color: _draft.selectedRouteIndex == 1 ? Colors.white : Colors.transparent,
                                          borderRadius: BorderRadius.circular(9),
                                          boxShadow: _draft.selectedRouteIndex == 1
                                              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))]
                                              : null,
                                        ),
                                        child: Column(
                                          children: [
                                            Text('المسار الثاني', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w700,
                                              color: _draft.selectedRouteIndex == 1 ? AppColors.accent : Colors.grey)),
                                            if (_draft.routeAlternatives.isNotEmpty)...[const SizedBox(height: 2)],
                                            Text('${(_draft.routeAlternatives.length > 0 ? (_draft.routeAlternatives[0].distanceKm ?? _draft.distanceKm) : _draft.distanceKm).toStringAsFixed(1)} كم',
                                              style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: _draft.selectedRouteIndex == 1 ? AppColors.accent : Colors.grey.shade500)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],

                          const SizedBox(height: 8),

                          // ── زر "تأكيد وطلب" بتدرج احترافي ──
                          SizedBox(
                            width: double.infinity, height: 56,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                gradient: AppColors.accentGradientLinear,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.accent.withValues(alpha: 0.4),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ElevatedButton(
                                onPressed: _onConfirmRequest,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'تأكيد وطلب',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                                  ],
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
            ),
          ),
          ],
        ),
      ),
      ),
    );
  }

  /// الضغط لفترة طويلة على علامة الانطلاق → تفعيل وضع إعادة التحديد
  void _onPickupDragEnd(LatLng latlng) {
    _draft.setSettingPickupByTap(true);
  }

  /// الضغط لفترة طويلة على علامة الوصول → تفعيل وضع إعادة التحديد
  void _onDropoffDragEnd(LatLng latlng) {
    _draft.setSettingPickupByTap(false);
  }

  /// عند النقر على الخريطة — يحول الإحداثيات إلى عنوان عبر Mapbox Reverse Geocoding
  void _onMapTapped(LatLng latlng) async {
    if (_draft.isSettingPickupByTap) {
      // تعيين موقع الانطلاق
      final address = await _reverseGeocode(latlng);
      setState(() {
        _draft.pickupController.text = address;
        _draft.pickupCoord = latlng;
        _draft.dropoffCoord = null;
        _draft.routePoints = null;
        _draft.routeDurationSeconds = null;
        _draft.distanceKm = 0;
      });
      _mapController?.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(latlng.latitude, latlng.longitude),
          15.0,
        ),
      );
      // تحويل إلى حقل الوصول
      _draft.setSettingPickupByTap(false);
    } else {
      // تعيين موقع الوصول
      final address = await _reverseGeocode(latlng);
      setState(() {
        _draft.dropoffController.text = address;
        _draft.dropoffCoord = latlng;
      });
      // حساب المسار
      if (_draft.pickupCoord != null) {
        _fetchRoute(_draft.pickupCoord!, latlng);
      }
      _draft.setSettingPickupByTap(true);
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
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      );
      final latlng = LatLng(position.latitude, position.longitude);
      final address = await _reverseGeocode(latlng);
      if (mounted) {
        final existingDropoff = _draft.dropoffCoord;
        setState(() {
          _draft.pickupController.text = address;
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
        } else if (focusDropoffOnSuccess) {
          _dropoffFocus.requestFocus();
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

  /// تحويل الإحداثيات إلى عنوان نصي (Google Geocoding).
  Future<String> _reverseGeocode(LatLng latlng) =>
      TaxiPlacesService.reverseGeocode(latlng);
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
          if (request.hasAssignedDriver) ...[
            TaxiCustomerContactSection(
              requestId: request.id,
              driverName: request.driverName ?? TaxiLabels.theCaptain,
              driverPhone: request.driverPhone,
            ),
            const SizedBox(height: 12),
          ],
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
          if (request.canCustomerCancel || request.canCustomerCompleteTrip) ...[
            const SizedBox(height: 10),
            TaxiCustomerTripActions(request: request),
          ],
          if (onOpenOrders != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onOpenOrders,
              child: const Text(
                'فتح طلبي الحالي',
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

/// زر رجوع — بدون خلفية
class _TaxiBackButton extends StatelessWidget {
  const _TaxiBackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.arrow_forward_ios_rounded,
            size: 28,
            color: AppColors.primary,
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

  const _FareOptionCard({
    required this.type,
    required this.price,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFCFC4C5),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            TaxiTypeImage(type: type, width: 64, height: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    type.labelAr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              price,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.primary : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
