import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// شريط تقدم الكابتن نحو الهدف (موقع الزبون أو الوجهة) مع الوقت المتبقي.
class TaxiCaptainProgress extends StatelessWidget {
  const TaxiCaptainProgress({
    super.key,
    required this.progress,
    required this.label,
    this.etaLabel,
    this.endLabel = 'الوجهة',
  });

  /// 0..1 — نسبة اقتراب الكابتن من الهدف.
  final double progress;
  final String label;
  final String? etaLabel;
  final String endLabel;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF2FAEC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCDEAA8)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF2E5C12),
                  ),
                ),
              ),
              if (etaLabel != null && etaLabel!.isNotEmpty)
                Text(
                  etaLabel!,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primaryDark,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final carStart = (w * p - 15).clamp(0.0, w - 30);
              return SizedBox(
                height: 26,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PositionedDirectional(
                      start: 0,
                      end: 0,
                      top: 11,
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDFE9D5),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: 0,
                      width: w * p,
                      top: 11,
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF8EDE57), AppColors.primary],
                          ),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: carStart,
                      top: 0,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(
                            color: AppColors.primary,
                            width: 2.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.directions_car_rounded,
                          size: 14,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      end: -1,
                      top: 6,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.accent,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'الكابتن',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF7A8B72),
                ),
              ),
              Text(
                endLabel,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF7A8B72),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
