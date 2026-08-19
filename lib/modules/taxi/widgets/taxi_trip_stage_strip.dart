import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../models/taxi_request.dart';

/// شريط مراحل الرحلة للزبون — الحقيقة على الشاشة لا على الإشعار فقط.
class TaxiTripStageStrip extends StatelessWidget {
  final String statusKey;

  const TaxiTripStageStrip({super.key, required this.statusKey});

  static const _labels = [
    'انتظار',
    'وافق',
    'وصل',
    'في الطريق',
    'اكتملت',
  ];

  int get _index {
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

    final current = _index;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < _labels.length; i++) ...[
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
            for (var i = 0; i < _labels.length; i++)
              Expanded(
                child: Text(
                  _labels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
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
      return request.isBazaarDelivery
          ? 'أنت في الطريق إلى البازار.'
          : 'أنت في الطريق إلى وجهتك.';
    case 'return_waiting':
      return 'احفظ كود العودة. العودة مجانية.';
    case 'return_on_way':
      return 'الكابتن في طريق العودة إليك.';
    case 'return_arrived':
      return 'الكابتن وصل للعودة.';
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
