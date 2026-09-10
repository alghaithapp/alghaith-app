import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_notification.dart';
import '../../common/screens/notifications_screen.dart';
import '../services/push_notification_service.dart';

final Map<String, DateTime> _bannerDedupe = {};
Future<void> _bannerQueue = Future<void>.value();

bool _wasRecentlyShown(String key) {
  if (key.isEmpty) return false;
  final now = DateTime.now();
  _bannerDedupe.removeWhere(
    (_, shownAt) => now.difference(shownAt) > const Duration(seconds: 10),
  );
  if (_bannerDedupe.containsKey(key)) return true;
  _bannerDedupe[key] = now;
  return false;
}

OverlayState? _resolveOverlay(BuildContext? context) {
  final fromNavigator =
      PushNotificationService.rootNavigatorKey?.currentState?.overlay;
  if (fromNavigator != null) return fromNavigator;
  if (context != null && context.mounted) {
    return Overlay.maybeOf(context, rootOverlay: true);
  }
  return null;
}

/// بانر علوي قابل للنقر؛ يُعاد [true] إذا نقر المستخدم (يُعتبر مقروءاً).
Future<bool> showInAppNotificationBanner({
  BuildContext? context,
  required String title,
  required String body,
  required Color accentColor,
  required IconData icon,
  Duration autoHide = const Duration(seconds: 4),
  String? dedupeKey,
}) {
  final key = (dedupeKey ?? '$title|$body').trim();
  if (_wasRecentlyShown(key)) {
    return Future<bool>.value(false);
  }

  final completer = Completer<bool>();
  _bannerQueue = _bannerQueue.then((_) async {
    final tapped = await _presentBanner(
      context: context,
      title: title,
      body: body,
      accentColor: accentColor,
      icon: icon,
      autoHide: autoHide,
    );
    if (!completer.isCompleted) completer.complete(tapped);
  }).catchError((Object error, StackTrace stack) {
    debugPrint('In-app banner failed: $error');
    if (!completer.isCompleted) completer.complete(false);
  });
  return completer.future;
}

/// يعرض بانر لإشعار أُضيف إلى صندوق الإشعارات الداخلية.
Future<bool> showBannerForInboxItem(
  AppNotificationItem item, {
  BuildContext? context,
}) async {
  if (!_shouldBannerInboxItem(item)) {
    return false;
  }
  final style = _styleForCategory(item.category);
  final tapped = await showInAppNotificationBanner(
    context: context,
    title: item.title,
    body: item.body,
    accentColor: style.color,
    icon: style.icon,
    autoHide: const Duration(seconds: 5),
    dedupeKey: item.eventKey ?? item.id,
  );
  if (tapped) {
    final nav = PushNotificationService.rootNavigatorKey?.currentState;
    if (nav != null && nav.mounted) {
      await nav.push(
        MaterialPageRoute(builder: (_) => const NotificationsScreen()),
      );
    }
  }
  return tapped;
}

bool _shouldBannerInboxItem(AppNotificationItem item) {
  final key = item.eventKey ?? '';
  if (key.startsWith('call:')) return false;
  if (item.category == NotificationCategory.taxi) return false;
  if (item.audience == 'merchant' &&
      item.category == NotificationCategory.order) {
    return false;
  }
  if (item.audience == 'customer' &&
      item.category == NotificationCategory.order) {
    return key.endsWith(':placed') ||
        key.endsWith(':cod_reminder') ||
        key.contains(':promo');
  }
  return true;
}

({Color color, IconData icon}) _styleForCategory(NotificationCategory category) {
  switch (category) {
    case NotificationCategory.order:
      return (color: const Color(0xFFF01008), icon: Icons.shopping_bag_rounded);
    case NotificationCategory.delivery:
      return (
        color: AppColors.primaryDark,
        icon: Icons.delivery_dining_rounded,
      );
    case NotificationCategory.taxi:
      return (color: AppColors.primary, icon: Icons.local_taxi_rounded);
    case NotificationCategory.admin:
      return (color: AppColors.primaryDark, icon: Icons.campaign_rounded);
    case NotificationCategory.promo:
      return (color: const Color(0xFF7C3AED), icon: Icons.local_offer_rounded);
    case NotificationCategory.review:
      return (color: const Color(0xFFCA8A04), icon: Icons.star_rounded);
    case NotificationCategory.account:
      return (color: AppColors.primary, icon: Icons.person_rounded);
    case NotificationCategory.system:
      return (
        color: const Color(0xFF68C828),
        icon: Icons.notifications_rounded,
      );
  }
}

Future<bool> _presentBanner({
  required BuildContext? context,
  required String title,
  required String body,
  required Color accentColor,
  required IconData icon,
  required Duration autoHide,
}) async {
  final overlay = _resolveOverlay(context);
  if (overlay == null) return false;

  final completer = Completer<bool>();
  late OverlayEntry entry;
  var dismissed = false;

  void finish(bool tapped) {
    if (dismissed) return;
    dismissed = true;
    entry.remove();
    if (!completer.isCompleted) completer.complete(tapped);
  }

  entry = OverlayEntry(
    builder: (ctx) => _InAppBannerOverlay(
      title: title,
      body: body,
      accentColor: accentColor,
      icon: icon,
      autoHide: autoHide,
      onTap: () => finish(true),
      onDismiss: () => finish(false),
    ),
  );

  overlay.insert(entry);
  return completer.future;
}

class _InAppBannerOverlay extends StatefulWidget {
  final String title;
  final String body;
  final Color accentColor;
  final IconData icon;
  final Duration autoHide;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _InAppBannerOverlay({
    required this.title,
    required this.body,
    required this.accentColor,
    required this.icon,
    required this.autoHide,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  State<_InAppBannerOverlay> createState() => _InAppBannerOverlayState();
}

class _InAppBannerOverlayState extends State<_InAppBannerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<Offset> _slide;
  Timer? _autoHide;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _ctrl.forward();
    _autoHide = Timer(widget.autoHide, () => _dismiss(tapped: false));
  }

  @override
  void dispose() {
    _autoHide?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _dismiss({required bool tapped}) async {
    if (_closing) return;
    _closing = true;
    _autoHide?.cancel();
    await _ctrl.reverse();
    if (tapped) {
      widget.onTap();
    } else {
      widget.onDismiss();
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 12;
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: _slide,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: () => _dismiss(tapped: true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    widget.accentColor,
                    widget.accentColor.withValues(alpha: 0.85),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: widget.accentColor.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(widget.icon, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _dismiss(tapped: false),
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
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
