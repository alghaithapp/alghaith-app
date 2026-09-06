import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../services/app_config_service.dart';
import '../../../../utils/extensions.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../models/taxi_request.dart';
import '../../models/taxi_trip_create_params.dart';
import '../../providers/taxi_provider.dart';
import '../../services/taxi_places_service.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_rating_navigation.dart';
import '../../utils/taxi_stop_wait_options.dart';
import '../../widgets/taxi_customer_trip_actions.dart';
import '../../widgets/taxi_cancel_dialog.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_open_trip_meter.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_party_contact_buttons.dart';
import '../../widgets/taxi_plate_badge.dart';
import '../../widgets/taxi_trip_chat_sheet.dart';
import '../../widgets/taxi_trip_stage_strip.dart';
import '../../widgets/taxi_waiting_car_lottie.dart';
import '../../../../widgets/app_image.dart';

/// شاشة رحلة الزبون الموحدة: انتظار الكابتن ثم التتبع على نفس الخريطة والورقة.
class TaxiLiveTrackingScreen extends StatefulWidget {
  const TaxiLiveTrackingScreen({
    super.key,
    this.createParams,
    this.resumeExisting = false,
    this.transferred = false,
  });

  final TaxiTripCreateParams? createParams;
  final bool resumeExisting;
  final bool transferred;

  @override
  State<TaxiLiveTrackingScreen> createState() =>
      _TaxiLiveTrackingScreenState();
}

class _TaxiLiveTrackingScreenState extends State<TaxiLiveTrackingScreen> {
  List<LatLng>? _routePoints;
  bool _routeIsApproximate = false;
  bool _routeLoading = true;
  bool _exitAfterTripEnded = false;
  bool _transferred = false;
  bool _sawAssignedDriver = false;
  bool _arrivedChatShown = false;
  bool _arrivedChatOpen = false;
  String? _arrivedChatRequestId;
  /// آخر نقطة انطلاق لمسار التتبع (لتحديث مسار قدوم الكابتن عند تحرّكه).
  LatLng? _routeFromAnchor;
  String? _routePhaseKey;
  bool _routeFetchInFlight = false;
  LatLng? _lastApproachRouteFrom;
  DateTime? _lastApproachRouteAt;

  Timer? _timer;
  Timer? _nearbyTimer;
  int _secondsLeft = 300;
  bool _submitted = false;
  bool _submitError = false;
  String _errorMessage = '';
  int _nearbyCount = -1;
  TaxiTripCreateParams? _tripSnapshot;
  bool _hurryBusy = false;

  int get _searchTimeoutSeconds =>
      AppConfigService.instance.searchTimeoutSeconds;

