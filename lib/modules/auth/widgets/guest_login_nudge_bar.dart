import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../utils/guest_gate.dart';
import '../providers/auth_provider_context.dart';
import '../storage/guest_login_nudge_store.dart';

/// شريط صغير في الرئيسية يدعو الزائر لتسجيل الدخول برقم الهاتف.
/// يظهر مرة في اليوم؛ الإغلاق يخفيه حتى الغد، والتسجيل يخفيه نهائياً.
class GuestLoginNudgeBar extends StatefulWidget {
  const GuestLoginNudgeBar({super.key});

  @override
  State<GuestLoginNudgeBar> createState() => _GuestLoginNudgeBarState();
}

class _GuestLoginNudgeBarState extends State<GuestLoginNudgeBar> {
  bool _dismissedToday = true;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final dismissed = await GuestLoginNudgeStore.instance.isDismissedToday();
    if (!mounted) return;
    setState(() {
      _dismissedToday = dismissed;
      _loaded = true;
    });
  }

  Future<void> _dismiss() async {
    setState(() => _dismissedToday = true);
    await GuestLoginNudgeStore.instance.dismissToday();
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = context.watchAuthProvider().hasPhoneSession;
    if (!_loaded || loggedIn || _dismissedToday) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Material(
        color: const Color(0xFFFFF8EC),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => GuestGate.exitGuestToLogin(context),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.phone_iphone_rounded,
                    size: 18,
                    color: AppColors.accentDark,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'سجّل برقم هاتفك لتتبع طلباتك والتواصل',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      height: 1.25,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _dismiss,
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
