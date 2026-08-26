import 'package:flutter/material.dart';

/// شارة طلب صادر من رقم الادمن — أيقونة + نص «الادمن».
class TaxiAdminRequestBadge extends StatelessWidget {
  const TaxiAdminRequestBadge({
    super.key,
    this.compact = false,
    this.onDark = false,
  });

  final bool compact;
  final bool onDark;

  static const _accent = Color(0xFF0EA5E9);

  @override
  Widget build(BuildContext context) {
    final bg = onDark
        ? Colors.white.withValues(alpha: 0.18)
        : _accent.withValues(alpha: 0.12);
    final fg = onDark ? Colors.white : _accent;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: onDark ? 0.35 : 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.admin_panel_settings_rounded,
            size: compact ? 13 : 15,
            color: fg,
          ),
          SizedBox(width: compact ? 4 : 5),
          Text(
            'الادمن',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w800,
              color: fg,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
