import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../providers/taxi_provider.dart';
import '../../models/taxi_request.dart';
import '../../widgets/taxi_admin_request_badge.dart';
import '../../widgets/taxi_driver_complete_fare_sheet.dart';
import '../../widgets/taxi_navigation_sheet.dart';
import '../../widgets/taxi_open_trip_meter.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_party_contact_buttons.dart';
import '../../widgets/taxi_trip_kind_badge.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_fare_calculator.dart';
import '../../widgets/taxi_trip_stage_strip.dart';
import '../../utils/taxi_round_trip_wait_options.dart';
import '../../utils/taxi_stop_wait_options.dart';

/// شاشة الرحلات للسائق — تُعرض مضمّنة داخل «رحلاتي» أو مستقلة.
class DriverTripScreen extends StatelessWidget {
  const DriverTripScreen({
    super.key,
    this.embedded = false,
    this.filterIndex = 0,
    this.initialTabIndex = 0,
  });

  /// داخل صفحة رحلاتي: بدون AppBar مكرر.
  final bool embedded;

  /// 0 نشطة / 1 مكتملة / 2 ملغاة — يُستخدم في الوضع المضمّن.
  final int filterIndex;

  /// توافق قديم مع تبويب مستقل (غير مضمّن).
  final int initialTabIndex;

  @override
  Widget build(BuildContext context) {
    final taxi = context.watch<TaxiProvider>();
    final active = taxi.visibleTaxiActiveRequests;
    final completed = taxi.visibleTaxiCompletedRequests;
    final cancelled = taxi.visibleTaxiCancelledRequests;

    if (embedded) {
      final index = filterIndex.clamp(0, 2);
      switch (index) {
        case 1:
          return _CompletedTripsTab(completed: completed);
        case 2:
          return _CancelledTripsTab(cancelled: cancelled);
        case 0:
        default:
          return _ActiveTripsTab(active: active);
      }
    }

    return DefaultTabController(
      length: 3,
      initialIndex: initialTabIndex.clamp(0, 2),
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          title: const Text(
            'الرحلات',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
          ),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          bottom: TabBar(
            labelStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: const TextStyle(fontFamily: 'Cairo'),
            indicatorColor: AppColors.accent,
            labelColor: AppColors.accent,
            unselectedLabelColor: Colors.grey,
            tabs: [
              Tab(text: 'نشطة (${active.length})'),
              Tab(text: 'مكتملة (${completed.length})'),
              Tab(text: 'ملغاة (${cancelled.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ActiveTripsTab(active: active),
            _CompletedTripsTab(completed: completed),
            _CancelledTripsTab(cancelled: cancelled),
          ],
        ),
      ),
    );
  }
}

// ── تبويب الرحلات النشطة ──────────────────────────────────────────────────

class _ActiveTripsTab extends StatelessWidget {
  final List<TaxiRequest> active;
  const _ActiveTripsTab({required this.active});

  @override
  Widget build(BuildContext context) {
    if (active.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.route_rounded, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'لا توجد رحلة نشطة',
              style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey),
            ),
            SizedBox(height: 8),
            Text(
              'بعد قبول طلب ستظهر الرحلة هنا',
              style: TextStyle(
                  fontFamily: 'Cairo', fontSize: 13, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: active.length,
      itemBuilder: (context, i) => DriverActiveTripCard(request: active[i]),
    );
  }
}

class DriverActiveTripCard extends StatefulWidget {
  final TaxiRequest request;
  const DriverActiveTripCard({super.key, required this.request});

  @override
  State<DriverActiveTripCard> createState() => _DriverActiveTripCardState();
}

class _DriverActiveTripCardState extends State<DriverActiveTripCard> {
  bool _isBusy = false;

