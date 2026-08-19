import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/taxi_provider.dart';
import '../../models/taxi_request.dart';
import '../../utils/taxi_fare_calculator.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_stop_wait_options.dart';
import '../../utils/taxi_rating_navigation.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../services/app_config_service.dart';
import '../../../../widgets/app_image.dart';
import '../../widgets/taxi_cancel_dialog.dart';
import '../../widgets/taxi_plate_badge.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../../ads/widgets/taxi_waiting_ads_header.dart';
import '../../../../providers/app_provider.dart';
import '../../../../utils/extensions.dart';

class TaxiTripCreateParams {
  const TaxiTripCreateParams({
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropoffLat,
    required this.dropoffLng,
    required this.distanceKm,
    required this.taxiType,
    /// السعر المحسوب والمعروض للمستخدم — يُرسل للـ Backend ويُخزَّن مباشرة
    required this.confirmedFare,
    this.waypoints = const [],
    this.isRoundTrip = false,
    this.waitingMinutes,
    this.serviceKind,
    this.tripMode,
  });

  final String pickupAddress;
  final String dropoffAddress;
  final double pickupLat;
  final double pickupLng;
  final double dropoffLat;
  final double dropoffLng;
  final double distanceKm;
  final String taxiType;
  /// السعر الذي رآه المستخدم وأكده — المصدر الوحيد للحقيقة
  final int confirmedFare;
  final List<TaxiWaypoint> waypoints;
  final bool isRoundTrip;
  final int? waitingMinutes;
  /// مثل `taxi_delivery` لطلبات توصيل البازار.
  final String? serviceKind;
  /// `open` للرحلة المفتوحة (عداد).
  final String? tripMode;

  double get billedDistanceKm => TaxiDistanceCalculator.billedDistanceKm(
        distanceKm,
        isRoundTrip: isRoundTrip,
      );
}

class TaxiWaitingScreen extends StatefulWidget {
  final TaxiTripCreateParams? createParams;

  /// استئناف البحث لطلب موجود (مثلاً بعد تحويل الرحلة) دون إنشاء طلب جديد.
  final bool resumeExisting;

  /// رسالة أوضح للزبون أن الرحلة حُوّلت لكابتن آخر.
  final bool transferred;

  const TaxiWaitingScreen({
    super.key,
    this.createParams,
    this.resumeExisting = false,
    this.transferred = false,
  });

  @override
  State<TaxiWaitingScreen> createState() => _TaxiWaitingScreenState();
}

