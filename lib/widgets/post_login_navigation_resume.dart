import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../modules/auth/services/auth_service.dart';
import '../modules/marketplace/beauty_publish_flow.dart';
import '../modules/marketplace/professional_publish_flow.dart';
import '../modules/marketplace/restaurant_publish_flow.dart';
import '../modules/marketplace/shopping_product_publish_flow.dart';
import '../modules/real_estate/real_estate_publish_flow.dart';
import '../providers/app_provider.dart';
import '../providers/app_shell_provider.dart';
import '../services/shared_location_taxi_bridge.dart';

/// يستأنف التنقّل المعلّق بعد اكتمال تسجيل الدخول (مثل نشر عقار أو ملف مهني).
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

    // موقع مشترك من واتساب/خرائط — يُستأنف بعد الدخول.
    unawaited(SharedLocationTaxiBridge.retryPendingIfAny());

    final pendingRe = shell.navigation.pendingRealEstateCustomerPublish;
    final pendingPro = shell.navigation.pendingProfessionalCustomerPublish;
    final pendingRestaurant = shell.navigation.pendingRestaurantCustomerPublish;
    final pendingBeauty = shell.navigation.pendingBeautyCustomerPublish;
    final pendingPharmacy = shell.navigation.pendingPharmacyCustomerPublish;
    final pendingShopping = shell.navigation.pendingShoppingCustomerPublish;
    if (!pendingRe &&
        !pendingPro &&
        !pendingRestaurant &&
        !pendingBeauty &&
        !pendingPharmacy &&
        !pendingShopping) {
      return;
    }

    final role = auth.userRole;
    if (role != null && role != 'customer' && role != 'admin') {
      return;
    }

    _resumeInProgress = true;
    try {
      if (pendingRe && shell.takePendingRealEstateCustomerPublish()) {
        await RealEstatePublishFlow.resumeAfterLogin(context);
      } else if (pendingPro && shell.takePendingProfessionalCustomerPublish()) {
        await ProfessionalPublishFlow.resumeAfterLogin(context);
      } else if (pendingRestaurant &&
          shell.takePendingRestaurantCustomerPublish()) {
        await RestaurantPublishFlow.resumeAfterLogin(context);
      } else if (pendingShopping &&
          shell.takePendingShoppingCustomerPublish()) {
        await ShoppingProductPublishFlow.resumeAfterLogin(context);
      } else if (pendingBeauty || pendingPharmacy) {
        final sub = shell.takePendingBeautyCustomerPublish() ??
            (shell.takePendingPharmacyCustomerPublish() ? 'صيدلية' : null);
        if (sub != null) {
          await BeautyPublishFlow.resumeAfterLogin(
            context,
            serviceSubCategory: sub,
          );
        }
      }
    } finally {
      if (mounted) _resumeInProgress = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
