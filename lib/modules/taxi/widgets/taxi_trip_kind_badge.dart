import 'package:flutter/material.dart';

import '../models/taxi_request.dart';
import '../../../core/theme/app_colors.dart';

/// شارة نوع الرحلة للكابتن (ذهاب فقط / ذهاب وعودة / …).
class TaxiTripKindBadge extends StatelessWidget {
  const TaxiTripKindBadge({
    super.key,
    required this.request,
    this.compact = false,
    this.onDark = false,
  });

  final TaxiRequest request;
  final bool compact;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final isRound = request.isRoundTrip && !request.isOpenTrip;
    final isOpen = request.isOpenTrip;
    final Color bg;
    final Color fg;
    final IconData icon;
    if (isOpen) {
      bg = onDark
          ? Colors.white.withValues(alpha: 0.18)
          : const Color(0xFFEEF2FF);
      fg = onDark ? Colors.white : const Color(0xFF4338CA);
      icon = Icons.speed_rounded;
    } else if (isRound) {
      bg = onDark
          ? const Color(0xFFF59E0B).withValues(alpha: 0.28)
          : const Color(0xFFFFF7ED);
      fg = onDark ? const Color(0xFFFDE68A) : const Color(0xFFC2410C);
      icon = Icons.sync_alt_rounded;
    } else {
      bg = onDark
          ? AppColors.accent.withValues(alpha: 0.28)
          : AppColors.accent.withValues(alpha: 0.12);
      fg = onDark ? Colors.white : AppColors.accentDark;
      icon = Icons.arrow_forward_rounded;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: onDark ? 0.35 : 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 15, color: fg),
          const SizedBox(width: 5),
          Text(
            request.tripKindLabelAr,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w900,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