  String get _nextActionLabel {
    final req = widget.request;
    switch (req.statusKey) {
      case 'accepted':
      case 'on_way':
        return 'وصلت لموقع الزبون';
      case 'arrived':
        return req.isOpenTrip
            ? 'صعد زبون — بدء العداد'
            : 'الزبون ركب — بدء الرحلة';
      case 'picked_up':
      case 'in_progress':
        return req.isBazaarDelivery
            ? 'وصلت للبازار — تحصيل أجرة الذهاب'
            : req.isRoundTrip
                ? 'وصلت للوجهة — بدء انتظار العودة'
                : 'تم الوصول — إنهاء الرحلة';
      case 'return_waiting':
        return req.isBazaarDelivery
            ? 'بدء العودة المجانية'
            : 'بدء العودة لنقطة الانطلاق';
      case 'return_on_way':
        return req.isRoundTrip && !req.isBazaarDelivery
            ? 'وصلت لنقطة انطلاق الزبون'
            : 'وصلت لموقع الزبون';
      case 'return_arrived':
        return req.isBazaarDelivery
            ? 'إنهاء — العودة مجانية'
            : 'إنهاء الرحلة';
      case 'cancel_requested':
        return 'موافقة الإلغاء';
      default:
        return '';
    }
  }

  Future<void> _openNavigationFor(TaxiRequest req) async {
    await openTaxiNavigation(context, request: req);
  }

  int _suggestedCompleteFare(TaxiRequest req) {
    if (req.statusKey == 'return_arrived' && req.isBazaarDelivery) return 0;
    if (req.isOpenTrip && (req.isPickedUp || req.statusKey == 'in_progress')) {
      // نفس تقريب نهاية الرحلة على السيرفر (أقرب 250).
      return TaxiFareCalculator.roundFareToNearestStep(req.openTripFareNow);
    }
    if (req.isBazaarDelivery &&
        (req.statusKey == 'picked_up' || req.statusKey == 'in_progress')) {
      return req.outboundHalfDue;
    }
    if (req.returnFareDue > 0 && req.isReturnArrived) return req.returnFareDue;
    if (req.displayedFare > 0) return req.displayedFare;
    return req.fare;
  }

  bool _isFreeReturnComplete(TaxiRequest req) =>
      req.statusKey == 'return_arrived' && req.isBazaarDelivery;

  bool _allowZeroFareComplete(TaxiRequest req) =>
      _isFreeReturnComplete(req) ||
      (req.isReturnArrived && req.returnFareDue <= 0);

  Future<int?> _promptCollectedFare(TaxiRequest req) async {
    final result = await showTaxiDriverCompleteFareSheet(
      context,
      suggestedFare: _suggestedCompleteFare(req),
      allowFareEdit: !_isFreeReturnComplete(req),
      isFreeReturn: _isFreeReturnComplete(req),
      allowZeroFare: _allowZeroFareComplete(req),
      title: req.isBazaarDelivery &&
              (req.statusKey == 'picked_up' || req.statusKey == 'in_progress')
          ? 'تحصيل أجرة الذهاب'
          : 'إنهاء الرحلة',
    );
    return result?.fare;
  }

