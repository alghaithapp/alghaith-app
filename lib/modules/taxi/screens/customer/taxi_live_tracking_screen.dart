import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../providers/taxi_provider.dart';
import '../../models/taxi_request.dart';
import '../../services/taxi_places_service.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_stop_wait_options.dart';
import '../../utils/taxi_rating_navigation.dart';
import '../../widgets/taxi_customer_trip_actions.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_party_contact_buttons.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_open_trip_meter.dart';
import '../../widgets/taxi_plate_badge.dart';
import '../../../../widgets/app_image.dart';
import 'taxi_waiting_screen.dart';

/// شاشة التتبع المباشر — خريطة حقيقية + موقع السائق + ETA حي.
class TaxiLiveTrackingScreen extends StatefulWidget {
  const TaxiLiveTrackingScreen({super.key});

  @override
  State<TaxiLiveTrackingScreen> createState() =>
      _TaxiLiveTrackingScreenState();
}

class _TaxiLiveTrackingScreenState extends State<TaxiLiveTrackingScreen> {
  List<LatLng>? _routePoints;
  bool _routeIsApproximate = false;
  bool _routeLoading = true;
  bool _exitAfterTripEnded = false;
  bool _handlingTransfer = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final phone = context.authProvider.authPhone;
      context.read<TaxiProvider>().startPolling(isDriver: false, phone: phone);
      _loadRoute();
    });
  }

  Future<void> _loadRoute() async {
    final request = context.read<TaxiProvider>().currentRequest;
    if (request == null) {
      if (mounted) setState(() => _routeLoading = false);
      return;
    }

    final from = LatLng(request.pickupLat, request.pickupLng);
    final to = LatLng(request.dropoffLat, request.dropoffLng);
    if (from.latitude == 0 || to.latitude == 0) {
      if (mounted) setState(() => _routeLoading = false);
      return;
    }

    final route = await TaxiPlacesService.fetchDrivingRoute(from, to);
    if (!mounted) return;
    setState(() {
      _routePoints = route.points.isNotEmpty ? route.points : null;
      _routeIsApproximate = route.isApproximate;
      _routeLoading = false;
    });
  }

  TaxiTripCreateParams _paramsFromRequest(TaxiRequest request) {
    return TaxiTripCreateParams(
      pickupAddress: request.pickupAddress,
      dropoffAddress: request.dropoffAddress,
      pickupLat: request.pickupLat,
      pickupLng: request.pickupLng,
      dropoffLat: request.dropoffLat,
      dropoffLng: request.dropoffLng,
      distanceKm: request.distanceKm,
      taxiType: request.taxiType.toApiName,
      confirmedFare: request.fare,
      waypoints: request.waypoints,
      isRoundTrip: request.isRoundTrip,
      waitingMinutes: request.waitingMinutes,
    );
  }

  void _navigateIfTransferred(TaxiRequest? request) {
    if (_handlingTransfer || _exitAfterTripEnded || !mounted) return;
    if (request == null || !request.isPending) return;

    _handlingTransfer = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'تم تحويل الرحلة',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
            ),
          ),
          content: const Text(
            'حوّل الكابتن رحلتك لكابتن آخر. نبحث الآن عن أقرب سائق متاح.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'متابعة البحث',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => TaxiWaitingScreen(
            createParams: _paramsFromRequest(request),
            resumeExisting: true,
            transferred: true,
          ),
        ),
      );
    });
  }

  void _popIfTripEnded(TaxiRequest? request) {
    if (_exitAfterTripEnded || _handlingTransfer || !mounted) return;
    final ended =
        request == null || request.isCompleted || request.isCancelled;
    if (!ended) return;
    _exitAfterTripEnded = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final completed = request?.isCompleted == true;
      final cancelled = request?.isCancelled == true;
      if (completed || cancelled) {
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
      }
      if (!mounted) return;
      Navigator.of(context).maybePop();
    });
  }

  /// نص "آخر تحديث للموقع" — يُعرض فقط عندما يكون الموقع قديماً (أكثر من دقيقة).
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
        return 'جاري تتبع الرحلة';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Consumer<TaxiProvider>(
          builder: (context, provider, _) {
            final request = provider.currentRequest;
            final pendingRating = provider.tripAwaitingRating;

            _popIfTripEnded(request);
            _navigateIfTransferred(request);

            if (pendingRating != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                TaxiRatingNavigation.openIfNeeded(context, pendingRating);
              });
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
                : null;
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
                : null;
            final driverLoc = request?.hasDriverLocation == true
                ? LatLng(request!.driverLat!, request.driverLng!)
                : null;

            final statusKey = request?.statusKey ?? '';
            final showBanner = request != null &&
                !request.isOpenTrip &&
                (request.hasLiveEta ||
                    statusKey == 'arrived' ||
                    statusKey == 'return_waiting' ||
                    statusKey == 'return_arrived');

            String bannerText = '';
            IconData bannerIcon = Icons.schedule;

            if (request != null) {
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
              } else {
                bannerText = 'وصول الكابتن خلال ${request.liveEtaLabelAr}';
                bannerIcon = Icons.schedule;
              }
            }

            return Stack(
              children: [
                Positioned.fill(
                  child: TaxiMapWidget(
                    pickupLocation: pickup,
                    dropoffLocation: dropoff,
                    routePoints: _routePoints,
                    driverLocation: driverLoc,
                    zoom: 14,
                  ),
                ),

                Positioned(
                  top: MediaQuery.of(context).padding.top + 12,
                  left: 16,
                  right: 16,
                  child: Row(
                    children: [
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.textPrimary,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'الرحلة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          shadows: [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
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
                    initialChildSize:
                        request != null && request.isOpenTrip && request.isPickedUp
                            ? 0.40
                            : 0.26,
                    minChildSize: 0.22,
                    maxChildSize: 0.85,
                    builder: (context, scrollController) {
                      return Container(
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(24),
                            topRight: Radius.circular(24),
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
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                          children: [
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

                            // ═══ الصف العلوي: شارة الحالة فقط ═══
                            if (request != null) ...[
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    _statusLabel(request.statusKey),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            if (request != null &&
                                request.isOpenTrip &&
                                request.isPickedUp) ...[
                              TaxiOpenTripMeter(request: request),
                              const SizedBox(height: 12),
                            ],

                            // ═══ معلومات الكابتن ═══
                            if (request != null) ...[
                              Row(
                                children: [
                                  TaxiPartyAvatar(
                                    photoUrl: request.driverPhoto,
                                    displayName: request.driverName ??
                                        TaxiLabels.theCaptain,
                                    radius: 26,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          request.driverName ??
                                              TaxiLabels.theCaptain,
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
                                                  color: Color(0xFFF59E0B),
                                                  size: 16),
                                              const SizedBox(width: 3),
                                              Text(
                                                request.driverRatingCount > 0
                                                    ? '${request.driverRating} (${request.driverRatingCount})'
                                                    : '${request.driverRating}',
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                request.taxiTypeLabelAr,
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 11,
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (request.plateNumberDisplay.isNotEmpty)
                                    TaxiPlateBadge(
                                      plateNumber:
                                          request.plateNumberDisplay,
                                    ),
                                ],
                              ),
                              if (request.hasDriverLocation &&
                                  _driverLocationAge(request) != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(Icons.satellite_alt_rounded,
                                        size: 14,
                                        color: Colors.orange.shade700),
                                    const SizedBox(width: 6),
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
                                ),
                              ],
                              const SizedBox(height: 10),
                            ],

                            // ═══ أزرار التواصل ═══
                            if (request != null) ...[
                              TaxiPartyContactButtons(
                                requestId: request.id,
                                otherPartyName: TaxiLabels.captainTitle(
                                    request.driverName),
                                externalPhone: request.driverPhone,
                                chatLabel: 'مراسلة',
                                callLabel: 'اتصال',
                              ),
                              const SizedBox(height: 8),
                            ],

                            if (request != null &&
                                !request.hasDriverLocation) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: Colors.orange.shade200),
                                ),
                                child: const Text(
                                  'جاري تحديث موقع الكابتن...',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    color: Colors.orange,
                                  ),
                                ),
                              ),
                            ],

                            if (_routeIsApproximate && !_routeLoading) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: Colors.amber.shade200),
                                ),
                                child: const Text(
                                  'المسار تقريبي — تعذّر جلب مسار القيادة الدقيق',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    color: Colors.black87,
                                  ),
                                ),
                              ),
                            ],

                            const SizedBox(height: 16),

                            // ═══ فاصل: اسحب للأعلى للتفاصيل ═══
                            Text(
                              'اسحب للأعلى لعرض تفاصيل الكابتن والمركبة',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: Colors.grey.shade500,
                              ),
                            ),
                            const SizedBox(height: 14),

                            // ═══ ETA (في التفاصيل) ═══
                            if (request != null && showBanner && bannerText.isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary
                                      .withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.primary
                                        .withValues(alpha: 0.18),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(bannerIcon,
                                        color: AppColors.primary, size: 18),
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

                            // ═══ مسار الأماكن (خط زمني: انطلاق → وصول) ═══
                            if (request != null && !request.isOpenTrip) ...[
                              _TripTimeline(
                                pickupAddress: request.pickupAddress,
                                dropoffAddress: request.dropoffAddress,
                                pickupLabel: 'مكان الانطلاق',
                                dropoffLabel: 'مكان الوصول',
                                stopWaitLabel: request.waypoints.isNotEmpty
                                    ? TaxiStopWaitOptions.durationBadge(
                                        request.waitingMinutes,
                                      )
                                    : '',
                              ),
                              const SizedBox(height: 12),
                            ],

                            if (request != null &&
                                request.hasCarImage) ...[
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
                                border: Border.all(
                                  color: const Color(0xFFE2E2E2),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.directions_car_filled_rounded,
                                    color: AppColors.accent,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      request?.vehicleModelDisplay ?? 'مركبة',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    request != null && request.isOpenTrip
                                        ? 'عداد'
                                        : request != null &&
                                                request.isBazaarDelivery
                                            ? '${request.fare} د.ع + عودة مجانية'
                                            : '${request?.fare ?? 0} د.ع',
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
                            if (request != null &&
                                request.isBazaarDelivery &&
                                (request.tripCode ?? '').trim().isNotEmpty &&
                                (request.isReturnWaiting ||
                                    request.isPickedUp ||
                                    request.isInReturnPhase)) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.primary
                                      .withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.primary
                                        .withValues(alpha: 0.25),
                                  ),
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
                                    const SizedBox(height: 6),
                                    Text(
                                      request.isReturnWaiting
                                          ? 'أعطِ الكود للكابتن للعودة المجانية إلى نقطة انطلاقك'
                                          : 'احفظه للعودة المجانية حتى 2 صباحاً · ادفع ${request.outboundHalfDue} د.ع عند البازار',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (request != null &&
                                (request.canCustomerCancel ||
                                    request.canCustomerCompleteTrip)) ...[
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
                          ],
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
}

class _TripTimeline extends StatelessWidget {
  final String pickupAddress;
  final String dropoffAddress;
  final String pickupLabel;
  final String dropoffLabel;
  final String stopWaitLabel;

  const _TripTimeline({
    required this.pickupAddress,
    required this.dropoffAddress,
    this.pickupLabel = 'مكان الانطلاق',
    this.dropoffLabel = 'مكان الوصول',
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
              const Icon(Icons.location_on_rounded,
                  size: 20, color: Color(0xFF22C55E)),
              Container(
                width: 2,
                height: 24,
                margin: const EdgeInsets.symmetric(vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF22C55E).withValues(alpha: 0.55),
                      AppColors.accent.withValues(alpha: 0.7),
                    ],
                  ),
                ),
              ),
              const Icon(Icons.location_on_rounded,
                  size: 20, color: AppColors.accent),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pickupLabel,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade500,
                ),
              ),
              Text(
                pickupAddress.trim().isNotEmpty ? pickupAddress : 'غير محدد',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                dropoffLabel,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade500,
                ),
              ),
              Text(
                dropoffAddress.trim().isNotEmpty ? dropoffAddress : 'غير محدد',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  height: 1.35,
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
