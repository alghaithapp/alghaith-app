import 'dart:async';
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../../../utils/guest_gate.dart';
import '../../../../widgets/safe_bottom_bar.dart';
import '../../providers/taxi_provider.dart';
import '../../services/taxi_socket_service.dart';
import '../../models/taxi_favorite_place.dart';
import '../../models/taxi_saved_place_use.dart';
import '../../models/taxi_request.dart';
import '../../utils/taxi_rating_navigation.dart';
import 'taxi_customer_account_screen.dart';
import 'taxi_customer_tabs.dart';
import 'taxi_request_screen.dart';

/// واجهة خدمة التكسي للزبون — شريط سفلي بدل القائمة الجانبية.
class TaxiCustomerShell extends StatefulWidget {
  const TaxiCustomerShell({super.key});

  /// يفتح خدمة التكسي بعد التحقق من تسجيل الدخول برقم الهاتف.
  static Future<T?> open<T extends Object?>(BuildContext context) {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لطلب التكسي.',
    )) {
      return Future<T?>.value(null);
    }
    return Navigator.of(context, rootNavigator: true).push<T>(
      CupertinoPageRoute(builder: (_) => const TaxiCustomerShell()),
    );
  }

  @override
  State<TaxiCustomerShell> createState() => _TaxiCustomerShellState();
}

class _TaxiCustomerShellState extends State<TaxiCustomerShell> {
  /// 0 = شاشة طلب الرحلة (الخريطة)، 1–4 = التبويبات السفلية.
  int _currentIndex = 0;
  bool _loginPromptShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    if (!mounted) return;
    // دفاع إضافي إن فُتحت الشاشة بدون بوابة الدخول.
    if (!context.authProvider.hasPhoneSession) {
      if (!_loginPromptShown) {
        _loginPromptShown = true;
        GuestGate.requireAccount(
          context,
          message: 'سجّل دخولك لطلب التكسي.',
        );
      }
      return;
    }

    final provider = context.read<TaxiProvider>();
    final phone = context.authProvider.authPhone;
    provider.startPolling(phone: phone);
    await provider.loadActiveRequest();
    await provider.loadHistory();
    await provider.loadFavoritePlaces();
    await provider.checkPendingRating();

