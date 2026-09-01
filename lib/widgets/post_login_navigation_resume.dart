import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../modules/auth/services/auth_service.dart';
import '../modules/real_estate/real_estate_publish_flow.dart';
import '../providers/app_provider.dart';
import '../providers/app_shell_provider.dart';

/// يستأنف التنقّل المعلّق بعد اكتمال تسجيل الدخول (مثل نشر عقار من قسم العقارات).
class PostLoginNavigationResume extends StatefulWidget {
  final Widget child;

  const PostLoginNavigationResume({super.key, required this.child});

  @override
  State<PostLoginNavigationResume> createState() =>
      _PostLoginNavigationResumeState();
}

class _PostLoginNavigationResumeState extends State<PostLoginNavigationResume> {
  bool _resumeInProgress = false;

  @override
  void initState() {
    super.initState();
    context.read<AuthService>().addListener(_scheduleCheck);
    context.read<AppProvider>().addListener(_scheduleCheck);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleCheck());
  }

  @override
  void dispose() {
    context.read<AuthService>().removeListener(_scheduleCheck);
    context.read<AppProvider>().removeListener(_scheduleCheck);
    super.dispose();
  }

  void _scheduleCheck() {
    if (!mounted || _resumeInProgress) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_tryResume()));
  }

  Future<void> _tryResume() async {
    if (!mounted || _resumeInProgress) return;

    final auth = context.read<AuthService>();
    final app = context.read<AppProvider>();
    final shell = context.read<AppShellProvider>();

    if (!auth.hasPhoneSession || auth.isGuestMode || auth.isLoggingIn) return;
    if (auth.isRestoring && !app.isReady) return;
    if (!shell.navigation.pendingRealEstateCustomerPublish) return;

    // لا نفتح واجهة التاجر — ننتظر دور الزبون بعد setPhoneSession.
    final role = auth.userRole;
    if (role != null &&
        role != 'customer' &&
        role != 'admin') {
      return;
    }

    _resumeInProgress = true;
    if (!shell.takePendingRealEstateCustomerPublish()) {
      _resumeInProgress = false;
      return;
    }

    try {
      await RealEstatePublishFlow.resumeAfterLogin(context);
    } finally {
      if (mounted) _resumeInProgress = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