  Future<void> _advance(TaxiProvider taxi) async {
    if (_isBusy || taxi.isBackendActionPending(widget.request.id)) return;

    final id = widget.request.id;
    final req = widget.request;
    final statusAtTap = req.statusKey;

    // حوار الأجرة فقط يحتاج انتظار المستخدم — بعده الواجهة تتقدّم فوراً.
    int? collectedFare;
    // ذهاب وعودة: التحصيل عند نهاية العودة فقط (ليس عند الوصول للوجهة).
    final needsFare = statusAtTap == 'return_arrived' ||
        ((statusAtTap == 'picked_up' || statusAtTap == 'in_progress') &&
            !req.isRoundTrip);
    if (needsFare) {
      setState(() => _isBusy = true);
      try {
        collectedFare = await _promptCollectedFare(req);
        if (!mounted || collectedFare == null) return;
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
    }

    setState(() => _isBusy = true);

    unawaited(() async {
      try {
        switch (statusAtTap) {
          case 'accepted':
          case 'on_way':
            await taxi.markTaxiArrived(id);
            break;
          case 'arrived':
            await taxi.markTaxiPickedUp(id);
            break;
          case 'picked_up':
          case 'in_progress':
            if (req.isBazaarDelivery) {
              final ok = await taxi.completeBazaarOutbound(
                id,
                collectedFare: collectedFare,
              );
              if (ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: const Text(
                      'اكتملت رحلة الذهاب — سيعيدك كابتن آخر بكود الرحلة.',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                    backgroundColor: AppColors.success,
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            } else if (req.isRoundTrip) {
              await taxi.markTaxiReturnWaiting(id);
            } else {
              await taxi.completeTaxiRequest(id, collectedFare: collectedFare);
            }
            break;
          case 'return_waiting':
            await taxi.markTaxiReturnOnWay(id);
            break;
          case 'return_on_way':
            await taxi.markTaxiReturnArrived(id);
            break;
          case 'return_arrived':
            await taxi.completeTaxiRequest(id, collectedFare: collectedFare);
            break;
          case 'cancel_requested':
            await taxi.approveTaxiCancellationByDriver(id);
            break;
        }
      } catch (error) {
        debugPrint('_advance error: $error');
        if (!mounted) return;
        // أخطاء التأكيد العابر لا تُظهر فشلاً — الزر يبقى مقفولاً حتى ينتهي التأكيد.
        if (taxi.isBackendActionPending(id)) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              taxiFriendlyError(
                error,
                fallback: 'تعذر تحديث الرحلة الآن. حاول مرة أخرى.',
              ),
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            backgroundColor: Colors.red,
          ),
        );
      } finally {
        if (mounted) {
          setState(() => _isBusy = taxi.isBackendActionPending(id));
        }
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final taxi = context.watch<TaxiProvider>();
    final req = widget.request;
    final actionLocked = _isBusy || taxi.isBackendActionPending(req.id);
    final isCancelRequested = req.statusKey == 'cancel_requested';
    final showNav = req.statusKey == 'accepted' ||
        req.statusKey == 'on_way' ||
        req.statusKey == 'picked_up' ||
        req.statusKey == 'arrived' ||
        req.statusKey == 'return_waiting' ||
        req.statusKey == 'return_on_way' ||
        req.statusKey == 'return_arrived';
    final showTransfer = req.statusKey == 'accepted' ||
        req.statusKey == 'on_way' ||
        req.statusKey == 'arrived';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // رقم الطلب + شارة الحالة
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        req.requestNumber.isNotEmpty
                            ? req.requestNumber
                            : 'TX',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: AppColors.textPrimary,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'رقم الطلب',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(maxWidth: 190),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    req.driverStatusLabelAr,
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
              ],
            ),
            const SizedBox(height: 8),
            // نوع الرحلة: عادية / نقاط توقف / مفتوحة (عداد)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _TripTypeBadge(request: req),
            ),
            const SizedBox(height: 14),

            // اسم الزبون
            Row(
              children: [
                TaxiPartyAvatar(
                  photoUrl: req.customerPhoto,
                  displayName: req.customerNameAr,
                  radius: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'اسم الزبون',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      Text(
                        req.customerNameAr.trim().isNotEmpty
                            ? req.customerNameAr
                            : 'زبون',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                          height: 1.2,
                        ),
                      ),
                      if (req.isAdminCustomer) ...[
                        const SizedBox(height: 4),
                        const TaxiAdminRequestBadge(compact: true),
                      ],
                    ],
                  ),
                ),
                Text(
                  req.isOpenTrip ? 'عداد' : '${req.fare} د.ع',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (req.customerPhone.trim().isNotEmpty)
              _CustomerPhoneRow(
                phone: req.customerPhone,
                isBazaar: req.isBazaarDelivery,
              ),
            const SizedBox(height: 10),
            TaxiPartyContactButtons(
              requestId: req.id,
              otherPartyName: req.customerNameAr,
              externalPhone: req.customerPhone.trim().isNotEmpty
                  ? req.customerPhone
                  : null,
              chatLabel: 'مراسلة',
              callLabel: TaxiLabels.driverCallLabel,
              externalCallDefault: true,
            ),
            const SizedBox(height: 14),

            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TaxiTripKindBadge(request: req),
            ),
            const SizedBox(height: 10),

            // مسار الأماكن
            _TripRouteTimeline(
              pickupAddress: req.pickupAddressAr,
              dropoffAddress: req.dropoffAddressAr,
              stopAddress: req.waypoints.isNotEmpty
                  ? req.waypoints.first.address
                  : null,
              stopWaitMinutes: req.waypoints.isNotEmpty
                  ? req.waitingMinutes
                  : null,
              waitBadgeLabel: req.isRoundTrip && req.waypoints.isEmpty
                  ? TaxiRoundTripWaitOptions.durationBadge(req.waitingMinutes)
                  : null,
            ),

            if (req.isOpenTrip && req.isPickedUp) ...[
              const SizedBox(height: 12),
              TaxiOpenTripMeter(request: req, compact: true),
            ],

            if (isCancelRequested) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.3),
                  ),
                ),
                child: const Text(
                  'الزبون طلب إلغاء الرحلة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            if (isCancelRequested)
              Row(
                children: [
                  Expanded(
                    child: _DriverActionButton(
                      label: 'موافقة الإلغاء',
                      icon: Icons.check_rounded,
                      color: Colors.red.shade600,
                      filled: true,
                      isLoading: actionLocked,
                      onTap: actionLocked ? null : () => _advance(taxi),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DriverActionButton(
                      label: 'رفض الإلغاء',
                      icon: Icons.close_rounded,
                      color: AppColors.success,
                      filled: true,
                      isLoading: false,
                      onTap: actionLocked
                          ? null
                          : () {
                              final messenger = ScaffoldMessenger.of(context);
                              unawaited(() async {
                                try {
                                  await taxi.rejectTaxiCancellationByDriver(req.id);
                                } catch (error) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        taxiFriendlyError(
                                          error,
                                          fallback:
                                              'تعذر رفض الإلغاء. حاول مرة أخرى.',
                                        ),
                                        style: const TextStyle(fontFamily: 'Cairo'),
                                      ),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              }());
                            },
                    ),
                  ),
                ],
              )
            else if (_nextActionLabel.isNotEmpty)
              Column(
                children: [
                  Row(
                    children: [
                      if (showNav) ...[
                        Expanded(
                          child: _DriverActionButton(
                            label: TaxiLabels.driverOpenMapsShortLabel,
                            icon: Icons.navigation_rounded,
                            color: AppColors.primary,
                            filled: false,
                            isLoading: false,
                            onTap: actionLocked
                                ? null
                                : () => _openNavigationFor(req),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: _DriverActionButton(
                          label: actionLocked
                              ? 'جاري التأكيد…'
                              : _nextActionLabel,
                          icon: _nextActionIcon,
                          color: AppColors.primary,
                          filled: true,
                          isLoading: actionLocked,
                          onTap: actionLocked ? null : () => _advance(taxi),
                        ),
                      ),
                    ],
                  ),
                  if (showTransfer) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _DriverTransferButton(
                            enabled: !actionLocked,
                            onTap: () => _confirmTransfer(taxi, req),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DriverCancelTripButton(
                            enabled: !actionLocked,
                            onTap: () => _confirmDriverCancel(taxi, req),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  IconData get _nextActionIcon {
    switch (widget.request.statusKey) {
      case 'accepted':
        return Icons.directions_car_rounded;
      case 'on_way':
        return Icons.my_location_rounded;
      case 'arrived':
        return Icons.person_add_alt_1_rounded;
      case 'picked_up':
      case 'in_progress':
        return Icons.flag_rounded;
      case 'cancel_requested':
        return Icons.check_rounded;
      default:
        return Icons.arrow_forward_rounded;
    }
  }

  Future<void> _confirmTransfer(TaxiProvider taxi, TaxiRequest req) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'تحويل الرحلة؟',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'هل تريد تحويل هذه الرحلة لكابتن آخر؟',
          style: TextStyle(fontFamily: 'Cairo', height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'تحويل',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                color: Colors.deepOrange,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    // الإزالة الفورية من واجهة الكابتن قبل انتظار الشبكة.
    final future = taxi.transferRequest(req.id);
    await Future<void>.delayed(Duration.zero);
    if (mounted) setState(() => _isBusy = false);

    unawaited(() async {
      final ok = await future;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'تم تحويل الرحلة إلى كباتن آخرين'
                : (taxi.error ?? 'تعذر تحويل الرحلة'),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: ok ? Colors.green : Colors.red,
        ),
      );
    }());
  }

  Future<void> _confirmDriverCancel(TaxiProvider taxi, TaxiRequest req) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'إلغاء الرحلة؟',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ستُلغى الرحلة فوراً ويحتاج الزبون طلب رحلة جديدة. '
              'سيُرسل السبب للإدارة للمراجعة (موافقة بلا عقوبة أو رفض مع عقوبة).',
              style: TextStyle(fontFamily: 'Cairo', height: 1.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'اكتب سبب الإلغاء...',
                hintStyle: TextStyle(fontFamily: 'Cairo'),
                border: OutlineInputBorder(),
              ),
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () {
              if (reasonController.text.trim().length < 3) return;
              Navigator.pop(ctx, true);
            },
            child: const Text(
              'تأكيد الإلغاء',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                color: Color(0xFFE53935),
              ),
            ),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true || !mounted) return;
    if (reason.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يرجى كتابة سبب الإلغاء',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    final future = taxi.driverCancelRequest(req.id, reason: reason);
    await Future<void>.delayed(Duration.zero);
    if (mounted) setState(() => _isBusy = false);

    unawaited(() async {
      final ok = await future;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'تم إلغاء الرحلة — بانتظار مراجعة الإدارة'
                : (taxi.error ?? 'تعذر إلغاء الرحلة'),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: ok ? AppColors.accent : Colors.red,
        ),
      );
    }());
  }
}

