import 'package:flutter/material.dart';

import '../modules/auth/providers/auth_provider_context.dart';
import '../providers/app_shell_context.dart';
import '../modules/merchant/providers/merchant_provider_context.dart';
import '../modules/merchant/screens/merchant_notifications_screen.dart';
import '../modules/common/screens/notifications_screen.dart';
import '../modules/notifications/widgets/in_app_notification_banner.dart';

class RoleSwitchNotificationPresenter {
  static String? _lastPromptKey;

  static Future<void> showIfNeeded(BuildContext context) async {
    final shell = context.shellProvider;
    if (!shell.inAppAlertsEnabled) {
      shell.takePendingUnreadPromptRole();
      return;
    }

    final role = shell.takePendingUnreadPromptRole();
    if (role == null || !context.mounted) return;
    if (context.authProvider.userRole != role) return;

    final unread = shell.unreadNotificationsForRole(role);
    if (unread.isEmpty || !context.mounted) return;
    final promptKey = '$role:${unread.length}:${unread.first.id}';
    if (_lastPromptKey == promptKey) return;
    _lastPromptKey = promptKey;

    final tapped = await showInAppNotificationBanner(
      context: context,
      title: 'لديك إشعارات غير مقروءة',
      body: unread.length == 1
          ? 'يوجد إشعار واحد بانتظارك في هذا الحساب.'
          : 'يوجد ${unread.length} إشعارات بانتظارك في هذا الحساب.',
      accentColor: const Color(0xFFF01008),
      icon: Icons.notifications_active_rounded,
      autoHide: const Duration(seconds: 5),
    );

    if (tapped && context.mounted) {
      _openInbox(context);
    }
  }

  static void _openInbox(BuildContext context) {
    final Widget page;
    if (context.merchantProvider.isMerchant) {
      page = const MerchantNotificationsScreen();
    } else {
      page = const NotificationsScreen();
    }
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => page),
    );
  }
}
