import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../../../providers/app_provider.dart';
import '../../../chat/utils/chat_navigation.dart';
import '../../providers/taxi_provider.dart';
import '../../models/taxi_request.dart';
import '../../services/taxi_places_service.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_rating_navigation.dart';
import '../../widgets/taxi_customer_trip_actions.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_party_contact_buttons.dart';
import '../../widgets/taxi_map_widget.dart';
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

  String _statusLabel(String statusKey) {
    switch (statusKey) {
      case 'accepted':
        return 'تم قبول طلبك — الكابتن يستعد للانطلاق';
      case 'on_way':
        return 'الكابتن في الطريق إليك';
      case 'arrived':
        return 'وصل الكابتن إلى موقعك';
      case 'picked_up':
        return 'أنت في الرحلة الآن';
      case 'completed':
        return 'اكتملت الرحلة';
      case 'cancel_requested':
        return 'بانتظار موافقة الكابتن على الإلغاء';
      default:
        return 'جاري تتبع الرحلة';
    }
  }

  Future<void> _onMessageDriver(
    String? requestId,
    String? driverName,
    String? driverPhone,
  ) async {
    final id = context.read<TaxiProvider>().currentRequest?.id.trim() ?? '';
    final tripId = id.isNotEmpty ? id : (requestId?.trim() ?? '');
    if (tripId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكن فتح المحادثة حالياً',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    await ChatNavigation.openTaxiChat(
      context,
      requestId: tripId,
      otherPartyName: driverName?.trim().isNotEmpty == true
          ? driverName!.trim()
          : TaxiLabels.theCaptain,
      receiverPhone: driverPhone,
    );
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
                ? LatLng(request.pickupLat, request.pickupLng)
                : null;
            final dropoff = request != null &&
                    request.dropoffLat != 0 &&
                    request.dropoffLng != 0
                ? LatLng(request.dropoffLat, request.dropoffLng)
                : null;
            final driverLoc = request?.hasDriverLocation == true
                ? LatLng(request!.driverLat!, request.driverLng!)
                : null;

            final statusKey = request?.statusKey ?? '';
            final showBanner = request != null &&
                (request.hasLiveEta || statusKey == 'arrived');

            String bannerText = '';
            IconData bannerIcon = Icons.schedule;
            Color bannerColor = AppColors.primary.withValues(alpha: 0.92);

            if (request != null) {
              if (statusKey == 'arrived') {
                bannerText = 'وصل الكابتن إلى موقعك وهو بانتظارك';
                bannerIcon = Icons.check_circle_rounded;
                bannerColor = AppColors.success.withValues(alpha: 0.95);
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
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  _statusLabel(request?.statusKey ?? ''),
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (showBanner && bannerText.isNotEmpty)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 64,
                    left: 16,
                    right: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: bannerColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(bannerIcon, color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              bannerText,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                if (request != null && !request.hasDriverLocation)
                  Positioned(
                    top: MediaQuery.of(context).padding.top +
                        (request.hasLiveEta ? 112 : 64),
                    left: 16,
                    right: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.shade200),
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
                  ),

                if (_routeIsApproximate && !_routeLoading)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 108,
                    left: 16,
                    right: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade200),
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
                  ),

                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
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
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 6,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCFC4C5),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                TaxiPartyAvatar(
                                  photoUrl: request?.driverPhoto,
                                  displayName:
                                      request?.driverName ?? TaxiLabels.theCaptain,
                                  radius: 28,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        request?.driverName ?? TaxiLabels.theCaptain,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      if ((request?.driverRatingCount ?? 0) > 0)
                                        Row(
                                          children: [
                                            ...List.generate(5, (i) {
                                              final filled = i < (request?.driverRating ?? 0);
                                              return Icon(
                                                filled ? Icons.star_rounded : Icons.star_border_rounded,
                                                color: filled ? const Color(0xFFFCD400) : Colors.grey.shade300,
                                                size: 14,
                                              );
                                            }),
                                            const SizedBox(width: 4),
                                            Text(
                                              '${request?.driverRating ?? 0}',
                                              style: const TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 12,
                                                color: Colors.grey,
                                              ),
                                            ),
                                          ],
                                        ),
                                      const SizedBox(height: 2),
                                      Text(
                                        request?.taxiTypeLabelAr ?? '',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 13,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Material(
                                  color: AppColors.accent,
                                  borderRadius: BorderRadius.circular(14),
                                  child: InkWell(
                                    onTap: () => _onMessageDriver(
                                      request?.id,
                                      request?.driverName,
                                      request?.driverPhone,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    child: const SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: Icon(
                                        Icons.chat_bubble_outline,
                                        color: Colors.white,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (request != null) ...[
                              const SizedBox(height: 12),
                              TaxiCustomerContactSection(
                                requestId: request.id,
                                driverName:
                                    request.driverName ?? TaxiLabels.theCaptain,
                                driverPhone: request.driverPhone,
                              ),
                            ],
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F3F3),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFE2E2E2),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (request != null && request.hasCarImage) ...[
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
                                    const SizedBox(height: 10),
                                  ],
                                  Row(
                                    children: [
                                      if (request == null || !request.hasCarImage) ...[
                                        Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(
                                            Icons.directions_car_filled_rounded,
                                            color: AppColors.accent,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                      ],
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'مركبة الكابتن',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 12,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              request?.vehicleModelDisplay ??
                                                  'مركبة',
                                              style: const TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      TaxiPlateBadge(
                                        plateNumber:
                                            request?.plateNumberDisplay ?? '',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Text(
                                  'الأجرة المتوقعة',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 14,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${request?.fare ?? 0} د.ع',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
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
                      ),
                    ),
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