  @override
  void initState() {
    super.initState();
    _tripSnapshot = widget.createParams;
    _transferred = widget.transferred;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final phone = context.authProvider.authPhone;
      final taxi = context.read<TaxiProvider>();
      if (phone != null && phone.trim().isNotEmpty) {
        taxi.startPolling(isDriver: false, phone: phone);
        taxi.boostCustomerTripPolling(phone: phone);
      }
      _loadRoute();
      _startNearbyCountPolling();
      if (widget.resumeExisting || widget.transferred) {
        _submitted = true;
        _startCountdown();
      } else if (widget.createParams != null) {
        _submitRequest();
      } else if (taxi.currentRequest?.isPending == true) {
        _submitted = true;
        _startCountdown();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _nearbyTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadRoute({TaxiRequest? requestOverride}) async {
    final request =
        requestOverride ?? context.read<TaxiProvider>().currentRequest;
    final snap = _tripSnapshot;

    final pickup = request != null &&
            request.pickupLat != 0 &&
            request.pickupLng != 0
        ? LatLng(request.pickupLat, request.pickupLng)
        : (snap != null && snap.pickupLat != 0 && snap.pickupLng != 0
            ? LatLng(snap.pickupLat, snap.pickupLng)
            : null);
    final dropoff = request != null &&
            !request.isOpenTrip &&
            request.dropoffLat != 0 &&
            request.dropoffLng != 0
        ? LatLng(request.dropoffLat, request.dropoffLng)
        : (snap != null &&
                snap.tripMode != 'open' &&
                snap.dropoffLat != 0 &&
                snap.dropoffLng != 0
            ? LatLng(snap.dropoffLat, snap.dropoffLng)
            : null);

    final status = request?.statusKey ?? '';
    final approachingCustomer = request != null &&
        request.hasAssignedDriver &&
        const {'accepted', 'on_way', 'arrived'}.contains(status);
    final inTripToDropoff = request != null &&
        const {'picked_up', 'in_progress', 'return_on_way', 'return_arrived'}
            .contains(status);

    LatLng? from;
    LatLng? to;
    String phase;

    if (approachingCustomer && pickup != null) {
      // قدوم الكابتن إلى الزبون: مسار من موقع الكابتن الحي → نقطة الانطلاق.
      if (request!.hasDriverLocation) {
        from = LatLng(request.driverLat!, request.driverLng!);
      } else {
        from = null;
      }
      to = pickup;
      phase = 'approach';
    } else if (inTripToDropoff && dropoff != null) {
      // بعد الصعود: مسار نحو الوجهة (إن وُجدت).
      if (request!.hasDriverLocation) {
        from = LatLng(request.driverLat!, request.driverLng!);
      } else if (pickup != null) {
        from = pickup;
      }
      to = dropoff;
      phase = 'to_dropoff';
    } else if (pickup != null && dropoff != null) {
      from = pickup;
      to = dropoff;
      phase = 'trip';
    } else {
      // رحلة مفتوحة أثناء العداد أو بلا وجهة: لا مسار وجهة.
      if (mounted) {
        setState(() {
          _routePoints = null;
          _routeIsApproximate = false;
          _routeLoading = false;
          _routeFromAnchor = null;
          _routePhaseKey = approachingCustomer ? 'approach' : 'none';
        });
      }
      return;
    }

    if (from == null || to == null) {
      if (mounted) setState(() => _routeLoading = false);
      return;
    }

    // لا نعيد جلب المسار إن لم يتغيّر الطور ولم يتحرك الكابتن كثيراً.
    final samePhase = _routePhaseKey == phase;
    final movedFar = _routeFromAnchor == null ||
        TaxiDistanceCalculator.calculateDistance(
              _routeFromAnchor!.latitude,
              _routeFromAnchor!.longitude,
              from.latitude,
              from.longitude,
            ) >=
            0.35;
    if (samePhase &&
        _routePoints != null &&
        _routePoints!.isNotEmpty &&
        !movedFar) {
      return;
    }
    if (_routeFetchInFlight) return;
    _routeFetchInFlight = true;

    final route = await TaxiPlacesService.fetchDrivingRoute(from, to);
    _routeFetchInFlight = false;
    if (!mounted) return;
    setState(() {
      _routePoints = route.points.isNotEmpty ? route.points : null;
      _routeIsApproximate = route.isApproximate;
      _routeLoading = false;
      _routeFromAnchor = from;
      _routePhaseKey = phase;
    });
  }

  /// يحدّث مسار قدوم الكابتن كلما وصل موقع حي جديد أثناء التوجّه للزبون.
  void _maybeRefreshApproachRoute(TaxiRequest? request) {
    if (request == null || !request.hasAssignedDriver) return;
    if (!request.hasDriverLocation) return;
    final status = request.statusKey;
    final needsApproach =
        const {'accepted', 'on_way', 'arrived'}.contains(status);
    final needsDropoff = !request.isOpenTrip &&
        const {'picked_up', 'in_progress'}.contains(status);
    if (!needsApproach && !needsDropoff) return;

    // مع taxi:location تتكرر الإشعارات كثيراً — لا نعيد جلب المسار في كل نبضة.
    final now = DateTime.now();
    final from = LatLng(request.driverLat!, request.driverLng!);
    final lastFrom = _lastApproachRouteFrom;
    final lastAt = _lastApproachRouteAt;
    if (lastFrom != null && lastAt != null) {
      final elapsedMs = now.difference(lastAt).inMilliseconds;
      final movedM = const Distance().as(LengthUnit.Meter, lastFrom, from);
      if (elapsedMs < 8000 && movedM < 40) return;
    }
    _lastApproachRouteFrom = from;
    _lastApproachRouteAt = now;
    unawaited(_loadRoute(requestOverride: request));
  }

  void _startNearbyCountPolling() {
    _nearbyTimer?.cancel();
    _loadNearbyCount();
    _nearbyTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && !_sawAssignedDriver) _loadNearbyCount();
    });
  }

  Future<void> _loadNearbyCount() async {
    final params = _resolveTripParams(
      context.read<TaxiProvider>().currentRequest,
    );
    if (params == null || params.pickupLat == 0 || params.pickupLng == 0) {
      return;
    }
    try {
      final count = await context.read<TaxiProvider>().getNearbyDriverCount(
            lat: params.pickupLat,
            lng: params.pickupLng,
            taxiType: params.taxiType,
          );
      if (mounted && !_sawAssignedDriver) {
        setState(() => _nearbyCount = count);
      }
    } catch (_) {}
  }

  TaxiTripCreateParams? _resolveTripParams(TaxiRequest? activeRequest) {
    final snap = _tripSnapshot;
    if (snap != null &&
        (snap.pickupAddress.trim().isNotEmpty ||
            snap.dropoffAddress.trim().isNotEmpty ||
            snap.confirmedFare > 0)) {
      return snap;
    }
    if (activeRequest == null) return snap;
    return TaxiTripCreateParams.fromRequest(activeRequest);
  }

  Future<void> _submitRequest() async {
    if (_submitted || widget.createParams == null) return;
    setState(() => _submitted = true);
    final params = widget.createParams!;
    final provider = context.read<TaxiProvider>();
    final request = await provider.createTaxiRequest(
      pickupAddress: params.pickupAddress,
      dropoffAddress: params.dropoffAddress,
      pickupLat: params.pickupLat,
      pickupLng: params.pickupLng,
      dropoffLat: params.dropoffLat,
      dropoffLng: params.dropoffLng,
      distanceKm: params.distanceKm,
      confirmedFare: params.confirmedFare,
      taxiType: params.taxiType,
      waypoints: params.waypoints,
      isRoundTrip: params.isRoundTrip,
      waitingMinutes: params.waitingMinutes,
      serviceKind: params.serviceKind,
      tripMode: params.tripMode,
    );
    if (!mounted) return;
    if (request != null) {
      _tripSnapshot = TaxiTripCreateParams.fromRequest(request);
      provider.boostCustomerTripPolling(
        phone: context.authProvider.authPhone,
      );
      _startCountdown();
      _loadRoute();
      setState(() {
        _submitError = false;
        _errorMessage = '';
      });
    } else {
      setState(() {
        _submitError = true;
        _submitted = false;
        _errorMessage = provider.error?.replaceFirst('ApiException: ', '') ??
            'تعذّر إنشاء الطلب. حاول مجدداً.';
      });
    }
  }

  void _startCountdown() {
    final total = _searchTimeoutSeconds;
    _secondsLeft = total;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_sawAssignedDriver) {
        timer.cancel();
        return;
      }
      setState(() {
        _secondsLeft = total - timer.tick;
        if (_secondsLeft <= 0) timer.cancel();
      });
    });
  }

  void _handleAssignedOrTransfer(TaxiRequest? request) {
    if (request != null && request.hasAssignedDriver) {
      if (!_sawAssignedDriver) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _sawAssignedDriver = true;
            _transferred = false;
          });
          _timer?.cancel();
          _nearbyTimer?.cancel();
          _loadRoute();
        });
      }
      return;
    }
    if (_sawAssignedDriver && request != null && request.isPending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _sawAssignedDriver = false;
          _transferred = true;
          _arrivedChatShown = false;
          _arrivedChatRequestId = null;
        });
        _startNearbyCountPolling();
        _startCountdown();
      });
    }
  }

  void _maybeOpenArrivedChat(TaxiRequest? request) {
    if (request == null) return;
    if (request.statusKey != 'arrived') return;
    if (_arrivedChatOpen) return;
    if (_arrivedChatShown && _arrivedChatRequestId == request.id) return;

    _arrivedChatShown = true;
    _arrivedChatRequestId = request.id;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _arrivedChatOpen) return;
      _arrivedChatOpen = true;
      await TaxiTripChatSheet.show(
        context,
        requestId: request.id,
        otherPartyName: TaxiLabels.captainTitle(request.driverName),
        receiverPhone: request.driverPhone,
      );
      if (mounted) _arrivedChatOpen = false;
    });
  }

  LatLng? _mapFollowFocus(
    TaxiRequest? request,
    LatLng? pickup,
    LatLng? dropoff,
  ) {
    if (pickup == null && dropoff == null) return null;
    if (request == null) return pickup ?? dropoff;
    // أثناء قدوم الكابتن: التركيز على موقع الزبون ليرى المسار نحوه.
    const approaching = {'accepted', 'on_way', 'arrived'};
    if (approaching.contains(request.statusKey)) {
      return pickup ?? dropoff;
    }
    const enRouteToDropoff = {
      'picked_up',
      'in_progress',
      'return_on_way',
      'return_arrived',
    };
    if (enRouteToDropoff.contains(request.statusKey)) {
      // رحلة مفتوحة بلا وجهة: أبقِ التركيز على الكابتن/الانطلاق.
      if (request.isOpenTrip) return pickup;
      return dropoff ?? pickup;
    }
    return pickup ?? dropoff;
  }

  void _popIfTripEnded(TaxiRequest? request) {
    if (_exitAfterTripEnded || !mounted) return;
    if (request == null) return;
    if (!request.isCompleted && !request.isCancelled) return;

    _exitAfterTripEnded = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final completed = request.isCompleted;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(
            completed ? 'اكتملت الرحلة' : 'تم إلغاء الرحلة',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            completed
                ? 'شكراً لاستخدامك تكسي الغيث. يمكنك تقييم الرحلة من سجل الطلبات.'
                : 'تم إنهاء الطلب. يمكنك طلب رحلة جديدة في أي وقت.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'حسناً',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
      if (!mounted) return;
      Navigator.of(context).maybePop();
    });
  }

  String? _driverLocationAge(TaxiRequest req) {
    final updatedAt = req.driverLocationUpdatedAt;
    if (updatedAt == null) return null;
    final age = DateTime.now().difference(updatedAt);
    if (age.inMinutes <= 1) return null;
    if (age.inHours >= 1) {
      return 'آخر تحديث لموقع الكابتن: قبل ${age.inHours} ساعة';
    }
    return 'آخر تحديث لموقع الكابتن: قبل ${age.inMinutes} دقيقة';
  }

  String _statusLabel(String statusKey) {
    switch (statusKey) {
      case 'pending':
      case 'new':
        return _transferred ? 'تم تحويل الرحلة — نبحث عن كابتن آخر' : 'نبحث عن أقرب كابتن';
      case 'accepted':
        return '${TaxiLabels.theCaptain} قبل طلبك';
      case 'on_way':
        return 'الكابتن في الطريق إليك';
      case 'arrived':
        return 'وصل الكابتن إلى موقعك';
      case 'picked_up':
        return 'أنت في الرحلة الآن';
      case 'return_waiting':
        return 'وصلت للبازار — احفظ كود العودة';
      case 'return_on_way':
        return 'الكابتن في طريق العودة إليك';
      case 'return_arrived':
        return 'وصل الكابتن — العودة مجانية';
      case 'completed':
        return 'اكتملت الرحلة';
      case 'cancel_requested':
        return 'بانتظار موافقة الكابتن على الإلغاء';
      default:
        return 'متابعة الرحلة';
    }
  }

  String get _searchHeadline {
    if (_secondsLeft <= 0) return 'انتهت مهلة البحث';
    if (_transferred) return 'تم تحويل رحلتك';
    return 'نبحث عن أقرب كابتن';
  }

  String get _searchSubtitle {
    if (_secondsLeft <= 0) {
      return 'لم نجد كابتن متاحاً خلال الوقت المحدد. يمكنك المحاولة لاحقاً أو إلغاء الطلب.';
    }
    if (_transferred) {
      return 'نبحث عن كابتن آخر على نفس الشاشة. يتقدم الشريط عند الموافقة.';
    }
    return 'هذه شاشة رحلتك. الشريط يتقدم تلقائياً: انتظار ثم موافقة ثم الوصول حتى اكتمال الرحلة.';
  }

  String get _etaLabel {
    if (_secondsLeft <= 0) return 'انتهى';
    final min = _secondsLeft ~/ 60;
    final sec = _secondsLeft % 60;
    return '$min:${sec.toString().padLeft(2, '0')}';
  }

  Color get _progressColor {
    if (_secondsLeft > 120) return AppColors.primary;
    if (_secondsLeft > 60) return AppColors.accent;
    return const Color(0xFFEF4444);
  }

  bool _isSearching(TaxiRequest? request) {
    if (_submitError) return false;
    if (request == null) return true;
    return request.isPending || !request.hasAssignedDriver;
  }

  Future<void> _cancelSearch(TaxiProvider provider) async {
    final request = provider.currentRequest;
    if (request == null || !request.isPending) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    final reason = await showTaxiCancelDialog(context);
    if (reason == null || reason.isEmpty || !mounted) return;

    _timer?.cancel();
    final ok = await provider.cancelRequest(request.id, reason: reason);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            provider.error ?? 'تعذر إلغاء الطلب',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.primaryDark,
        body: Consumer<TaxiProvider>(
          builder: (context, provider, _) {
            final request = provider.currentRequest;
            final pendingRating = provider.tripAwaitingRating;
            final trip = _resolveTripParams(request);
            final searching = _isSearching(request);

            _handleAssignedOrTransfer(request);
            _maybeOpenArrivedChat(request);
            _popIfTripEnded(request);
            _maybeRefreshApproachRoute(request);

            if (pendingRating != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                TaxiRatingNavigation.openIfNeeded(context, pendingRating);
              });
            }

            if (_submitError) {
              return _buildErrorScaffold(provider, trip);
            }

            final pickup = request != null &&
                    request.pickupLat != 0 &&
                    request.pickupLng != 0
                ? LatLng(
                    request.isInReturnPhase
                        ? request.dropoffLat
                        : request.pickupLat,
                    request.isInReturnPhase
                        ? request.dropoffLng
                        : request.pickupLng,
                  )
                : (trip != null && trip.pickupLat != 0
                    ? LatLng(trip.pickupLat, trip.pickupLng)
                    : null);
            final dropoff = request != null
                ? (request.isInReturnPhase &&
                        request.returnDestinationLat.abs() > 0.001
                    ? LatLng(
                        request.returnDestinationLat,
                        request.returnDestinationLng,
                      )
                    : (request.dropoffLat != 0 && request.dropoffLng != 0
                        ? LatLng(request.dropoffLat, request.dropoffLng)
                        : null))
                : (trip != null && trip.dropoffLat != 0
                    ? LatLng(trip.dropoffLat, trip.dropoffLng)
                    : null);
            final driverLoc = request?.hasDriverLocation == true
                ? LatLng(request!.driverLat!, request.driverLng!)
                : null;

            final waypoints = request?.waypoints ?? trip?.waypoints ?? const <TaxiWaypoint>[];
            final followDriver = !searching &&
                request != null &&
                request.hasAssignedDriver &&
                request.statusKey != 'completed' &&
                request.statusKey != 'cancelled';
            final followFocus = _mapFollowFocus(request, pickup, dropoff);

            return Stack(
              children: [
                Positioned.fill(
                  child: TaxiMapWidget(
                    pickupLocation: pickup,
                    dropoffLocation: dropoff,
                    waypoints: waypoints
                        .where((w) => w.lat != 0 && w.lng != 0)
                        .map((w) => LatLng(w.lat, w.lng))
                        .toList(),
                    routePoints: _routePoints,
                    driverLocation: driverLoc,
                    followDriver: followDriver,
                    followFocusLocation: followFocus,
                    zoom: 14,
                    dropoffDraggable: false,
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.12),
                            Colors.transparent,
                            AppColors.primaryDark.withValues(alpha: 0.45),
                          ],
                          stops: const [0, 0.42, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                if (searching)
                  const Align(
                    alignment: Alignment(0, -0.18),
                    child: TaxiWaitingCarLottie(size: 220),
                  ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 8,
                  left: 16,
                  right: 16,
                  child: Column(
                    children: [
                      _buildTopBar(searching, provider),
                    ],
                  ),
                ),
                if (request != null &&
                    request.isOpenTrip &&
                    request.isPickedUp)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 64,
                    left: 16,
                    right: 16,
                    child: TaxiOpenTripMeter(
                      request: request,
                      layout: TaxiOpenTripMeterLayout.hud,
                    ),
                  ),
                Positioned.fill(
                  child: DraggableScrollableSheet(
                    key: ValueKey(searching ? 'search' : 'track'),
                    initialChildSize: searching
                        ? 0.56
                        : (request != null &&
                                request.isOpenTrip &&
                                request.isPickedUp
                            ? 0.40
                            : 0.32),
                    minChildSize: searching ? 0.42 : 0.22,
                    maxChildSize: 0.88,
                    builder: (context, scrollController) {
                      final bottomInset =
                          MediaQuery.paddingOf(context).bottom;
                      return Container(
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(28),
                            topRight: Radius.circular(28),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x1A000000),
                              blurRadius: 30,
                              offset: Offset(0, -8),
                            ),
                          ],
                        ),
                        child: searching
                            ? Column(
                                children: [
                                  Expanded(
                                    child: ListView(
                                      controller: scrollController,
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        8,
                                        16,
                                        4,
                                      ),
                                      children: _searchSheetChildren(
                                        request,
                                        trip,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      8 + bottomInset,
                                    ),
                                    child: _searchActionButtons(
                                      provider,
                                      request,
                                    ),
                                  ),
                                ],
                              )
                            : ListView(
                                controller: scrollController,
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  12,
                                  20,
                                  24,
                                ),
                                children:
                                    _trackingSheetChildren(request),
                              ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(bool searching, TaxiProvider provider) {
    return Row(
      children: [
        IconButton.filled(
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.textPrimary,
          ),
          onPressed: () {
            if (searching) {
              _cancelSearch(provider);
            } else {
              Navigator.of(context).pop();
            }
          },
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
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
        const SizedBox(width: 48),
      ],
    );
  }

  List<Widget> _searchSheetChildren(
    TaxiRequest? request,
    TaxiTripCreateParams? trip,
  ) {
    final fare = request != null && !request.isOpenTrip
        ? request.fare
        : (trip?.confirmedFare ?? 0);
    final bumpCount = request?.hurryBumpCount ?? 0;
    final bumpStep = request?.hurryBumpStep ?? 1000;
    final tripLabel = trip == null
        ? null
        : (trip.isRoundTrip ? 'ذهاب وعودة' : 'ذهاب فقط');
    final typeLabel =
        trip == null ? null : TaxiTypeX.fromApiName(trip.taxiType).labelAr;
    final km = trip?.billedDistanceKm ?? request?.billedDistanceKm ?? 0;
    final kmLabel = km <= 0
        ? null
        : (km >= 10 ? '${km.round()} كم' : '${km.toStringAsFixed(1)} كم');
    final metaParts = <String>[
      if (tripLabel != null && typeLabel != null) '$tripLabel · $typeLabel',
      if (kmLabel != null) kmLabel,
    ];

    return [
      Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: const Color(0xFFD0D5DD),
            borderRadius: BorderRadius.circular(99),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.4),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _searchHeadline,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
                height: 1.25,
              ),
            ),
          ),
          if (trip != null) ...[
            const SizedBox(width: 8),
            _timerChip(compact: true),
          ],
        ],
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            fare > 0 ? fare.toLocaleString() : '—',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: bumpCount > 0 ? AppColors.accentDark : AppColors.primary,
              height: 1,
            ),
          ),
          if (fare > 0) ...[
            const SizedBox(width: 4),
            const Text(
              'د.ع',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (bumpCount > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '+${(bumpCount * bumpStep).toLocaleString()}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.accentDark,
                ),
              ),
            ),
          ],
          const Spacer(),
          if (_nearbyCount >= 0)
            Text(
              _nearbyCount > 0
                  ? '$_nearbyCount كابتن قريب'
                  : 'لا كابتن قريب',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _nearbyCount > 0
                    ? AppColors.success
                    : const Color(0xFFB45309),
              ),
            ),
        ],
      ),
      if (metaParts.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          metaParts.join('  ·  '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
      ],
      if (trip != null || request != null) ...[
        const SizedBox(height: 8),
        _searchRouteCard(
          pickup: (request?.pickupAddress ?? trip?.pickupAddress ?? '').trim(),
          dropoff:
              (request?.dropoffAddress ?? trip?.dropoffAddress ?? '').trim(),
          isOpen: request?.isOpenTrip == true || trip?.tripMode == 'open',
        ),
      ],
    ];
  }

  Widget _searchActionButtons(
    TaxiProvider provider,
    TaxiRequest? request,
  ) {
    final bumpStep = request?.hurryBumpStep ?? 1000;
    final canHurry = request != null &&
        request.canHurryBumpFare &&
        !request.isOpenTrip;

    if (!canHurry) {
      return SizedBox(
        width: double.infinity,
        height: 44,
        child: OutlinedButton(
          onPressed: () => _cancelSearch(provider),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: const BorderSide(color: Color(0xFFF3B4B4), width: 1.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text(
            'إلغاء الطلب',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 46,
            child: Material(
              color: AppColors.error,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: (_hurryBusy || provider.isLoading)
                    ? null
                    : () => _bumpHurryFare(provider, request),
                borderRadius: BorderRadius.circular(14),
                child: Center(
                  child: _hurryBusy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'أنا مستعجل',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '+${bumpStep.toLocaleString()}',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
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
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: () => _cancelSearch(provider),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(
                  color: Color(0xFFF3B4B4),
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'إلغاء الطلب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _searchRouteCard({
    required String pickup,
    required String dropoff,
    required bool isOpen,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.scaffold,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4EAEC)),
      ),
      child: Column(
        children: [
          _searchRouteStop(
            label: 'من',
            place: pickup.isEmpty ? 'موقع الانطلاق' : pickup,
            color: AppColors.primary,
          ),
          if (!isOpen) ...[
            const SizedBox(height: 6),
            _searchRouteStop(
              label: 'إلى',
              place: dropoff.isEmpty ? 'الوجهة' : dropoff,
              color: AppColors.accent,
            ),
          ],
        ],
      ),
    );
  }

  Widget _searchRouteStop({
    required String label,
    required String place,
    required Color color,
  }) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$label · ',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        Expanded(
          child: Text(
            place,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _bumpHurryFare(
    TaxiProvider provider,
    TaxiRequest request,
  ) async {
    if (_hurryBusy || !request.canHurryBumpFare) return;
    setState(() => _hurryBusy = true);
    final ok = await provider.bumpHurryFare(request.id);
    if (!mounted) return;
    setState(() => _hurryBusy = false);
    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      final fare = provider.currentRequest?.fare ?? request.fare;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'تم رفع الأجرة إلى $fare د.ع',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            provider.error ?? 'تعذر رفع الأجرة',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  Widget _timerChip({bool compact = false}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 12,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: _progressColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _etaLabel,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _tripCard(
    TaxiTripCreateParams p, {
    int? fareOverride,
    int hurryBumpCount = 0,
  }) {
    final eta = TaxiDistanceCalculator.estimateDrivingDurationSeconds(
      p.billedDistanceKm,
    );
    final etaLabel = TaxiDistanceCalculator.formatDrivingDurationAr(eta);
    final tripLabel = p.isRoundTrip ? 'ذهاب وعودة' : 'ذهاب فقط';
    final typeLabel = TaxiTypeX.fromApiName(p.taxiType).labelAr;
    final km = p.billedDistanceKm;
    final kmLabel = km >= 10 ? '${km.round()} كم' : '${km.toStringAsFixed(1)} كم';
    final fareValue = fareOverride ?? p.confirmedFare;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEEF2F4)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$tripLabel · $typeLabel',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
              if (hurryBumpCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1E6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'مستعجل ×$hurryBumpCount',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFC05621),
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                p.tripMode == 'open'
                    ? 'بالعداد'
                    : '${fareValue.toLocaleString()} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _infoRow(Icons.trip_origin, p.pickupAddress),
          const SizedBox(height: 6),
          _infoRow(Icons.location_on, p.dropoffAddress),
          const SizedBox(height: 8),
          const Divider(height: 1, color: Color(0xFFEEEEEE)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '≈ $etaLabel',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF667085),
                ),
              ),
              if (km > 0)
                Text(
                  kmLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF667085),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: icon == Icons.location_on
              ? const Color(0xFFEF4444)
              : AppColors.accent,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: Colors.black87,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildErrorScaffold(TaxiProvider provider, TaxiTripCreateParams? trip) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 16),
              ),
              if (trip != null) ...[
                const SizedBox(height: 20),
                _tripCard(trip),
              ],
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _submitRequest,
                icon: const Icon(Icons.refresh),
                label: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(fontFamily: 'Cairo'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _trackingSheetChildren(TaxiRequest? request) {
    if (request == null) return const [];
    final statusKey = request.statusKey;
    final showBanner = !request.isOpenTrip &&
        (request.hasLiveEta ||
            statusKey == 'arrived' ||
            statusKey == 'return_waiting' ||
            statusKey == 'return_arrived');

    String bannerText = '';
    IconData bannerIcon = Icons.schedule;
    if (statusKey == 'arrived') {
      bannerText = 'وصل الكابتن إلى موقعك وهو بانتظارك';
      bannerIcon = Icons.check_circle_rounded;
    } else if (statusKey == 'return_waiting') {
      final code = (request.tripCode ?? '').trim();
      if (request.outboundHalfDue == 0) {
        bannerText = code.isNotEmpty
            ? 'العودة مجانية — الكود $code حتى 2 صباحاً'
            : 'العودة مجانية حتى 2 صباحاً';
      } else {
        bannerText =
            'ادفع ${request.outboundHalfDue} د.ع · العودة مجانية حتى 2 صباحاً';
      }
      bannerIcon = Icons.pin_rounded;
    } else if (statusKey == 'return_arrived') {
      bannerText = 'العودة مجانية — اكتملت تقريباً';
      bannerIcon = Icons.check_circle_rounded;
    } else if (statusKey == 'picked_up') {
      bannerText = 'الوصول للوجهة خلال ${request.liveEtaLabelAr}';
      bannerIcon = Icons.navigation_rounded;
    } else if (request.hasLiveEta) {
      bannerText = 'وصول الكابتن خلال ${request.liveEtaLabelAr}';
    }

    return [
      Center(
        child: Container(
          width: 48,
          height: 6,
          decoration: BoxDecoration(
            color: const Color(0xFFCFC4C5),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            _statusLabel(request.statusKey),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      TaxiTripStageStrip(statusKey: request.statusKey),
      if (taxiCustomerNextHint(request).isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          taxiCustomerNextHint(request),
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
      ],
      const SizedBox(height: 12),
      if (request.isOpenTrip && request.isPickedUp) ...[
        TaxiOpenTripMeter(request: request),
        const SizedBox(height: 12),
      ],
      Row(
        children: [
          TaxiPartyAvatar(
            photoUrl: request.driverPhoto,
            displayName: request.driverName ?? TaxiLabels.theCaptain,
            radius: 26,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.driverName ?? TaxiLabels.theCaptain,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (request.driverRating > 0) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.star_rounded,
                          color: Color(0xFFF59E0B), size: 16),
                      const SizedBox(width: 3),
                      Text(
                        request.driverRatingCount > 0
                            ? '${request.driverRating} (${request.driverRatingCount})'
                            : '${request.driverRating}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (request.plateNumberDisplay.isNotEmpty)
            TaxiPlateBadge(plateNumber: request.plateNumberDisplay),
        ],
      ),
      if (request.hasDriverLocation && _driverLocationAge(request) != null) ...[
        const SizedBox(height: 8),
        Text(
          _driverLocationAge(request)!,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.orange.shade700,
          ),
        ),
      ],
      const SizedBox(height: 10),
      TaxiPartyContactButtons(
        requestId: request.id,
        otherPartyName: TaxiLabels.captainTitle(request.driverName),
        externalPhone: request.driverPhone,
        chatLabel: 'مراسلة',
        callLabel: 'اتصال',
        halfSheetChat: request.statusKey == 'arrived',
      ),
      if (!request.hasDriverLocation) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Text(
            'جاري تحديث موقع الكابتن...',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.orange),
          ),
        ),
      ],
      if (_routeIsApproximate && !_routeLoading) ...[
        const SizedBox(height: 10),
        const Text(
          'المسار تقريبي — تعذّر جلب مسار القيادة الدقيق',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
        ),
      ],
      const SizedBox(height: 16),
      if (showBanner && bannerText.isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(bannerIcon, color: AppColors.primary, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  bannerText,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (!request.isOpenTrip) ...[
        _TripTimeline(
          pickupAddress: request.pickupAddress,
          dropoffAddress: request.dropoffAddress,
          stopWaitLabel: request.waypoints.isNotEmpty
              ? TaxiStopWaitOptions.durationBadge(request.waitingMinutes)
              : '',
        ),
        const SizedBox(height: 12),
      ],
      if (request.hasCarImage) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: AppImage(
              imageData: request.carImage,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F3F3),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.directions_car_filled_rounded, color: AppColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                request.vehicleModelDisplay,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              request.isOpenTrip
                  ? 'عداد'
                  : request.isBazaarDelivery
                      ? '${request.fare} د.ع + عودة مجانية'
                      : '${request.fare} د.ع',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
      if (request.isBazaarDelivery &&
          (request.tripCode ?? '').trim().isNotEmpty &&
          (request.isReturnWaiting ||
              request.isPickedUp ||
              request.isInReturnPhase)) ...[
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              const Text(
                'كود العودة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                request.tripCode!.trim(),
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 8,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
      if (request.canCustomerCancel ||
          request.canCustomerCompleteTrip ||
          request.canCustomerStartMeter) ...[
        const SizedBox(height: 14),
        TaxiCustomerTripActions(
          request: request,
          onTripEnded: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
        ),
      ],
    ];
  }
}

class _TripTimeline extends StatelessWidget {
  final String pickupAddress;
  final String dropoffAddress;
  final String stopWaitLabel;

  const _TripTimeline({
    required this.pickupAddress,
    required this.dropoffAddress,
    this.stopWaitLabel = '',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Column(
            children: [
              const Icon(Icons.location_on_rounded, size: 20, color: Color(0xFF22C55E)),
              Container(
                width: 2,
                height: 24,
                margin: const EdgeInsets.symmetric(vertical: 3),
                color: AppColors.accent.withValues(alpha: 0.5),
              ),
              const Icon(Icons.location_on_rounded, size: 20, color: AppColors.accent),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pickupAddress.trim().isNotEmpty ? pickupAddress : 'غير محدد',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                dropoffAddress.trim().isNotEmpty ? dropoffAddress : 'غير محدد',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (stopWaitLabel.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  stopWaitLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB45309),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