class _TaxiWaitingScreenState extends State<TaxiWaitingScreen>
    with TickerProviderStateMixin {
  Timer? _timer;
  int get _searchTimeoutSeconds => AppConfigService.instance.searchTimeoutSeconds;
  int _secondsLeft = 300;
  bool _submitted = false;
  bool _submitError = false;
  bool _driverFound = false;
  bool _navigatingToTracking = false;
  String _errorMessage = '';
  String _status = 'جار البحث عن كابتن...';
  Timer? _nearbyTimer;
  int _nearbyCount = -1;

  /// لقطة ثابتة لمعلومات الرحلة — لا تعتمد على استطلاع قد يُفرّغ الطلب مؤقتاً.
  TaxiTripCreateParams? _tripSnapshot;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;

  late AnimationController _orbitController;
  late AnimationController _dotController;

  @override
  void initState() {
    super.initState();
    _tripSnapshot = widget.createParams;
    if (widget.transferred) {
      _status = 'تم تحويل رحلتك — جارٍ البحث عن كابتن آخر...';
    }
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();

    _dotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final phone = context.authProvider.authPhone;
      if (phone != null && phone.trim().isNotEmpty) {
        final taxi = context.read<TaxiProvider>();
        taxi.startPolling(phone: phone);
        taxi.boostCustomerTripPolling(phone: phone);
      }
      _startNearbyCountPolling();
      if (widget.resumeExisting || widget.transferred) {
        _submitted = true;
        _startCountdown();
      } else if (widget.createParams != null && !_submitted) {
        _submitRequest();
      }
    });
  }

  /// استطلاع دوري لعدد الكباتن المتاحين قرب نقطة الانطلاق.
  void _startNearbyCountPolling() {
    _nearbyTimer?.cancel();
    _loadNearbyCount();
    _nearbyTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && !_driverFound) _loadNearbyCount();
    });
  }

  Future<void> _loadNearbyCount() async {
    final params = _tripSnapshot ?? widget.createParams;
    if (params == null || params.pickupLat == 0 || params.pickupLng == 0) return;
    try {
      final count = await context
          .read<TaxiProvider>()
          .getNearbyDriverCount(
            lat: params.pickupLat,
            lng: params.pickupLng,
            taxiType: params.taxiType,
          );
      if (mounted && !_driverFound) {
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
    return TaxiTripCreateParams(
      pickupAddress: activeRequest.pickupAddress,
      dropoffAddress: activeRequest.dropoffAddress,
      pickupLat: activeRequest.pickupLat,
      pickupLng: activeRequest.pickupLng,
      dropoffLat: activeRequest.dropoffLat,
      dropoffLng: activeRequest.dropoffLng,
      distanceKm: activeRequest.distanceKm,
      taxiType: activeRequest.taxiType.toApiName,
      confirmedFare: activeRequest.fare,
      waypoints: activeRequest.waypoints,
      isRoundTrip: activeRequest.isRoundTrip,
      waitingMinutes: activeRequest.waitingMinutes,
      tripMode: activeRequest.tripMode,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _nearbyTimer?.cancel();
    _pulseController.dispose();
    _orbitController.dispose();
    _dotController.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    if (_submitted) return;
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
      // ثبّت معلومات الرحلة من الرد إن كانت اللقطة ناقصة.
      if (_tripSnapshot == null ||
          _tripSnapshot!.pickupAddress.trim().isEmpty ||
          _tripSnapshot!.confirmedFare <= 0) {
        _tripSnapshot = TaxiTripCreateParams(
          pickupAddress: request.pickupAddress.isNotEmpty
              ? request.pickupAddress
              : (_tripSnapshot?.pickupAddress ?? ''),
          dropoffAddress: request.dropoffAddress.isNotEmpty
              ? request.dropoffAddress
              : (_tripSnapshot?.dropoffAddress ?? ''),
          pickupLat: request.pickupLat != 0
              ? request.pickupLat
              : (_tripSnapshot?.pickupLat ?? 0),
          pickupLng: request.pickupLng != 0
              ? request.pickupLng
              : (_tripSnapshot?.pickupLng ?? 0),
          dropoffLat: request.dropoffLat != 0
              ? request.dropoffLat
              : (_tripSnapshot?.dropoffLat ?? 0),
          dropoffLng: request.dropoffLng != 0
              ? request.dropoffLng
              : (_tripSnapshot?.dropoffLng ?? 0),
          distanceKm: request.distanceKm > 0
              ? request.distanceKm
              : (_tripSnapshot?.distanceKm ?? 0),
          taxiType: request.taxiType.toApiName,
          confirmedFare: request.fare > 0
              ? request.fare
              : (_tripSnapshot?.confirmedFare ?? 0),
          waypoints: request.waypoints.isNotEmpty
              ? request.waypoints
              : (_tripSnapshot?.waypoints ?? const []),
          isRoundTrip: request.isRoundTrip,
          waitingMinutes: request.waitingMinutes,
          tripMode: request.tripMode.isNotEmpty
              ? request.tripMode
              : (_tripSnapshot?.tripMode ?? null),
        );
      }
      if (mounted) setState(() {});
      provider.boostCustomerTripPolling(
        phone: context.authProvider.authPhone,
      );
      _startCountdown();
    } else {
      final errorMsg = provider.error?.replaceFirst('ApiException: ', '') ?? 'تعذّر إنشاء الطلب. حاول مجدداً.';
      setState(() {
        _submitError = true;
        _submitted = false;
        _errorMessage = errorMsg;
        _status = 'فشل إنشاء الطلب';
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
      setState(() {
        _secondsLeft = total - timer.tick;
        if (_secondsLeft <= 0) {
          timer.cancel();
          _status = 'انتهت مهلة البحث';
        }
      });
    });
  }

  String get _etaLabel {
    if (_secondsLeft <= 0) return 'انتهى';
    final min = _secondsLeft ~/ 60;
    final sec = _secondsLeft % 60;
    return '$min:${sec.toString().padLeft(2, '0')}';
  }

  double get _progress => _secondsLeft > 0 ? _secondsLeft / _searchTimeoutSeconds : 0.0;

  Color get _progressColor {
    if (_secondsLeft > 120) return const Color(0xFF0EA5E9);
    if (_secondsLeft > 60) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  Widget _buildAnimatedCar(double diameter) {
    return AnimatedBuilder(
      animation: _pulseAnim,
      builder: (context, child) => Transform.scale(
        scale: _pulseAnim.value,
        child: child,
      ),
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
            center: Alignment.center,
            radius: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
              blurRadius: 20,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Icon(Icons.local_taxi_rounded, size: diameter * 0.43, color: Colors.white),
      ),
    );
  }

  Widget _buildDriverPhoto(String? photo, {double diameter = 120}) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF0EA5E9),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(diameter / 2),
        child: AppImage(
          imageData: photo,
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildOrbitDots(Size size) {
    const dotCount = 3;
    return AnimatedBuilder(
      animation: _orbitController,
      builder: (context, child) {
        return CustomPaint(
          size: size,
          painter: _OrbitPainter(
            progress: _orbitController.value,
            dotProgress: _dotController.value,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Consumer<TaxiProvider>(
      builder: (context, provider, _) {
        final activeRequest = provider.currentRequest;
        final p = _resolveTripParams(activeRequest);

        if (activeRequest != null &&
            activeRequest.hasAssignedDriver &&
            !_driverFound &&
            !_navigatingToTracking) {
          _driverFound = true;
          _navigatingToTracking = true;
          _timer?.cancel();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(() => _status = 'تم قبول طلبك');
            // اعرض معلومات الكابتن قليلاً ثم ارجع للخريطة + بانر التتبع.
            Future.delayed(const Duration(seconds: 3), () {
              if (!mounted) return;
              Navigator.of(context).pop();
            });
          });
        }

        if (_submitError) {
          return Scaffold(
            backgroundColor: isDark ? const Color(0xFF0F0F0F) : const Color(0xFFF8FAFC),
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: GestureDetector(
                onTap: () => _onBack(provider),
                child: Container(
                  margin: const EdgeInsets.all(8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: isDark ? Colors.white70 : Colors.black54),
                ),
              ),
            ),
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 80, height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.red.withValues(alpha: 0.1),
                        ),
                        child: const Icon(Icons.error_outline, size: 40, color: Colors.red),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        _errorMessage,
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 16, color: isDark ? Colors.white70 : Colors.black87),
                        textAlign: TextAlign.center,
                      ),
                      if (p != null) ...[
                        const SizedBox(height: 24),
                        _buildTripInfoCard(isDark, p),
                      ],
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: _submitRequest,
                        icon: const Icon(Icons.refresh),
                        label: const Text('إعادة المحاولة', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => _onBack(provider),
                        child: Text('إلغاء والعودة', style: TextStyle(fontFamily: 'Cairo', color: Colors.red.shade400)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: isDark ? const Color(0xFF0F0F0F) : const Color(0xFFF8FAFC),
          body: SafeArea(
            child: Stack(
              children: [
                // ── Premium blurred gradient background ──
                Positioned.fill(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 600),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: isDark
                            ? [const Color(0xFF0F0F0F), const Color(0xFF0A1628)]
                            : [const Color(0xFFF0F9FF), const Color(0xFFE0F2FE)],
                      ),
                    ),
                  ),
                ),

                // ── Decorative blur bubbles ──
                Positioned(top: -60, right: -40,
                  child: Container(width: 180, height: 180,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.07),
                    ),
                  ),
                ),
                Positioned(bottom: 80, left: -50,
                  child: Container(width: 140, height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.05),
                    ),
                  ),
                ),

                // ── Back button ──
                Positioned(
                  top: 8, left: 8,
                  child: GestureDetector(
                    onTap: () => _onBack(provider),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                ),

                // ── Ads (top) + content + cancel — everything fits without scroll ──
                Positioned.fill(
                  child: Column(
                    children: [
                      const SizedBox(height: 44),
                      TaxiWaitingAdsHeader(enabled: !_driverFound),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              if (_driverFound && activeRequest != null) {
                                return FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.center,
                                  child: SizedBox(
                                    width: constraints.maxWidth,
                                    child: _buildCaptainIntroCard(
                                      isDark,
                                      activeRequest,
                                    ),
                                  ),
                                );
                              }

                              final animSize = (constraints.maxHeight * 0.28)
                                  .clamp(88.0, 140.0);
                              return FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.center,
                                child: SizedBox(
                                  width: constraints.maxWidth,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: animSize,
                                        height: animSize,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            _buildOrbitDots(
                                              Size(animSize, animSize),
                                            ),
                                            _buildAnimatedCar(animSize * 0.75),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      AnimatedBuilder(
                                        animation: _dotController,
                                        builder: (context, _) {
                                          final dots =
                                              (_dotController.value * 3)
                                                      .floor() +
                                                  1;
                                          return Text(
                                            '$_status${'.' * dots}',
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF1E293B),
                                            ),
                                            textAlign: TextAlign.center,
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'نبحث عن كابتن قريب منك',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.white38
                                              : Colors.grey.shade500,
                                        ),
                                      ),
                                      if (_nearbyCount >= 0) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: _nearbyCount > 0
                                                ? (isDark
                                                    ? const Color(0xFF14532D)
                                                        .withValues(alpha: 0.5)
                                                    : const Color(0xFFE8F5E9))
                                                : (isDark
                                                    ? Colors.orange
                                                        .withValues(alpha: 0.15)
                                                    : Colors.orange.shade50),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                _nearbyCount > 0
                                                    ? Icons.directions_car_filled_rounded
                                                    : Icons.warning_amber_rounded,
                                                size: 14,
                                                color: _nearbyCount > 0
                                                    ? AppColors.success
                                                    : Colors.orange.shade700,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                _nearbyCount > 0
                                                    ? '$_nearbyCount كابتن متاح قربك الآن'
                                                    : 'لا يوجد كابتن قريب — قد يتأخر الطلب',
                                                style: TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: _nearbyCount > 0
                                                      ? AppColors.success
                                                      : Colors.orange.shade700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      if (p != null) ...[
                                        _buildTripInfoCard(isDark, p),
                                        const SizedBox(height: 10),
                                      ],
                                      _buildTimer(isDark, p),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      if (!_driverFound)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed: () => _onBack(provider),
                              icon: const Icon(Icons.close, size: 18),
                              label: const Text(
                                'إلغاء الطلب',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red.shade600,
                                side: BorderSide(
                                  color: Colors.red.shade300,
                                  width: 1.4,
                                ),
                                backgroundColor: isDark
                                    ? const Color(0xFF1E293B)
                                        .withValues(alpha: 0.92)
                                    : Colors.white.withValues(alpha: 0.96),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCaptainIntroCard(bool isDark, TaxiRequest request) {
    final name = (request.driverName ?? '').trim().isNotEmpty
        ? request.driverName!.trim()
        : TaxiLabels.theCaptain;
    final rating = request.driverRating;
    final ratingCount = request.driverRatingCount;
    final plate = request.plateNumberDisplay;
    final service = request.taxiTypeLabelAr;
    final carUrl = (request.carImage ?? '').trim();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle, color: AppColors.success, size: 36),
          const SizedBox(height: 8),
          Text(
            _status,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'تعرّف على ${TaxiLabels.theCaptain} قبل الانتقال للخريطة',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: isDark ? Colors.white54 : Colors.grey.shade600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1E293B).withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark ? Colors.white10 : Colors.white.withValues(alpha: 0.7),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                _buildDriverPhoto(request.driverPhoto, diameter: 88),
                const SizedBox(height: 12),
                Text(
                  name,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                  textAlign: TextAlign.center,
                ),
                if (rating > 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 18),
                      const SizedBox(width: 4),
                      Text(
                        ratingCount > 0
                            ? '$rating ($ratingCount)'
                            : '$rating',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ],
                if (service.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    service,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),
                ],
                if (plate.isNotEmpty && plate != '—') ...[
                  const SizedBox(height: 12),
                  TaxiPlateBadge(plateNumber: plate),
                ],
                if (carUrl.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AppImage(
                      imageData: carUrl,
                      width: double.infinity,
                      height: 120,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTripInfoCard(bool isDark, TaxiTripCreateParams p) {
    final eta = TaxiDistanceCalculator.estimateDrivingDurationSeconds(p.billedDistanceKm);
    final etaLabel = TaxiDistanceCalculator.formatDrivingDurationAr(eta);
    final tripLabel = p.isRoundTrip ? 'ذهاب وعودة' : 'ذهاب فقط';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.6) : Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? Colors.white10 : Colors.white.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                tripLabel,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF0EA5E9)),
              ),
            ),
          ),
          const SizedBox(height: 4),
          _infoRow(Icons.trip_origin, p.pickupAddress, isDark),
          if (p.waypoints.isNotEmpty) ...[
            for (final wp in p.waypoints) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: 22),
                child: Column(
                  children: [
                    Container(width: 1, height: 5, color: isDark ? Colors.white24 : Colors.grey.shade300),
                    const Icon(Icons.flag_rounded, size: 11, color: Color(0xFFF59E0B)),
                    Container(width: 1, height: 5, color: isDark ? Colors.white24 : Colors.grey.shade300),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              _infoRow(Icons.flag_rounded, wp.address, isDark),
            ],
            if (TaxiStopWaitOptions.durationBadge(p.waitingMinutes).isNotEmpty) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  TaxiStopWaitOptions.durationBadge(p.waitingMinutes),
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.amber.shade200 : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ],
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 22),
            child: Column(
              children: [
                Container(width: 1, height: 5, color: isDark ? Colors.white24 : Colors.grey.shade300),
                Icon(Icons.arrow_downward, size: 11, color: isDark ? Colors.white24 : Colors.grey.shade400),
                Container(width: 1, height: 5, color: isDark ? Colors.white24 : Colors.grey.shade300),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _infoRow(Icons.location_on, p.dropoffAddress, isDark),
          if (p.isRoundTrip) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 22),
              child: Column(
                children: [
                  Container(width: 1, height: 5, color: isDark ? Colors.white24 : Colors.grey.shade300),
                  const Icon(Icons.replay, size: 11, color: Color(0xFF0EA5E9)),
                  Container(width: 1, height: 5, color: isDark ? Colors.white24 : Colors.grey.shade300),
                ],
              ),
            ),
            const SizedBox(height: 4),
            _infoRow(Icons.flag_rounded, p.pickupAddress, isDark),
          ],
          const SizedBox(height: 6),
          Divider(color: isDark ? Colors.white10 : Colors.grey.shade200, height: 1),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.access_time, size: 13, color: isDark ? Colors.white54 : Colors.grey),
                  const SizedBox(width: 4),
                  Text(etaLabel, style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: isDark ? Colors.white54 : Colors.grey)),
                ],
              ),
              Text(
                p.tripMode == 'open'
                    ? 'بالعداد'
                    : '${p.confirmedFare.toLocaleString()} د.ع',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0EA5E9)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, bool isDark) {
    return Row(
      children: [
        Icon(icon, size: 16, color: icon == Icons.trip_origin
            ? const Color(0xFF0EA5E9)
            : icon == Icons.flag_rounded
                ? const Color(0xFF0EA5E9)
                : const Color(0xFFEF4444)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: isDark ? Colors.white70 : Colors.black87),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildTimer(bool isDark, TaxiTripCreateParams? p) {
    if (p == null) return const SizedBox.shrink();
    return Column(
      children: [
        SizedBox(
          width: 56, height: 56,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: _progress,
                strokeWidth: 3.5,
                backgroundColor: isDark ? Colors.white10 : Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation(_progressColor),
                strokeCap: StrokeCap.round,
              ),
              Text(
                _etaLabel,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'الوقت المتبقي',
          style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: isDark ? Colors.white38 : Colors.grey.shade400),
        ),
      ],
    );
  }

  void _onBack(dynamic provider) {
    _timer?.cancel();
    if (provider.currentRequest?.isPending ?? false) {
      provider.cancelRequest(provider.currentRequest!.id);
    }
    Navigator.of(context).pop();
  }
}

class _OrbitPainter extends CustomPainter {
  final double progress;
  final double dotProgress;

  _OrbitPainter({required this.progress, required this.dotProgress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 28;
    final paint = Paint()
      ..color = const Color(0xFF0EA5E9).withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawCircle(center, radius, paint);

    for (var i = 0; i < 3; i++) {
      final angle = (progress * math.pi * 2) + (i * math.pi * 2 / 3);
      final dotX = center.dx + radius * math.cos(angle);
      final dotY = center.dy + radius * math.sin(angle);
      final alpha = ((dotProgress + i * 0.3) % 1.0);
      final dotPaint = Paint()
        ..color = const Color(0xFF0EA5E9).withValues(alpha: 0.15 + alpha * 0.6)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(dotX, dotY), 4, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) => old.progress != progress || old.dotProgress != dotProgress;
}
