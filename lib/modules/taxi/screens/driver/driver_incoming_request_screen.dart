import 'dart:async';

import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../utils/taxi_driver_request_actions.dart';
import '../../utils/taxi_stop_wait_options.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_trip_kind_badge.dart';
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
  late final AnimationController _pulseController;
  Timer? _timeout;
  bool _resolved = false;
  bool _accepting = false;
  bool _rejecting = false;
  TaxiProvider? _taxi;
  bool _seenInIncomingList = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _timeout = Timer(const Duration(seconds: 60), () {
      if (mounted && !_resolved) {
        unawaited(_onDismiss());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _taxi = context.read<TaxiProvider>();
      _seenInIncomingList = _taxi!.incomingRequests
          .any((r) => r.id == widget.request.id);
      _taxi?.addListener(_onTaxiChanged);
      unawaited(_verifyStillAvailable());
    });
  }

  @override
  void dispose() {
    _taxi?.removeListener(_onTaxiChanged);
    _timeout?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _onTaxiChanged() {
    if (!mounted || _resolved || _accepting) return;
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
        await _closeBecauseGone();
      }
    } catch (error) {
      if (!mounted || _resolved) return;
      final text = error.toString();
      if (text.contains('لا يمكنك عرض') ||
          text.contains('not available') ||
          text.contains('ألغى')) {
        taxi.handleIncomingCancelled(widget.request.id);
        await _closeBecauseGone();
      }
    }
  }

  Future<void> _closeBecauseGone({bool showMessage = true}) async {
    if (_resolved) return;
    _resolved = true;
    _timeout?.cancel();
    if (!mounted) return;
    if (showMessage) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'ألغى الزبون الطلب أو لم يعد متاحاً.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
    }
    Navigator.of(context).pop(false);
  }

  Future<void> _onDismiss() async {
    if (_resolved) return;
    _resolved = true;
    _timeout?.cancel();
    if (!mounted) return;
    Navigator.of(context).pop(false);
  }

  Future<void> _onAccept() async {
    if (_resolved || _accepting || _rejecting) return;
    setState(() => _accepting = true);
    final ok = await handleDriverAcceptRequest(context, widget.request);
    if (!mounted) return;
    setState(() => _accepting = false);
    if (!ok) {
      final error = context.read<TaxiProvider>().error ?? '';
      if (error.contains('ألغى') ||
          error.contains('أخذه كابتن') ||
          error.contains('لم يعد الطلب') ||
          error.toLowerCase().contains('not available')) {
        await _closeBecauseGone(showMessage: false);
      }
      return;
    }
    _resolved = true;
    _timeout?.cancel();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _onReject() async {
    if (_resolved || _accepting || _rejecting) return;
    setState(() => _rejecting = true);
    await handleDriverRejectRequest(context, widget.request);
    if (!mounted) return;
    setState(() => _rejecting = false);
    await _onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final customerName = request.customerNameAr.trim().isNotEmpty
        ? request.customerNameAr.trim()
        : 'زبون';
    final distanceLabel = request.billedDistanceKm > 0
        ? '${request.billedDistanceKm.toStringAsFixed(1)} كم'
        : null;
    final busy = _accepting || _rejecting;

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
                  Color(0xFF0369A1),
                  Color(0xFF0F172A),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_taxi_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                request.isAdminCustomer
                                    ? 'طلب تكسي — الإدارة'
                                    : 'طلب تكسي جديد',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              const Text(
                                'اضغط قبول للاستلام',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (distanceLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              distanceLabel,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const Spacer(),
                    FadeInDown(
                      duration: const Duration(milliseconds: 350),
                      child: _PulsingTaxiIcon(controller: _pulseController),
                    ),
                    const SizedBox(height: 24),
                    FadeInUp(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TaxiPartyAvatar(
                            photoUrl: request.customerPhoto,
                            displayName: customerName,
                            radius: 28,
                          ),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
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
                              Text(
                                request.taxiType.labelAr,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 6),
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
                    const SizedBox(height: 20),
                    FadeInUp(
                      delay: const Duration(milliseconds: 80),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TaxiTripKindBadge(
                                request: request,
                                onDark: true,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _RouteRow(
                              icon: Icons.trip_origin,
                              iconColor: AppColors.accent,
                              label: 'من',
                              address: request.pickupAddressAr,
                            ),
                            if (request.waypoints.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _RouteRow(
                                icon: Icons.flag_rounded,
                                iconColor: const Color(0xFFF59E0B),
                                label: 'توقف',
                                address: request.waypoints.first.address,
                              ),
                              if (TaxiStopWaitOptions.durationBadge(
                                    request.waitingMinutes,
                                  ).isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  TaxiStopWaitOptions.durationBadge(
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
                            const SizedBox(height: 12),
                            _RouteRow(
                              icon: Icons.place_rounded,
                              iconColor: const Color(0xFFEF4444),
                              label: 'إلى',
                              address: request.dropoffAddressAr,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'الأجرة التقريبية',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    color: Colors.white70,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  DriverEarningsScreen.moneyLabel(request.fare),
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    FadeInUp(
                      delay: const Duration(milliseconds: 120),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: busy ? null : _onReject,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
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
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: busy ? null : _onAccept,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _accepting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'قبول الطلب',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),
                        ],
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

class _PulsingTaxiIcon extends StatelessWidget {
  final AnimationController controller;

  const _PulsingTaxiIcon({required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final scale = 1 + (controller.value * 0.08);
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.14),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.35),
                  blurRadius: 28,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: const Icon(
              Icons.local_taxi_rounded,
              size: 56,
              color: Colors.white,
            ),
          ),
        );
      },
    );
  }
}

class _RouteRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String address;

  const _RouteRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.address,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: iconColor, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: Colors.white54,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                address.trim().isNotEmpty ? address.trim() : '—',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
