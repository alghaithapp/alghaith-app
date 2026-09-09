import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../models/taxi_request.dart';

/// شريط مراحل الرحلة للزبون — الحقيقة على الشاشة لا على الإشعار فقط.
class TaxiTripStageStrip extends StatelessWidget {
  final String statusKey;
  final bool isRoundTrip;

  const TaxiTripStageStrip({
    super.key,
    required this.statusKey,
    this.isRoundTrip = false,
  });

  static const _oneWayLabels = [
    'انتظار',
    'وافق',
    'وصل',
    'في الطريق',
    'اكتملت',
  ];

  /// ذهاب وعودة: بعد الوجهة تظهر مرحلة العودة لنقطة انطلاق الزبون.
  static const _roundTripLabels = [
    'انتظار',
    'وافق',
    'وصل',
    'الذهاب',
    'العودة',
    'اكتملت',
  ];

  List<String> get _labels =>
      isRoundTrip ? _roundTripLabels : _oneWayLabels;

  int get _index {
    if (isRoundTrip) {
      switch (statusKey) {
        case 'pending':
        case 'new':
          return 0;
        case 'accepted':
        case 'on_way':
          return 1;
        case 'arrived':
          return 2;
        case 'picked_up':
        case 'in_progress':
          return 3;
        case 'return_waiting':
        case 'return_on_way':
        case 'return_arrived':
          return 4;
        case 'completed':
        case 'done':
        case 'finished':
          return 5;
        default:
          return 0;
      }
    }

    switch (statusKey) {
      case 'pending':
      case 'new':
        return 0;
      case 'accepted':
      case 'on_way':
        return 1;
      case 'arrived':
        return 2;
      case 'picked_up':
      case 'in_progress':
      case 'return_waiting':
      case 'return_on_way':
      case 'return_arrived':
        return 3;
      case 'completed':
      case 'done':
      case 'finished':
        return 4;
      default:
        return 0;
    }
  }

  bool get _isCancelled =>
      statusKey == 'cancelled' ||
      statusKey.startsWith('cancelled');

  @override
  Widget build(BuildContext context) {
    if (_isCancelled) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'أُلغيت الرحلة',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            color: Color(0xFFB91C1C),
          ),
        ),
      );
    }

    final labels = _labels;
    final current = _index;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0)
                Expanded(
                  child: Container(
                    height: 3,
                    color: i <= current
                        ? AppColors.primary
                        : const Color(0xFFE5E7EB),
                  ),
                ),
              _dot(i <= current, i == current),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: isRoundTrip ? 10 : 11,
                    fontWeight:
                        i == current ? FontWeight.w800 : FontWeight.w600,
                    color: i <= current
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _dot(bool reached, bool current) {
    return Container(
      width: current ? 14 : 10,
      height: current ? 14 : 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: reached ? AppColors.primary : const Color(0xFFE5E7EB),
        border: current
            ? Border.all(color: AppColors.primary, width: 2)
            : null,
      ),
    );
  }
}

String taxiCustomerNextHint(TaxiRequest request) {
  switch (request.statusKey) {
    case 'pending':
    case 'new':
      return 'نبحث عن أقرب كابتن. يتقدم الشريط تلقائياً بعد الموافقة.';
    case 'accepted':
    case 'on_way':
      return 'الكابتن في الطريق إليك. انتظره في موقع الالتقاء.';
    case 'arrived':
      return 'الكابتن وصل وهو بانتظارك الآن.';
    case 'picked_up':
    case 'in_progress':
      if (request.isBazaarDelivery) {
        return 'أنت في الطريق إلى البازار.';
      }
      if (request.isRoundTrip) {
        return 'أنت في الطريق إلى وجهتك. بعدها العودة لنقطة الانطلاق.';
      }
      return 'أنت في الطريق إلى وجهتك.';
    case 'return_waiting':
      if (request.isBazaarDelivery) {
        return 'احفظ كود العودة. العودة مجانية.';
      }
      return 'وصلت للوجهة. بانتظار بدء العودة إلى نقطة انطلاقك.';
    case 'return_on_way':
      if (request.isBazaarDelivery) {
        return 'الكابتن في طريق العودة إليك.';
      }
      return 'الكابتن يعيدك إلى نقطة الانطلاق.';
    case 'return_arrived':
      if (request.isBazaarDelivery) {
        return 'الكابتن وصل للعودة.';
      }
      return 'وصلت لنقطة الانطلاق. أنهِ الرحلة.';
    case 'cancel_requested':
      return 'بانتظار رد الكابتن على طلب الإلغاء.';
    default:
      return '';
  }
}

String taxiFriendlyError(
  Object? error, {
  String fallback = 'تعذر إكمال العملية. حاول مرة أخرى.',
}) {
  var text = error?.toString() ?? '';
  text = text
      .replaceFirst('ApiException: ', '')
      .replaceFirst('Exception: ', '')
      .replaceFirst('StateError: ', '')
      .replaceFirst('Bad state: ', '')
      .trim();
  if (text.isEmpty || text == 'null') return fallback;
  return text;
}
