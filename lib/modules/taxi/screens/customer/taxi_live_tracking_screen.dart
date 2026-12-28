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
import '../../../../widgets/app_image.dart';
import '../../services/taxi_places_service.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_rating_navigation.dart';
import '../../widgets/taxi_captain_progress.dart';
import '../../widgets/taxi_customer_trip_actions.dart';
import '../../widgets/taxi_cancel_dialog.dart';
import '../../widgets/taxi_image_viewer.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_open_trip_meter.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_party_contact_buttons.dart';
import '../../widgets/taxi_trip_chat_sheet.dart';
import '../../widgets/taxi_search_waiting_panel.dart';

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
  Timer? _locationFreshnessTimer;
  int _secondsLeft = 300;
  bool _submitted = false;
  bool _submitError = false;
  String _errorMessage = '';
  Map<int, int> _nearbyCounts = {};
  bool _nearbyCountInFlight = false;
  int _nearbyCountGeneration = 0;
  TaxiTripCreateParams? _tripSnapshot;
  String? _trackedRequestId;
  String? _ratingNavigationRequestId;
  bool _hurryBusy = false;
  /// زر «تتبع الكابتن» — الكاميرا تلاحق علامة السيارة ما دام مفعّلاً.
  bool _followDriverEnabled = true;
  /// مرجع حساب شريط تقدم الكابتن (يُعاد ضبطه عند كل مرحلة).
  String? _progressLegKey;
  double _progressMaxKm = 0;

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
      _locationFreshnessTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) {
          if (!mounted) return;
          final request = context.read<TaxiProvider>().currentRequest;
          if (request != null && request.hasDriverLocation &&
              !request.hasFreshDriverLocation) {
            setState(() {});
          }
        },
      );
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
    _locationFreshnessTimer?.cancel();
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
    final inReturnLeg = request != null &&
        const {'return_on_way', 'return_arrived'}.contains(status);
    final inTripToDropoff = request != null &&
        const {'picked_up', 'in_progress'}.contains(status);
    final returnDest = request != null &&
            request.returnDestinationLat.abs() > 0.001 &&
            request.returnDestinationLng.abs() > 0.001
        ? LatLng(
            request.returnDestinationLat,
            request.returnDestinationLng,
          )
        : pickup;

    LatLng? from;
    LatLng? to;
    String phase;

    if (approachingCustomer && pickup != null) {
      // قدوم الكابتن إلى الزبون: مسار من موقع الكابتن الحي → نقطة الانطلاق.
      if (request.hasFreshDriverLocation) {
        from = LatLng(request.driverLat!, request.driverLng!);
      } else {
        from = null;
      }
      to = pickup;
      phase = 'approach';
    } else if (inReturnLeg && returnDest != null) {
      // ذهاب وعودة: مسار العودة → نقطة انطلاق الزبون.
      if (request.hasFreshDriverLocation) {
        from = LatLng(request.driverLat!, request.driverLng!);
      } else if (dropoff != null) {
        from = dropoff;
      }
      to = returnDest;
      phase = 'return';
    } else if (inTripToDropoff && dropoff != null) {
      // بعد الصعود: مسار نحو الوجهة (إن وُجدت).
      if (request.hasFreshDriverLocation) {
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

    if (from == null) {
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
    if (!request.hasFreshDriverLocation) return;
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
    _nearbyCountGeneration++;
    _nearbyCountInFlight = false;
    _nearbyCounts = {};
    _loadNearbyCount();
    _nearbyTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && !_sawAssignedDriver) _loadNearbyCount();
    });
  }

  Future<void> _loadNearbyCount() async {
    if (_nearbyCountInFlight) return;
    final params = _resolveTripParams(
      context.read<TaxiProvider>().currentRequest,
    );
    if (params == null || params.pickupLat == 0 || params.pickupLng == 0) {
      return;
    }
    final generation = _nearbyCountGeneration;
    _nearbyCountInFlight = true;
    try {
      final counts = await context.read<TaxiProvider>().getNearbyDriverCounts(
            lat: params.pickupLat,
            lng: params.pickupLng,
            taxiType: params.taxiType,
          );
      if (mounted &&
          !_sawAssignedDriver &&
          generation == _nearbyCountGeneration) {
        setState(() => _nearbyCounts = counts);
      }
    } finally {
      if (generation == _nearbyCountGeneration) {
        _nearbyCountInFlight = false;
      }
    }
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
      _trackedRequestId = request.id;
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
                ? 'شكراً لأستخدامك تكسي الغيث. يمكنك تقييم الرحلة من سجل الطلبات.'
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

  String get _searchHeadline {
    if (_secondsLeft <= 0) return 'انتهت مهلة البحث';
    if (_transferred) return 'تم تحويل رحلتك';
    return 'جار البحث عن أقرب كابتن لك';
  }

  String get _searchSubtitle {
    if (_secondsLeft <= 0) {
      return 'لم نجد كابتن متاحاً خلال الوقت المحدد. يمكنك المحاولة لاحقاً أو إلغاء الطلب.';
    }
    if (_transferred) {
      return 'نبحث عن كابتن آخر على نفس الشاشة. يتقدم الشريط عند الموافقة.';
    }
    return 'شكراً لانتظاركم';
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
            if (request != null) _trackedRequestId = request.id;
            final trip = _resolveTripParams(request);
            final searching = _isSearching(request);

            _handleAssignedOrTransfer(request);
            _maybeOpenArrivedChat(request);
            _popIfTripEnded(request);
            _maybeRefreshApproachRoute(request);

            if (pendingRating != null &&
                _ratingNavigationRequestId != pendingRating.id) {
              _ratingNavigationRequestId = pendingRating.id;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                unawaited(
                  TaxiRatingNavigation.openIfNeeded(context, pendingRating)
                      .then((_) {
                    if (!mounted || !context.mounted) return;
                    _ratingNavigationRequestId = null;
                    if (_trackedRequestId == pendingRating.id &&
                        provider.currentRequest == null &&
                        provider.tripAwaitingRating == null &&
                        ModalRoute.of(context)?.isCurrent == true) {
                      Navigator.of(context).maybePop();
                    }
                  }),
                );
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
            final driverLoc = request?.hasFreshDriverLocation == true
                ? LatLng(request!.driverLat!, request.driverLng!)
                : null;

            final waypoints = request?.waypoints ?? trip?.waypoints ?? const <TaxiWaypoint>[];
            final followDriver = _followDriverEnabled &&
                !searching &&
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
                // زر «تتبع الكابتن» — يثبّت الكاميرا على علامة السيارة.
                if (!searching &&
                    request != null &&
                    request.hasAssignedDriver &&
                    !request.isCompleted &&
                    !request.isCancelled)
                  Positioned(
                    left: 14,
                    bottom: MediaQuery.of(context).size.height *
                            ((request.isOpenTrip && request.isPickedUp)
                                ? 0.42
                                : 0.48) +
                        12,
                    child: GestureDetector(
                      onTap: () => setState(
                        () => _followDriverEnabled = !_followDriverEnabled,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _followDriverEnabled
                              ? AppColors.primary
                              : Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: _followDriverEnabled
                                  ? AppColors.primary.withValues(alpha: 0.45)
                                  : Colors.black.withValues(alpha: 0.18),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.gps_fixed_rounded,
                              size: 16,
                              color: _followDriverEnabled
                                  ? Colors.white
                                  : const Color(0xFF17300E),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'تتبع الكابتن',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: _followDriverEnabled
                                    ? Colors.white
                                    : const Color(0xFF17300E),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (searching)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _buildSearchWaitingSheet(
                      provider: provider,
                      request: request,
                      trip: trip,
                    ),
                  )
                else
                  Positioned.fill(
                    child: DraggableScrollableSheet(
                      key: const ValueKey('track'),
                      initialChildSize: request != null &&
                              request.isOpenTrip &&
                              request.isPickedUp
                          ? 0.42
                          : 0.48,
                      minChildSize: 0.36,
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
                          child: ListView(
                            controller: scrollController,
                            padding: EdgeInsets.fromLTRB(
                              16,
                              8,
                              16,
                              12 + bottomInset,
                            ),
                            children: _trackingSheetChildren(request),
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
    final request = provider.currentRequest;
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
        if (!searching &&
            request != null &&
            request.hasAssignedDriver)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.circle, size: 8, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  request.statusLabelAr,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF17300E),
                  ),
                ),
                if (request.hasLiveEta) ...[
                  const SizedBox(width: 6),
                  Text(
                    '≈ ${request.liveEtaLabelAr}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ],
            ),
          )
        else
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
                  'تكسي الغيث',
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

  Widget _buildSearchWaitingSheet({
    required TaxiProvider provider,
    required TaxiRequest? request,
    required TaxiTripCreateParams? trip,
  }) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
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
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _searchWaitingPanel(request, trip),
            const SizedBox(height: 8),
            _searchActionButtons(provider, request),
          ],
        ),
      ),
    );
  }

  Widget _searchWaitingPanel(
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
    final taxiType =
        request?.taxiType ?? TaxiTypeX.fromApiName(trip?.taxiType);
    return TaxiSearchWaitingPanel(
      headline: _searchHeadline,
      subtitle: _searchSubtitle,
      fare: fare,
      bumpCount: bumpCount,
      bumpStep: bumpStep,
      nearbyCounts: _nearbyCounts,
      secondsLeft: _secondsLeft,
      searchTimeoutSeconds: _searchTimeoutSeconds,
      progressColor: _progressColor,
      timerLabel: _etaLabel,
      pickup: (request?.pickupAddress ?? trip?.pickupAddress ?? '').trim(),
      dropoff: (request?.dropoffAddress ?? trip?.dropoffAddress ?? '').trim(),
      isOpenTrip: request?.isOpenTrip == true || trip?.tripMode == 'open',
      tripLabel: tripLabel,
      typeLabel: typeLabel,
      kmLabel: kmLabel,
      createdAt: request?.createdAt,
      taxiType: taxiType,
    );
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
        height: 42,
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
          child: SizedBox(
            height: 42,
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
          child: SizedBox(
            height: 42,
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
    // بانر معلومات البازار فقط (دفع نصف الذهاب / كود العودة المجانية).
    String bannerText = '';
    if (request.isBazaarDelivery) {
      final code = (request.tripCode ?? '').trim();
      if (request.statusKey == 'return_waiting') {
        bannerText = request.outboundHalfDue == 0
            ? (code.isNotEmpty
                ? 'العودة مجانية — الكود $code حتى 2 صباحاً'
                : 'العودة مجانية حتى 2 صباحاً')
            : 'ادفع ${request.outboundHalfDue} د.ع · العودة مجانية حتى 2 صباحاً';
      } else if (request.statusKey == 'return_on_way') {
        bannerText = 'الكابتن في طريق العودة إليك';
      } else if (request.statusKey == 'return_arrived') {
        bannerText = 'العودة مجانية — اكتملت تقريباً';
      }
    }

    final fareLabel = request.isOpenTrip
        ? 'عداد'
        : request.isBazaarDelivery
            ? '${request.fare} د.ع + عودة مجانية'
            : '${request.fare} د.ع';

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
      if (_captainProgressWidget(request) != null) ...[
        _captainProgressWidget(request)!,
        const SizedBox(height: 9),
      ],
      if (bannerText.isNotEmpty) ...[
        _trackingBanner(bannerText, _TrackingBannerTone.info),
        const SizedBox(height: 9),
      ],
      if (request.isOpenTrip && request.isPickedUp) ...[
        TaxiOpenTripMeter(request: request),
        const SizedBox(height: 9),
      ],
      // ===== هوية الكابتن والسيارة — صور تُنقر للتكبير =====
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 11, child: _driverIdentityCard(request)),
          const SizedBox(width: 10),
          Expanded(flex: 9, child: _carCard(request)),
        ],
      ),
      if (request.plateNumberDisplay.isNotEmpty) ...[
        const SizedBox(height: 9),
        _plateBar(request),
      ],
      if (request.hasDriverLocation && _driverLocationAge(request) != null) ...[
        const SizedBox(height: 6),
        Text(
          _driverLocationAge(request)!,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFFB45309),
          ),
        ),
      ],
      const SizedBox(height: 8),
      TaxiPartyContactButtons(
        requestId: request.id,
        otherPartyName: TaxiLabels.captainTitle(request.driverName),
        externalPhone: request.driverPhone,
        chatLabel: 'مراسلة',
        callLabel: 'اتصال',
        halfSheetChat: request.statusKey == 'arrived',
        whatsappMessage:
            'مرحباً ${TaxiLabels.captainTitle(request.driverName)}، أنا زبون رحلة تكسي في تطبيق الغيث.',
      ),
      if (!request.hasFreshDriverLocation) ...[
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4E5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF5D5A0)),
          ),
          child: const Text(
            'موقع الكابتن غير متاح الآن. سيظهر عند وصول تحديث جديد.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFFB45309),
            ),
          ),
        ),
      ],
      if (_routeIsApproximate && !_routeLoading) ...[
        const SizedBox(height: 6),
        const Text(
          'المسار تقريبي — تعذّر جلب مسار القيادة الدقيق',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF555555),
          ),
        ),
      ],
      if (!request.isOpenTrip) ...[
        const SizedBox(height: 8),
        _tripStrip(request, fareLabel),
      ],
      if (request.isBazaarDelivery &&
          (request.tripCode ?? '').trim().isNotEmpty &&
          (request.isReturnWaiting ||
              request.isPickedUp ||
              request.isInReturnPhase)) ...[
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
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
              const SizedBox(height: 2),
              Text(
                request.tripCode!.trim(),
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
      if (request.isOpenTrip) ...[
        const SizedBox(height: 8),
        _tripStrip(request, fareLabel),
      ],
      if (request.canCustomerCancel ||
          request.canCustomerCompleteTrip ||
          request.canCustomerStartMeter) ...[
        const SizedBox(height: 10),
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

  /// شريط تقدم الكابتن: قدوماً للزبون أو متجهاً للوجهة/العودة.
  Widget? _captainProgressWidget(TaxiRequest request) {
    if (!request.hasAssignedDriver) return null;
    final s = request.statusKey;
    String? label;
    String endLabel = 'الوجهة';
    double? p;
    LatLng? target;

    if (s == 'accepted' || s == 'on_way') {
      label = 'الكابتن في الطريق إليك';
      endLabel = 'موقعك';
      if (request.pickupLat != 0 && request.pickupLng != 0) {
        target = LatLng(request.pickupLat, request.pickupLng);
      }
    } else if (s == 'arrived') {
      label = 'وصل الكابتن إلى موقعك — بانتظارك';
      endLabel = 'موقعك';
      p = 1;
    } else if (!request.isOpenTrip &&
        (s == 'picked_up' || s == 'in_progress')) {
      label = request.isRoundTrip
          ? 'في الطريق إلى الوجهة — بعدها العودة'
          : 'أنت في الطريق إلى الوجهة';
      if (request.dropoffLat != 0 && request.dropoffLng != 0) {
        target = LatLng(request.dropoffLat, request.dropoffLng);
      }
    } else if (s == 'return_waiting') {
      label = 'وصلت للوجهة — بانتظار بدء العودة';
      p = 1;
    } else if (s == 'return_on_way') {
      label = 'الكابتن في طريق العودة';
      if (request.returnDestinationLat.abs() > 0.001) {
        target = LatLng(
          request.returnDestinationLat,
          request.returnDestinationLng,
        );
      }
      endLabel = 'الانطلاق';
    } else if (s == 'return_arrived') {
      label = 'وصل لنقطة الانطلاق';
      p = 1;
    } else {
      return null;
    }

    if (p == null) {
      if (target == null) {
        p = 0.5;
      } else if (request.hasDriverLocation) {
        final remaining = TaxiDistanceCalculator.calculateDistance(
          request.driverLat!,
          request.driverLng!,
          target.latitude,
          target.longitude,
        );
        final leg = (s == 'return_on_way')
            ? 'return'
            : (const {'accepted', 'on_way'}.contains(s) ? 'approach' : 'dest');
        if (_progressLegKey != leg) {
          _progressLegKey = leg;
          _progressMaxKm = remaining;
        }
        if (remaining > _progressMaxKm) _progressMaxKm = remaining;
        p = _progressMaxKm <= 0
            ? 0.9
            : (1 - remaining / _progressMaxKm).clamp(0.08, 0.97);
      } else {
        p = 0.12;
      }
    }

    return TaxiCaptainProgress(
      progress: p,
      label: label,
      endLabel: endLabel,
      etaLabel: request.hasLiveEta ? '≈ ${request.liveEtaLabelAr}' : null,
    );
  }

  /// بطاقة هوية الكابتن — صورة كبيرة قابلة للتكبير + اسم وتقييم.
  Widget _driverIdentityCard(TaxiRequest request) {
    final name = request.driverName ?? TaxiLabels.theCaptain;
    final photo = request.driverPhoto?.trim() ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAF4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE3EEDB), width: 1.5),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: photo.isEmpty
                ? null
                : () => TaxiImageViewer.open(
                      context,
                      imageData: photo,
                      title: name,
                      subtitle: 'كابتن معتمد',
                    ),
            child: Stack(
              children: [
                TaxiPartyAvatar(
                  photoUrl: request.driverPhoto,
                  displayName: name,
                  radius: 32,
                ),
                const Positioned(
                  left: 0,
                  bottom: 0,
                  child: _VerifiedBadge(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF17300E),
                    height: 1.3,
                  ),
                ),
                const Text(
                  'كابتن معتمد',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF7A8B72),
                  ),
                ),
                if (request.driverRating > 0) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.star_rounded,
                          color: Color(0xFFF2A93B), size: 14),
                      const SizedBox(width: 3),
                      Text(
                        '${request.driverRating}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF555555),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// بطاقة السيارة — صورة قابلة للتكبير + الموديل.
  Widget _carCard(TaxiRequest request) {
    final carImg = request.carImage?.trim() ?? '';
    final subtitle = [
      if (request.vehicleModelDisplay.isNotEmpty) request.vehicleModelDisplay,
      if (request.plateNumberDisplay.isNotEmpty)
        'لوحة ${request.plateNumberDisplay}',
    ].join(' · ');
    return GestureDetector(
      onTap: carImg.isEmpty
          ? null
          : () => TaxiImageViewer.open(
                context,
                imageData: carImg,
                title: 'سيارة الكابتن',
                subtitle: subtitle.isEmpty ? null : subtitle,
              ),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: const Color(0xFFF7FAF4),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE3EEDB), width: 1.5),
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 56,
                width: double.infinity,
                child: carImg.isNotEmpty
                    ? AppImage(
                        imageData: carImg,
                        width: 160,
                        height: 56,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        color: const Color(0xFFE4ECE0),
                        child: const Icon(
                          Icons.directions_car_rounded,
                          color: Color(0xFF8AA37C),
                          size: 30,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              request.vehicleModelDisplay,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFF17300E),
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// لوحة رقم السيارة بشكل لوحة عراقية بارزة.
  Widget _plateBar(TaxiRequest request) {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1A1A1A), width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Row(
          children: [
            Expanded(
              child: Center(
                child: Text(
                  request.plateNumberDisplay,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF111111),
                    letterSpacing: 3,
                    height: 1.1,
                  ),
                ),
              ),
            ),
            Container(
              color: const Color(0xFF1A1A1A),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'رقم',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFBBBBBB),
                        height: 1.2,
                      ),
                    ),
                    Text(
                      'اللوحة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شريط الوجهة والأجرة — بدل بطاقة المسار وشريط الموديل القديمَين.
  Widget _tripStrip(TaxiRequest request, String fareLabel) {
    final dest = request.isInReturnPhase
        ? 'نقطة الانطلاق (العودة)'
        : (request.dropoffAddress.trim().isEmpty
            ? 'الوجهة'
            : request.dropoffAddress.trim());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8F7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD5DDD0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الوجهة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8A9785),
                  ),
                ),
                Text(
                  dest,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF17300E),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 30, color: const Color(0xFFE2E8DD)),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'الأجرة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF8A9785),
                ),
              ),
              Text(
                fareLabel,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _trackingBanner(String text, _TrackingBannerTone tone) {
    final Color bg;
    final Color fg;
    final Color border;
    switch (tone) {
      case _TrackingBannerTone.warn:
        bg = AppColors.accent.withValues(alpha: 0.14);
        fg = AppColors.accentDark;
        border = AppColors.accent.withValues(alpha: 0.35);
      case _TrackingBannerTone.ok:
        bg = AppColors.success.withValues(alpha: 0.10);
        fg = AppColors.success;
        border = AppColors.success.withValues(alpha: 0.22);
      case _TrackingBannerTone.info:
        bg = AppColors.primary.withValues(alpha: 0.08);
        fg = AppColors.primaryDark;
        border = AppColors.primary.withValues(alpha: 0.15);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: fg,
          height: 1.45,
        ),
      ),
    );
  }
}

enum _TrackingBannerTone { info, warn, ok }

/// شارة «موثّق» الخضراء على صورة الكابتن.
class _VerifiedBadge extends StatelessWidget {
  const _VerifiedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: const Icon(
        Icons.check_rounded,
        size: 11,
        color: Colors.white,
      ),
    );
  }
}
