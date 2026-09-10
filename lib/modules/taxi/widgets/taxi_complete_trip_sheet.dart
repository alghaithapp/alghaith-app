import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

const _muted = Color(0xFF6B7C80);
const _line = Color(0xFFD7E0E3);
const _ok = Color(0xFF1B7A4E);

/// ورقة تأكيد إنهاء الرحلة للزبون. تعيد `true` عند التأكيد.
Future<bool> showTaxiCompleteTripSheet(
  BuildContext context, {
  required String pickupAddress,
  required String dropoffAddress,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x7A0A161C),
    builder: (ctx) => _TaxiCompleteTripSheet(
      pickupAddress: pickupAddress,
      dropoffAddress: dropoffAddress,
    ),
  );
  return result == true;
}

class _TaxiCompleteTripSheet extends StatelessWidget {
  const _TaxiCompleteTripSheet({
    required this.pickupAddress,
    required this.dropoffAddress,
  });

  final String pickupAddress;
  final String dropoffAddress;

  @override
  Widget build(BuildContext context) {
    final pickup = pickupAddress.trim().isEmpty
        ? 'نقطة الانطلاق'
        : pickupAddress.trim();
    final dropoff = dropoffAddress.trim().isEmpty
        ? 'الوجهة'
        : dropoffAddress.trim();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD8DEE2),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _ok.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: _ok,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'إنهاء الرحلة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: Color(0xFF152024),
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'هل وصلت إلى وجهتك وتريد إنهاء الرحلة الآن؟',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13.5,
                                height: 1.5,
                                color: _muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F8F9),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _line, width: 1.5),
                    ),
                    child: Column(
                      children: [
                        _AddressRow(
                          label: 'من',
                          address: pickup,
                          color: AppColors.primary,
                          glow: AppColors.primary.withValues(alpha: 0.15),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Divider(
                            height: 1,
                            color: Colors.grey.shade300,
                          ),
                        ),
                        _AddressRow(
                          label: 'إلى',
                          address: dropoff,
                          color: AppColors.accent,
                          glow: AppColors.accent.withValues(alpha: 0.18),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '!',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              height: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'استخدم هذا الخيار إذا نسي الكابتن إكمال الطلب. بعد التأكيد تُغلق الرحلة ويُتاح تقييم الكابتن.',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              height: 1.55,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF4FA01A),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        flex: 10,
                        child: SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFEEF2F4),
                              foregroundColor: const Color(0xFF152024),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              'رجوع',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 14,
                        child: SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            style: FilledButton.styleFrom(
                              backgroundColor: _ok,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              'نعم، أنهيت الرحلة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _AddressRow extends StatelessWidget {
  const _AddressRow({
    required this.label,
    required this.address,
    required this.color,
    required this.glow,
  });

  final String label;
  final String address;
  final Color color;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.only(top: 5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(color: glow, blurRadius: 0, spreadRadius: 4),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _muted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                address,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                  color: Color(0xFF152024),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
