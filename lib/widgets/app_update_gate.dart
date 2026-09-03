import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_update_policy.dart';
import '../models/maintenance_policy.dart';
import '../modules/auth/services/auth_service.dart';
import '../providers/app_provider.dart';
import '../modules/common/screens/force_update_screen.dart';
import '../modules/common/screens/maintenance_screen.dart';
import '../services/app_update_service.dart';
import '../services/maintenance_service.dart';
import '../utils/app_update_checker.dart';
import 'startup_splash_screen.dart';

/// يعرض المحتوى فوراً؛ فحص الصيانة في الخلفية ثم التحديث بعد دقيقة.
class AppUpdateGate extends StatefulWidget {
  final Widget Function() buildContent;

  const AppUpdateGate({super.key, required this.buildContent});

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  bool _requiresForceUpdate = false;
  bool _inMaintenance = false;
  bool _forceShowContent = false;
  bool _optionalPromptScheduled = false;
  bool _updateCheckStarted = false;
  AppUpdatePolicy? _policy;
  MaintenancePolicy? _maintenancePolicy;
  String? _storeUrl;
  int _currentBuildNumber = 0;
  String _currentVersionName = '';
  Timer? _bootstrapWatchdog;
  Timer? _maintenancePollTimer;
  Timer? _deferredUpdateTimer;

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
    // التحديث بعد دقيقة من الفتح.
    _deferredUpdateTimer = Timer(const Duration(minutes: 1), () {
      if (!mounted) return;
      unawaited(_checkUpdate());
    });
  }

  @override
  void dispose() {
    _bootstrapWatchdog?.cancel();
    _maintenancePollTimer?.cancel();
    _deferredUpdateTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkMaintenance(silent: true));
      unawaited(_checkUpdate(silent: true));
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

  Future<void> _checkUpdate({bool silent = false}) async {
    if (_updateCheckStarted && !silent) return;
    _updateCheckStarted = true;
    final updateResult = await AppUpdateService.evaluate();
    if (!mounted) return;
    setState(() {
      _requiresForceUpdate =
          updateResult.requiresUpdate && updateResult.isForceUpdate;
      _policy = updateResult.policy;
      _storeUrl = updateResult.storeUrl;
      _currentBuildNumber = updateResult.currentBuildNumber;
      _currentVersionName = updateResult.currentVersionName;
    });

    if (!_requiresForceUpdate && !_inMaintenance) {
      _scheduleOptionalUpdatePrompt();
    }
  }

  void _scheduleOptionalUpdatePrompt() {
    if (_optionalPromptScheduled) return;
    _optionalPromptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeShowOptionalUpdatePrompt());
    });
  }

  Future<void> _maybeShowOptionalUpdatePrompt() async {
    if (!mounted || _requiresForceUpdate || _inMaintenance) return;
    final optional = await AppUpdateService.evaluateOptionalUpdate();
    if (!mounted || !optional.requiresUpdate || optional.isForceUpdate) return;
    final shouldShow = await AppUpdateChecker.shouldShowOptionalPrompt(optional);
    if (!mounted || !shouldShow) return;
    await AppUpdateChecker.promptOptionalUpdate(context, optional);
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

    if (_requiresForceUpdate && _policy != null) {
      return ForceUpdateScreen(
        policy: _policy!,
        storeUrl: _storeUrl,
        currentBuildNumber: _currentBuildNumber,
        currentVersionName: _currentVersionName,
      );
    }

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: widget.buildContent(),
    );
  }
}
