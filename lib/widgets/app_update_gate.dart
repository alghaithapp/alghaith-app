import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/maintenance_policy.dart';
import '../modules/auth/services/auth_service.dart';
import '../providers/app_provider.dart';
import '../modules/common/screens/maintenance_screen.dart';
import '../services/maintenance_service.dart';
import 'startup_splash_screen.dart';

/// يعرض المحتوى فوراً؛ فحص الصيانة في الخلفية فقط (بدون فحص تحديث).
class AppUpdateGate extends StatefulWidget {
  final Widget Function() buildContent;

  const AppUpdateGate({super.key, required this.buildContent});

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  bool _inMaintenance = false;
  bool _forceShowContent = false;
  MaintenancePolicy? _maintenancePolicy;
  Timer? _bootstrapWatchdog;
  Timer? _maintenancePollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrapWatchdog = Timer(const Duration(seconds: 12), () {
      if (!mounted || _forceShowContent || _inMaintenance) return;
      debugPrint('APP_UPDATE_GATE: forcing content after bootstrap timeout');
      setState(() => _forceShowContent = true);
    });
    _maintenancePollTimer = Timer.periodic(const Duration(seconds: 90), (_) {
      if (!mounted) return;
      unawaited(_checkMaintenance(silent: true));
    });
    // الصيانة فوراً في الخلفية — لا تحجب الواجهة.
    unawaited(_checkMaintenance());
  }

  @override
  void dispose() {
    _bootstrapWatchdog?.cancel();
    _maintenancePollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkMaintenance(silent: true));
    }
  }

  Future<void> _checkMaintenance({bool silent = false}) async {
    final isAdmin = context.read<AuthService>().isAdmin;
    final maintenanceResult =
        await MaintenanceService.evaluate(isAdmin: isAdmin);
    if (!mounted) return;
    setState(() {
      _inMaintenance = maintenanceResult.isActive;
      _maintenancePolicy = maintenanceResult.policy;
    });
  }

  @override
  Widget build(BuildContext context) {
    final boot = context.select<AppProvider, ({bool ready, bool hydrating})>(
      (p) => (ready: p.isReady, hydrating: p.isHydrating),
    );
    final authRestoring = context.select<AuthService, bool>(
      (a) => a.isRestoring,
    );

    if (_inMaintenance && _maintenancePolicy != null) {
      return MaintenanceScreen(
        policy: _maintenancePolicy!,
        onRetry: () => unawaited(_checkMaintenance()),
      );
    }

    // سبلاش قصير أثناء hydrate محلي أو استعادة الجلسة من السيرفر.
    final showBootSplash = !_forceShowContent &&
        ((boot.hydrating && !boot.ready) || authRestoring);
    if (showBootSplash) {
      return const StartupSplashScreen();
    }

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: widget.buildContent(),
    );
  }
}
