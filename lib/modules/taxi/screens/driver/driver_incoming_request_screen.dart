import 'dart:async';

import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../utils/taxi_driver_location.dart';
import '../../utils/taxi_driver_pickup_road_distance.dart';
import '../../utils/taxi_driver_request_actions.dart';
import '../../utils/taxi_round_trip_wait_options.dart';
import '../../widgets/taxi_admin_request_badge.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_trip_kind_badge.dart';
import '../../../../services/taxi_request_coordinator.dart';
import 'driver_earnings_screen.dart';

/// تنبيه طلب تكسي بملء الشاشة — ليس مكالمة هاتفية.
class DriverIncomingRequestScreen extends StatefulWidget {
  final TaxiRequest request;

  const DriverIncomingRequestScreen({
    super.key,
    required this.request,
  });

  @override
  State<DriverIncomingRequestScreen> createState() =>
      _DriverIncomingRequestScreenState();
}

class _DriverIncomingRequestScreenState
    extends State<DriverIncomingRequestScreen>
    with SingleTickerProviderStateMixin {
  static const _timeoutSeconds = 60;

  late final AnimationController _pulseController;
  Timer? _countdownTimer;
  int _secondsRemaining = _timeoutSeconds;
  bool _resolved = false;
  bool _accepting = false;
  bool _rejecting = false;
  TaxiProvider? _taxi;
  bool _seenInIncomingList = false;
  String? _awayLabel;
  bool _awayLoading = false;
  double? _awayDriverLat;
  double? _awayDriverLng;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _resolved) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        unawaited(_onDismiss());
        return;
      }
      setState(() => _secondsRemaining--);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _taxi = context.read<TaxiProvider>();
      _seenInIncomingList =
          _taxi!.incomingRequests.any((r) => r.id == widget.request.id);
      _taxi?.addListener(_onTaxiChanged);
      unawaited(_verifyStillAvailable());
      unawaited(_loadRoadAwayLabel());
    });
  }

  Future<void> _loadRoadAwayLabel() async {
    if (!mounted) return;
    setState(() => _awayLoading = true);
    // قراءة GPS طازجة أولاً — موقع الاستطلاع/الملف قد يكون قديماً إذا
    // تحرّك الكابتن بينما كان التطبيق مغلقاً أو التتبّع متوقفاً.
    final (driverLat, driverLng) = await resolveBestDriverLatLng(context);
    if (!mounted) return;
    _awayDriverLat = driverLat;
    _awayDriverLng = driverLng;
    final label = await TaxiDriverPickupRoadDistance.awayLabel(
      driverLat: driverLat,
      driverLng: driverLng,
      pickupLat: widget.request.pickupLat,
      pickupLng: widget.request.pickupLng,
    );
    if (!mounted) return;
    setState(() {
      _awayLabel = label;
      _awayLoading = false;
    });
  }

  @override
  void dispose() {
    _taxi?.removeListener(_onTaxiChanged);
    _countdownTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _onTaxiChanged() {
    if (!mounted || _resolved || _accepting) return;
    // موقع أحدث وصل من تتبّع الكابتن بعد آخر حساب — أعد حساب المسافة.
    final pollLat = _taxi?.incomingPollLat;
    final pollLng = _taxi?.incomingPollLng;
    if (!_awayLoading &&
        pollLat != null &&
        pollLng != null &&
        (pollLat != _awayDriverLat || pollLng != _awayDriverLng)) {
      unawaited(_loadRoadAwayLabel());
    }
    final stillListed = (_taxi ?? context.read<TaxiProvider>())
        .incomingRequests
        .any((r) => r.id == widget.request.id);
    if (stillListed) {
      _seenInIncomingList = true;
      return;
    }
    if (!_seenInIncomingList) return;
    unawaited(_closeBecauseGone());
  }

  Future<void> _verifyStillAvailable() async {
    final taxi = _taxi ?? context.read<TaxiProvider>();
    try {
      final remote = await taxi.getTaxiRequestById(widget.request.id);
      if (!mounted || _resolved) return;
      if (remote == null ||
          remote.isCancelled ||
          remote.statusKey != 'pending') {
        taxi.handleIncomingCancelled(widget.request.id);
        await _closeBecauseGone(
          showMessage: true,
          message: _goneMessageForRemote(remote),
        );
      }
    } catch (error) {
      if (!mounted || _resolved) return;
      final text = error.toString();
      if (text.contains('لا يمكنك عرض') ||
          text.contains('not available') ||
          text.contains('ألغى') ||
          text.contains('قبله كابتن')) {
        taxi.handleIncomingCancelled(widget.request.id);
        await _closeBecauseGone(
          showMessage: true,
          message: _goneMessageFromError(text),
        );
      }
    }
  }

  String _goneMessageForRemote(dynamic remote) {
    if (remote == null) return 'لم يعد الطلب متاحاً.';
    final key = (remote.statusKey as String? ?? '').trim().toLowerCase();
    if (remote.isCancelled == true || key == 'cancelled' || key == 'canceled') {
      return 'ألغى الزبون الطلب.';
    }
    if (key != 'pending' && key.isNotEmpty) {
      return 'قبله كابتن آخر.';
    }
    return 'لم يعد الطلب متاحاً.';
  }

  String _goneMessageFromError(String text) {
    if (text.contains('قبله كابتن') || text.contains('أخذه كابتن')) {
      return 'قبله كابتن آخر.';
    }
    if (text.contains('ألغى الزبون') && !text.contains('أخذه كابتن')) {
      return 'ألغى الزبون الطلب.';
    }
    return 'لم يعد الطلب متاحاً.';
  }

  Future<void> _closeBecauseGone({
    bool showMessage = true,
    String message = 'لم يعد الطلب متاحاً.',
  }) async {
    if (_resolved) return;
    _resolved = true;
    _countdownTimer?.cancel();
    await TaxiRequestCoordinator.stopAlertSound();
    if (!mounted) return;
    if (showMessage) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
    Navigator.of(context).pop(false);
  }

  Future<void> _onDismiss() async {
    if (_resolved) return;
    _resolved = true;
    _countdownTimer?.cancel();
    await TaxiRequestCoordinator.stopAlertSound();
    if (!mounted) return;
    Navigator.of(context).pop(false);
  }

  Future<void> _onAccept() async {
    if (_resolved || _accepting || _rejecting) return;
    final taxi = context.read<TaxiProvider>();
    if (taxi.isBackendActionPending(widget.request.id)) return;
    setState(() => _accepting = true);
    await TaxiRequestCoordinator.stopAlertSound();
    // لا نفتح شاشة الرحلة هنا — وإلا تُدفع فوق هذه النافذة وpop يغلق الرحلة لا التنبيه.
    final future = handleDriverAcceptRequest(
      context,
      widget.request,
      navigateToTrip: false,
    );
    // بعد الجزء التزامني من acceptRequest تظهر الرحلة فوراً — أغلق التنبيه دون انتظار الشبكة.
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    if (taxi.currentRequest?.id == widget.request.id) {
      _resolved = true;
      _countdownTimer?.cancel();
      Navigator.of(context).pop(true);
      final ok = await future;
      if (!ok) {
        final error = taxi.error ?? '';
        if (error.contains('ألغى') ||
            error.contains('قبله كابتن') ||
            error.contains('أخذه كابتن') ||
            error.contains('لم يعد الطلب') ||
            error.toLowerCase().contains('not available')) {
          // الرحلة تراجعت محلياً؛ لا حاجة لإجراء إضافي هنا.
        }
      }
      return;
    }

    final ok = await future;
    if (!mounted) return;
    setState(() => _accepting = false);
    if (!ok) {
      final error = taxi.error ?? '';
      if (error.contains('ألغى') ||
          error.contains('قبله كابتن') ||
          error.contains('أخذه كابتن') ||
          error.contains('لم يعد الطلب') ||
          error.toLowerCase().contains('not available')) {
        await _closeBecauseGone(showMessage: false);
      }
      return;
    }
    _resolved = true;
    _countdownTimer?.cancel();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _onReject() async {
    if (_resolved || _accepting || _rejecting) return;
    setState(() => _rejecting = true);
    await TaxiRequestCoordinator.stopAlertSound();
    final future = handleDriverRejectRequest(context, widget.request);
    // الاختفاء الفوري من القائمة يحدث قبل انتظار الشبكة.
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    _resolved = true;
    _countdownTimer?.cancel();
    Navigator.of(context).pop(false);
    unawaited(future);
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final customerName = request.customerNameAr.trim().isNotEmpty
        ? request.customerNameAr.trim()
        : 'زبون';
    final awayLabel = _awayLabel;
    final tripDistanceLabel = request.billedDistanceKm > 0
        ? 'الرحلة ${TaxiDistanceCalculator.formatDistanceKm(request.billedDistanceKm)}'
        : null;
    final taxi = context.watch<TaxiProvider>();
    final confirming = taxi.isBackendActionPending(request.id);
    final busy = _accepting || _rejecting || confirming;
    final title = 'طلب تكسي جديد';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_onDismiss());
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF0C4A6E),
                  Color(0xFF1A7A88),
                  Color(0xFF0F172A),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.38, 1.0],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FadeInDown(
                      duration: const Duration(milliseconds: 280),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    height: 1.2,
                                  ),
                                ),
                                if (request.isAdminCustomer) ...[
                                  const SizedBox(height: 8),
                                  const TaxiAdminRequestBadge(
                                    compact: true,
                                    onDark: true,
                                  ),
                                ],
                                const SizedBox(height: 4),
                                const Text(
                                  'اضغط قبول للاستلام فوراً',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _CountdownRing(
                            secondsRemaining: _secondsRemaining,
                            totalSeconds: _timeoutSeconds,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // بدل التمرير: إن لم تكفِ الشاشة يُصغَّر قسم التفاصيل كاملاً
                    // (scaleDown) حتى تظهر كل المعلومات دفعة واحدة على أي جهاز،
                    // ويبقى زرّا قبول/رفض والعنوان بحجمهما الطبيعي الثابت.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          return FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: box.maxWidth,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  FadeInDown(
                                    duration: const Duration(milliseconds: 320),
                                    child: Column(
                                      children: [
                                        _PulsingTaxiIcon(
                                            controller: _pulseController),
                                        const SizedBox(height: 10),
                                        Text(
                                          '🔔 تنبيه صوتي نشط',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.accentLight
                                                .withValues(alpha: 0.95),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FadeInUp(
                                    duration: const Duration(milliseconds: 300),
                                    child: Row(
                                      children: [
                                        TaxiPartyAvatar(
                                          photoUrl: request.customerPhoto,
                                          displayName: customerName,
                                          radius: 28,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                customerName,
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.w900,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  _InfoChip(
                                                      label: request
                                                          .taxiType.labelAr),
                                                  if (_awayLoading)
                                                    const _InfoChip(
                                                        label: 'حساب المسافة…')
                                                  else if (awayLabel != null)
                                                    _InfoChip(
                                                      label: awayLabel,
                                                      highlighted: true,
                                                    ),
                                                  if (tripDistanceLabel != null)
                                                    _InfoChip(
                                                        label:
                                                            tripDistanceLabel),
                                                  TaxiTripKindBadge(
                                                    request: request,
                                                    compact: true,
                                                    onDark: true,
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FadeInUp(
                                    delay: const Duration(milliseconds: 60),
                                    duration: const Duration(milliseconds: 320),
                                    child: Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: 0.11),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.16),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          _RouteRow(
                                            dotColor: AppColors.accent
                                                .withValues(alpha: 0.55),
                                            label: 'من — نقطة الانطلاق',
                                            address: request.pickupAddressAr,
                                          ),
                                          if (_awayLoading) ...[
                                            const SizedBox(height: 8),
                                            const Text(
                                              'جاري حساب مسافة الطريق…',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF7DD3FC),
                                              ),
                                            ),
                                          ] else if (awayLabel != null) ...[
                                            const SizedBox(height: 8),
                                            Text(
                                              awayLabel,
                                              style: const TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF7DD3FC),
                                              ),
                                            ),
                                          ],
                                          if (request.waypoints.isNotEmpty) ...[
                                            const SizedBox(height: 14),
                                            _RouteRow(
                                              dotColor: const Color(0xFFF59E0B),
                                              label: 'توقف',
                                              address: request
                                                  .waypoints.first.address,
                                            ),
                                            if (TaxiRoundTripWaitOptions
                                                .requestWaitBadge(
                                              isRoundTrip: request.isRoundTrip,
                                              hasWaypointStop:
                                                  request.waypoints.isNotEmpty,
                                              waitingMinutes:
                                                  request.waitingMinutes,
                                            ).isNotEmpty) ...[
                                              const SizedBox(height: 8),
                                              Text(
                                                TaxiRoundTripWaitOptions
                                                    .requestWaitBadge(
                                                  isRoundTrip:
                                                      request.isRoundTrip,
                                                  hasWaypointStop: request
                                                      .waypoints.isNotEmpty,
                                                  waitingMinutes:
                                                      request.waitingMinutes,
                                                ),
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFFFBBF24),
                                                ),
                                              ),
                                            ],
                                          ],
                                          const SizedBox(height: 14),
                                          _RouteRow(
                                            dotColor: const Color(0xFFEF4444),
                                            label: 'إلى — الوجهة',
                                            address: request.dropoffAddressAr,
                                          ),
                                          if (request.isRoundTrip &&
                                              request.waypoints.isEmpty &&
                                              TaxiRoundTripWaitOptions
                                                  .durationBadge(
                                                request.waitingMinutes,
                                              ).isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            Text(
                                              TaxiRoundTripWaitOptions
                                                  .durationBadge(
                                                request.waitingMinutes,
                                              ),
                                              style: const TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFFFBBF24),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 14),
                                          Divider(
                                            height: 1,
                                            color: Colors.white
                                                .withValues(alpha: 0.12),
                                          ),
                                          const SizedBox(height: 14),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    request.hurryBumpCount > 0
                                                        ? 'الأجرة (مستعجل)'
                                                        : 'الأجرة التقريبية',
                                                    style: const TextStyle(
                                                      fontFamily: 'Cairo',
                                                      color: Colors.white70,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  if (request.hurryBumpCount >
                                                      0)
                                                    Text(
                                                      'رفعها الزبون ×${request.hurryBumpCount}',
                                                      style: const TextStyle(
                                                        fontFamily: 'Cairo',
                                                        color:
                                                            Color(0xFFFBBF24),
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              Text(
                                                DriverEarningsScreen.moneyLabel(
                                                    request.fare),
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                  color: Color(0xFFFBBF24),
                                                  fontSize: 23,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    FadeInUp(
                      delay: const Duration(milliseconds: 100),
                      duration: const Duration(milliseconds: 320),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: busy ? null : _onReject,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.45),
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: _rejecting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'رفض',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: _AcceptButton(
                              busy: _accepting || confirming,
                              enabled: !busy,
                              onPressed: _onAccept,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'زر الرجوع يغلق الشاشة دون رفض — الطلب يبقى في القائمة',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CountdownRing extends StatelessWidget {
  final int secondsRemaining;
  final int totalSeconds;

  const _CountdownRing({
    required this.secondsRemaining,
    required this.totalSeconds,
  });

  @override
  Widget build(BuildContext context) {
    final progress = secondsRemaining / totalSeconds;
    return SizedBox(
      width: 54,
      height: 54,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 54,
            height: 54,
            child: CircularProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              strokeWidth: 4,
              backgroundColor: Colors.white.withValues(alpha: 0.14),
              color: AppColors.accent,
            ),
          ),
          Text(
            '$secondsRemaining',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Color(0xFFFBBF24),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String label;
  final bool highlighted;

  const _InfoChip({
    required this.label,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.accent.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: highlighted
              ? AppColors.accent.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.14),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: highlighted ? const Color(0xFFFFD58A) : Colors.white,
        ),
      ),
    );
  }
}

class _AcceptButton extends StatelessWidget {
  final bool busy;
  final bool enabled;
  final VoidCallback onPressed;

  const _AcceptButton({
    required this.busy,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.accentGradientLinear,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.38),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(16),
          child: Opacity(
            opacity: enabled ? 1 : 0.72,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Color(0xFF1A1200),
                        ),
                      )
                    : const Text(
                        'قبول الطلب',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: Color(0xFF1A1200),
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

class _PulsingTaxiIcon extends StatelessWidget {
  final AnimationController controller;

  const _PulsingTaxiIcon({required this.controller});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (var i = 0; i < 2; i++)
            AnimatedBuilder(
              animation: controller,
              builder: (context, child) {
                final t = (controller.value + (i * 0.55)) % 1.0;
                final scale = 0.72 + (t * 0.63);
                final opacity = (1 - t) * 0.85;
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.accent
                            .withValues(alpha: 0.35 * opacity.clamp(0.0, 1.0)),
                        width: 2,
                      ),
                    ),
                  ),
                );
              },
            ),
          AnimatedBuilder(
            animation: controller,
            builder: (context, child) {
              final scale = 1 + (controller.value * 0.06);
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.25),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.local_taxi_rounded,
                    size: 32,
                    color: AppColors.accent,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  final Color dotColor;
  final String label;
  final String address;

  const _RouteRow({
    required this.dotColor,
    required this.label,
    required this.address,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: dotColor.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: Colors.white70,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                address.trim().isNotEmpty ? address.trim() : '—',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