// ── تبويب الرحلات المكتملة ────────────────────────────────────────────────

class _CompletedTripsTab extends StatelessWidget {
  final List<TaxiRequest> completed;
  const _CompletedTripsTab({required this.completed});

  @override
  Widget build(BuildContext context) {
    if (completed.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.checkmark_seal, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'لا توجد رحلات مكتملة بعد',
              style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: completed.length,
      itemBuilder: (context, i) {
        return _DriverHistoryTripCard(
          req: completed[i],
          accent: AppColors.primary,
          showMessage: true,
        );
      },
    );
  }
}

// ── تبويب الرحلات الملغاة ────────────────────────────────────────────────

class _CancelledTripsTab extends StatelessWidget {
  final List<TaxiRequest> cancelled;
  const _CancelledTripsTab({required this.cancelled});

  @override
  Widget build(BuildContext context) {
    if (cancelled.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.clear_circled, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'لا توجد رحلات ملغاة',
              style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: cancelled.length,
      itemBuilder: (context, i) {
        return _DriverHistoryTripCard(
          req: cancelled[i],
          accent: const Color(0xFFE53935),
          showMessage: true,
        );
      },
    );
  }
}

class _DriverHistoryTripCard extends StatelessWidget {
  final TaxiRequest req;
  final Color accent;
  final bool showMessage;