    // اتصال Socket.io لحظي: حالة الرحلة + موقع الكابتن للخريطة الفورية.
    if (phone != null && phone.trim().isNotEmpty) {
      TaxiSocketService.instance.connectCustomer(
        phone: phone,
        onStatus: (data) {
          if (!mounted) return;
          unawaited(context.read<TaxiProvider>().loadActiveRequest());
        },
        onLocation: (data) {
          if (!mounted) return;
          context.read<TaxiProvider>().applySocketLocationUpdate(data);
        },
      );
    }
  }

  @override
  void dispose() {
    final taxi = context.read<TaxiProvider>();
    final active = taxi.currentRequest;
    final keepAlive = active != null &&
        !active.isCompleted &&
        !active.isCancelled;
    // إبقاء التحديثات حيّة إذا خرج الزبون والطلب ما زال نشطاً.
    if (!keepAlive) {
      taxi.stopPolling();
    }
    super.dispose();
  }

  void _openMapTab() {
    setState(() => _currentIndex = 0);
    context.read<TaxiProvider>().loadActiveRequest();
  }

  void _useSavedPlaceForTrip(TaxiFavoritePlace place, TaxiSavedPlaceField field) {
    context.read<TaxiProvider>().setPendingSavedPlace(place, field);
    _openMapTab();
  }

  void _replayTripFromHistory(TaxiRequest request) {
    final provider = context.read<TaxiProvider>();
    final active = provider.currentRequest;
    if (active != null && !active.isCompleted && !active.isCancelled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لديك طلب نشط حالياً. أكمله أو ألغِه قبل إعادة طلب رحلة سابقة.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    if (!request.canReplayTrip) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكن إعادة هذه الرحلة — بيانات المسار غير متوفرة.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    provider.setPendingTripReplay(request);
    _openMapTab();
  }

  void _openBottomTab(int tabIndex) {
    final shellIndex = tabIndex + 1;
    // نقر التبويب النشط مرة أخرى → العودة لخريطة طلب التاكسي
    if (_currentIndex == shellIndex) {
      _openMapTab();
      return;
    }
    setState(() => _currentIndex = shellIndex);
    context.read<TaxiProvider>().loadActiveRequest();
  }

  @override
  Widget build(BuildContext context) {
    if (!context.authProvider.hasPhoneSession) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF2F2F7),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: const Text(
              'طلب تكسي',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.local_taxi_rounded,
                    size: 64,
                    color: AppColors.primary.withValues(alpha: 0.85),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'سجّل دخولك برقم هاتفك لطلب رحلة تكسي',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'لا يمكن تحديد نقاط الانطلاق أو الوصول قبل تسجيل الدخول.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      color: CupertinoColors.systemGrey,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () => GuestGate.exitGuestToLogin(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'تسجيل الدخول',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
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

    return Directionality(
      textDirection: TextDirection.rtl,
      child: _TaxiRatingPrompt(
        child: Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        body: IndexedStack(
          index: _currentIndex,
          children: [
            TaxiRequestScreen(
              onOpenCurrentOrderTab: () => _openBottomTab(0),
              // body أصلاً فوق bottomNavigationBar — لا نضيف ارتفاعه مرة ثانية
              bottomNavInset: 8,
            ),
            _TaxiTabPage(
              title: 'طلبي الحالي',
              onBackToMap: _openMapTab,
              child: const TaxiCurrentRequestTab(),
            ),
            _TaxiTabPage(
              title: 'سجل الرحلات',
              subtitle: 'رحلاتك المكتملة والملغاة',
              onBackToMap: _openMapTab,
              child: TaxiHistoryTab(onReplayTrip: _replayTripFromHistory),
            ),
            _TaxiTabPage(
              title: 'تواصل معنا',
              onBackToMap: _openMapTab,
              child: const TaxiSupportTab(),
            ),
            _TaxiTabPage(
              title: 'حسابي',
              subtitle: 'حسابك في خدمة طلب التكسي',
              onBackToMap: _openMapTab,
              child: TaxiCustomerAccountScreen(
                onUseSavedPlace: _useSavedPlaceForTrip,
                onOpenHistory: () => _openBottomTab(1),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeBottomBar(
          color: Colors.transparent,
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            height: 99,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(36),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.6),
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF68C828).withValues(alpha: 0.10),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildNavItem(
                      0,
                      Icons.directions_car_filled_rounded,
                      Icons.directions_car_rounded,
                      'طلبي',
                    ),
                    _buildNavItem(
                      1,
                      Icons.history_rounded,
                      Icons.history,
                      'السجل',
                    ),
                    _buildNavItem(
                      2,
                      Icons.headset_rounded,
                      Icons.headset,
                      'تواصل',
                    ),
                    _buildNavItem(
                      3,
                      Icons.person_rounded,
                      Icons.person_outline_rounded,
                      'حسابي',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    int tabIndex,
    IconData activeIcon,
    IconData inactiveIcon,
    String label,
  ) {
    final shellIndex = tabIndex + 1;
    final isActive = _currentIndex == shellIndex;
    return Expanded(
      child: GestureDetector(
        onTap: () => _openBottomTab(tabIndex),
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // الأيقونة النشطة ممتلئة بلون التطبيق، وغير النشطة بخط رفيع
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                isActive ? activeIcon : inactiveIcon,
                key: ValueKey<bool>(isActive),
                size: 30,
                color: isActive
                    ? AppColors.primary
                    : Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
                color: isActive ? AppColors.primary : Colors.grey.shade500,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaxiTabPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final VoidCallback onBackToMap;

  const _TaxiTabPage({
    required this.title,
    required this.child,
    required this.onBackToMap,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final branded = subtitle != null && subtitle!.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        leading: IconButton(
          onPressed: onBackToMap,
          icon: Icon(
            branded ? Icons.arrow_forward_rounded : Icons.map_outlined,
            color: branded ? Colors.white : AppColors.primary,
          ),
          tooltip: 'طلب رحلة',
        ),
        title: branded
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              )
            : Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                ),
              ),
        centerTitle: !branded,
        backgroundColor: branded ? AppColors.primary : Colors.white,
        foregroundColor: branded ? Colors.white : Colors.black,
        elevation: 0,
        flexibleSpace: branded
            ? Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A6D7A), AppColors.primary],
                  ),
                ),
              )
            : null,
      ),
      body: child,
    );
  }
}

class _TaxiRatingPrompt extends StatefulWidget {
  final Widget child;

  const _TaxiRatingPrompt({required this.child});

  @override
  State<_TaxiRatingPrompt> createState() => _TaxiRatingPromptState();
}

class _TaxiRatingPromptState extends State<_TaxiRatingPrompt> {
  String? _lastPromptedId;

  @override
  Widget build(BuildContext context) {
    return Consumer<TaxiProvider>(
      builder: (context, provider, child) {
        final pending = provider.tripAwaitingRating;
        if (pending != null && pending.id != _lastPromptedId) {
          _lastPromptedId = pending.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            TaxiRatingNavigation.openIfNeeded(context, pending).then((_) {
              if (mounted) {
                setState(() => _lastPromptedId = null);
              }
            });
          });
        }
        return child!;
      },
      child: widget.child,
    );
  }
}