  const _DriverHistoryTripCard({
    required this.req,
    required this.accent,
    this.showMessage = false,
  });

  String get _customerLabel {
    final name = req.customerNameAr.trim();
    if (name.isNotEmpty) return name;
    return 'زبون';
  }

  String get _whenLabel {
    final dt = req.completedAt ?? req.createdAt;
    if (dt == null) return '';
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final t =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    if (day == today) return 'اليوم · $t';
    if (day == today.subtract(const Duration(days: 1))) return 'أمس · $t';
    final d =
        '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')}';
    return '$d · $t';
  }

  @override
  Widget build(BuildContext context) {
    final km = req.billedDistanceKm;
    final distance = km > 0 ? '${km.toStringAsFixed(1)} كم' : null;
    final cancelReason = (req.cancellationReason ?? req.cancelRequestReason ?? '')
        .trim();
    final isCancelled = req.statusKey == 'cancelled';
    const cancelRed = Color(0xFFE53935);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (isCancelled)
            const PositionedDirectional(
              end: 0,
              top: 0,
              bottom: 0,
              child: SizedBox(
                width: 4,
                child: ColoredBox(color: cancelRed),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              isCancelled ? 18 : 16,
              14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            req.requestNumber.isNotEmpty
                                ? req.requestNumber
                                : 'TX',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                              color: AppColors.textPrimary,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'رقم الطلب',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      constraints: const BoxConstraints(maxWidth: 160),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        req.driverStatusLabelAr,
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
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    TaxiPartyAvatar(
                      photoUrl: req.customerPhoto,
                      displayName: _customerLabel,
                      radius: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'اسم الزبون',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade500,
                            ),
                          ),
                          Text(
                            _customerLabel,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textPrimary,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      req.isOpenTrip && req.isPickedUp
                          ? 'عداد'
                          : '${req.displayedFare} د.ع',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TaxiTripKindBadge(request: req),
                ),
                const SizedBox(height: 14),
                _TripRouteTimeline(
                  pickupAddress: req.pickupAddressAr,
                  dropoffAddress: req.dropoffAddressAr,
                  stopAddress: req.waypoints.isNotEmpty
                      ? req.waypoints.first.address
                      : null,
                  stopWaitMinutes: req.waypoints.isNotEmpty
                      ? req.waitingMinutes
                      : null,
                  waitBadgeLabel: req.isRoundTrip && req.waypoints.isEmpty
                      ? TaxiRoundTripWaitOptions.durationBadge(
                          req.waitingMinutes,
                        )
                      : null,
                ),
                if (distance != null || _whenLabel.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Color(0xFFEEF2F4)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (distance != null) ...[
                        Icon(Icons.route_rounded,
                            size: 16, color: Colors.grey.shade500),
                        const SizedBox(width: 6),
                        Text(
                          distance,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (_whenLabel.isNotEmpty) ...[
                        Icon(Icons.access_time_rounded,
                            size: 16, color: Colors.grey.shade500),
                        const SizedBox(width: 6),
                        Text(
                          _whenLabel,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                if (isCancelled && cancelReason.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: cancelRed.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: cancelRed.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'سبب الإلغاء: $cancelReason',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              color: cancelRed,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: cancelRed,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (showMessage && req.id.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  TaxiPartyContactButtons(
                    requestId: req.id,
                    otherPartyName: _customerLabel,
                    externalPhone: req.customerPhone.trim().isNotEmpty
                        ? req.customerPhone
                        : null,
                    chatLabel: 'مراسلة الزبون',
                    callLabel: TaxiLabels.driverCallLabel,
                    bothOutlined: true,
                    externalCallDefault: true,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TripRouteTimeline extends StatelessWidget {
  final String pickupAddress;
  final String dropoffAddress;
  final String? stopAddress;
  final int? stopWaitMinutes;
  final String? waitBadgeLabel;

  const _TripRouteTimeline({
    required this.pickupAddress,
    required this.dropoffAddress,
    this.stopAddress,
    this.stopWaitMinutes,
    this.waitBadgeLabel,
  });

  @override
  Widget build(BuildContext context) {
    final hasStop = stopAddress != null && stopAddress!.trim().isNotEmpty;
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
                height: hasStop ? 26 : 28,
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
              if (hasStop) ...[
                const Icon(Icons.flag_rounded,
                    size: 20, color: Color(0xFFF59E0B)),
                Container(
                  width: 2,
                  height: 26,
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.accent.withValues(alpha: 0.55),
                        AppColors.accent.withValues(alpha: 0.9),
                      ],
                    ),
                  ),
                ),
              ],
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
                TaxiLabels.driverPickupLabel,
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
              if (hasStop) ...[
                const SizedBox(height: 14),
                Text(
                  'نقطة التوقف',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade500,
                  ),
                ),
                Text(
                  stopAddress!,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFB45309),
                    height: 1.35,
                  ),
                ),
                if (TaxiStopWaitOptions.durationBadge(stopWaitMinutes)
                    .isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    TaxiStopWaitOptions.durationBadge(stopWaitMinutes),
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.amber.shade800,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              Text(
                TaxiLabels.driverDropoffLabel,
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
              if (waitBadgeLabel != null && waitBadgeLabel!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  waitBadgeLabel!,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.amber.shade800,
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

// ── أزرار إجراءات الرحلة ─────────────────────────────────────────────────

class _DriverActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool filled;
  final bool isLoading;
  final VoidCallback? onTap;

  const _DriverActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.filled,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !isLoading;
    final bg = filled
        ? color
        : color.withValues(alpha: 0.08);
    final fg = filled ? Colors.white : color;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          height: 52,
          decoration: BoxDecoration(
            color: enabled ? bg : bg.withValues(alpha: filled ? 0.45 : 0.04),
            borderRadius: BorderRadius.circular(16),
            border: filled
                ? null
                : Border.all(
                    color: color.withValues(alpha: enabled ? 0.35 : 0.15),
                    width: 1.4,
                  ),
            boxShadow: filled && enabled
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: fg,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 18, color: fg),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: fg,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _DriverTransferButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _DriverTransferButton({
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4ED),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFFD8BF)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.group_rounded,
                size: 18,
                color: enabled
                    ? Colors.deepOrange.shade700
                    : Colors.deepOrange.shade200,
              ),
              const SizedBox(width: 8),
              Text(
                TaxiLabels.driverTransferTripLabel,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: enabled
                      ? Colors.deepOrange.shade700
                      : Colors.deepOrange.shade200,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DriverCancelTripButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _DriverCancelTripButton({
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFFFEBEE),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFFCDD2)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.cancel_rounded,
                size: 18,
                color: enabled
                    ? const Color(0xFFC62828)
                    : const Color(0xFFEF9A9A),
              ),
              const SizedBox(width: 8),
              Text(
                'إلغاء الرحلة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: enabled
                      ? const Color(0xFFC62828)
                      : const Color(0xFFEF9A9A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صف رقم الزبون — يعرض الرقم + زر نسخ فقط (زر واتساب موجود في أزرار التواصل).
class _CustomerPhoneRow extends StatelessWidget {
  const _CustomerPhoneRow({required this.phone, this.isBazaar = false});

  final String phone;
  final bool isBazaar;

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: phone));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم نسخ رقم الزبون',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        backgroundColor: Colors.black87,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF25D366).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF25D366).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.phone_in_talk_rounded,
              size: 16, color: Color(0xFF1DA851)),
          const SizedBox(width: 8),
          Text(
            isBazaar ? 'رقم الزبون:' : 'رقم الزبون:',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
                letterSpacing: 0.4,
              ),
            ),
          ),
          IconButton(
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy_rounded,
                size: 17, color: Colors.grey),
            tooltip: 'نسخ الرقم',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

/// شارة نوع الرحلة — تميّز للكابتن بين الرحلة العادية ورحلة نقاط التوقف
/// والرحلة المفتوحة (عداد) داخل بطاقات الرحلات النشطة.
class _TripTypeBadge extends StatelessWidget {
  final TaxiRequest request;

  const _TripTypeBadge({required this.request});

  @override
  Widget build(BuildContext context) {
    late final String label;
    late final Color color;
    late final IconData icon;

    if (request.isOpenTrip) {
      label = 'رحلة مفتوحة · عداد';
      color = const Color(0xFF68C828);
      icon = Icons.speed_rounded;
    } else if (request.waypoints.isNotEmpty) {
      label = 'رحلة بنقاط توقف';
      color = const Color(0xFFF01008);
      icon = Icons.multiple_stop_rounded;
    } else {
      label = 'رحلة عادية';
      color = const Color(0xFF5F6B76);
      icon = Icons.local_taxi_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
