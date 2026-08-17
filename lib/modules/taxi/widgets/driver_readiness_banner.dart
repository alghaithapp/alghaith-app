import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../notifications/services/push_notification_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../driver/providers/driver_provider_context.dart';
import '../../driver/services/driver_service.dart';
import '../../common/screens/operator_setup_screen.dart';
import '../providers/taxi_provider.dart';
import '../services/driver_presence_service.dart';
import '../services/driver_presence_store.dart';
import '../utils/driver_readiness.dart';

/// شريط تنبيهات يضمن جاهزية السائق لاستقبال الطلبات والإشعارات.
class DriverReadinessBanner extends StatefulWidget {
  const DriverReadinessBanner({super.key});

  @override
  State<DriverReadinessBanner> createState() => _DriverReadinessBannerState();
}

class _DriverReadinessBannerState extends State<DriverReadinessBanner> {
  DriverReadinessStatus? _status;
  bool _isFixing = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (mounted) await _refresh();
    });
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final driver = context.driverProvider;
    final phone = context.authProvider.authPhone;
    if (phone == null || phone.isEmpty) return;

    final status = await DriverReadiness.syncDriverOnlineFromReadiness(
      driver: driver,
      taxiProvider: context.read<TaxiProvider>(),
      phone: phone,
    );

    if (!mounted) return;
    setState(() => _status = status);
  }

  Future<void> _fixIssue(DriverReadinessIssue issue) async {
    if (_isFixing) return;
    setState(() => _isFixing = true);
    String? feedback;
    var openSettingsAfter = false;
    try {
      final driver = context.driverProvider;
      final phone = context.authProvider.authPhone ?? '';

      switch (issue) {
        case DriverReadinessIssue.notificationsDenied:
          final granted = await DriverReadiness.requestNotifications();
          if (!granted) {
            feedback = 'ما زالت الإشعارات مرفوضة. افتح الإعدادات وفعّلها يدوياً.';
            openSettingsAfter = true;
          } else if (phone.isNotEmpty) {
            final bind = await PushNotificationService.instance
                .forceRebindForUser(phone);
            feedback = bind.messageAr;
            openSettingsAfter = !bind.ok && bind.openSettings;
          } else {
            feedback = 'تم السماح بالإشعارات.';
          }
          break;
        case DriverReadinessIssue.pushTokenMissing:
          if (phone.isEmpty) {
            feedback = 'لا يوجد رقم هاتف. أعد تسجيل الدخول.';
            break;
          }
          // اطلب الإذن أولاً ثم أعد توليد التوكن وحفظه على الخادم.
          await DriverReadiness.requestNotifications();
          final bind =
              await PushNotificationService.instance.forceRebindForUser(phone);
          feedback = bind.messageAr;
          openSettingsAfter = !bind.ok && bind.openSettings;
          break;
        case DriverReadinessIssue.locationDenied:
          final permission = await DriverReadiness.ensureLocationPermission();
          if (permission == LocationPermission.deniedForever) {
            feedback = 'إذن الموقع مرفوض نهائياً. فعّله من إعدادات التطبيق.';
            openSettingsAfter = true;
          } else if (permission == LocationPermission.denied) {
            feedback = 'لم يُمنح إذن الموقع.';
          } else {
            feedback = 'تم السماح بالوصول للموقع.';
          }
          break;
        case DriverReadinessIssue.locationMissing:
          final pos = await DriverReadiness.captureCurrentPosition();
          if (pos != null) {
            final profile =
                Map<String, dynamic>.from(driver.driverProfile ?? {});
            profile['latitude'] = pos.latitude;
            profile['longitude'] = pos.longitude;
            profile['lat'] = pos.latitude;
            profile['lng'] = pos.longitude;
            await driver.setDriverProfile(profile);
            if (mounted) {
              context.read<TaxiProvider>().updateIncomingPollLocation(
                    lat: pos.latitude,
                    lng: pos.longitude,
                  );
            }
            feedback = 'تم تحديث موقعك.';
          } else {
            feedback = 'تعذر تحديد الموقع. فعّل GPS وحاول مجدداً.';
            openSettingsAfter = true;
          }
          break;
        case DriverReadinessIssue.taxiTypeMissing:
          if (!mounted) return;
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const OperatorSetupScreen(role: 'driver'),
            ),
          );
          break;
        case DriverReadinessIssue.taxiServiceDisabled:
          await driver.setDriverServiceEnabled('taxi', true);
          feedback = 'تم تفعيل خدمة التكسي.';
          break;
      }
    } catch (error) {
      feedback = 'تعذر الإصلاح الآن. حاول مرة أخرى.';
      debugPrint('DriverReadinessBanner fix failed: $error');
    } finally {
      if (mounted) {
        setState(() => _isFixing = false);
        await _refresh();
        if (feedback != null && feedback!.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(feedback!, style: const TextStyle(fontFamily: 'Cairo'))),
          );
        }
        if (openSettingsAfter) {
          await openAppSettings();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final taxi = context.watch<TaxiProvider>();
    final status = taxi.readinessStatus ?? _status;
    if (status == null || status.isReady) {
      return const SizedBox.shrink();
    }

    // أظهر نقص التوكن/الإشعارات دائماً — حتى لو الكابتن «متصل»،
    // وإلا يبقى يستقبل الطلبات في التطبيق بدون أي إشعار خارجي.
    final issues = status.issues.toList();
    if (issues.isEmpty) {
      return const SizedBox.shrink();
    }
    final missingPush = issues.any(
      (i) =>
          i == DriverReadinessIssue.notificationsDenied ||
          i == DriverReadinessIssue.pushTokenMissing,
    );
    return Material(
      color: missingPush ? const Color(0xFFFFEBEE) : const Color(0xFFFFF8E6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  missingPush
                      ? Icons.notifications_off_rounded
                      : Icons.warning_amber_rounded,
                  color: missingPush ? Colors.red.shade700 : AppColors.accent,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    missingPush
                        ? (taxi.isOnline
                            ? 'أنت متصل لكن الإشعارات لا تعمل — لن يصلك تنبيه الطلبات'
                            : 'فعّل الإشعارات أولاً حتى تتمكن من الاتصال واستقبال الطلبات')
                        : 'أكمل الإعداد لاستقبال الطلبات',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (_isFixing)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  IconButton(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    tooltip: 'تحديث',
                  ),
              ],
            ),
            ...issues.map(
              (issue) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFFE0A3)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DriverReadiness.issueTitle(issue),
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              DriverReadiness.issueDescription(issue),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: Colors.grey[700],
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed:
                            _isFixing ? null : () => _fixIssue(issue),
                        child: const Text(
                          'إصلاح',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// تهيئة تلقائية لكل شروط استقبال الطلبات عند فتح واجهة السائق.
Future<void> bootstrapDriverReadiness({
  required DriverService driver,
  required TaxiProvider taxiProvider,
  required String phone,
}) async {
  final push = PushNotificationService.instance;
  await push.initialize();

  // استعادة فورية لنية الاتصال: إن كان الكابتن «متصل» لدى الخادم أو كان
  // يريد الاتصال قبل الخروج، نظهر «متصل» فوراً ونبدأ خدمة الحضور مباشرة
  // دون انتظار سلسلة الفحوصات البطيئة (التي تتأكد لاحقاً في الخلفية).
  final profile = Map<String, dynamic>.from(driver.driverProfile ?? {});
  final serverAvailable = profile['available'] == true;
  final storedWantsOnline = await DriverPresenceStore.getWantsOnline(phone);
  if (serverAvailable || storedWantsOnline || taxiProvider.isOnline) {
    if (!DriverPresenceService.instance.isRunning) {
      await DriverPresenceService.instance.start(
        phone: phone,
        taxiProvider: taxiProvider,
        readProfile: () => driver.driverProfile,
        writeProfile: driver.setDriverProfile,
        announceOnline: true,
      );
    } else {
      taxiProvider.hydrateOnline(true);
    }
  } else {
    // لا تعرض «متصل» من البروفايل قبل التحقق — كان يسبب وميض متصل→غير متصل.
    taxiProvider.hydrateOnline(false);
  }

  await Future.wait([
    DriverReadiness.requestNotifications(),
    push.ensureUserBinding(phone),
    DriverReadiness.ensureLocationPermission(),
  ]);

  final normalized = DriverReadiness.ensureProfileDefaults(
    driver.driverProfile,
  );
  if (normalized.changed) {
    try {
      await driver.setDriverProfile(normalized.profile);
    } catch (error) {
      debugPrint('bootstrapDriverReadiness profile save failed: $error');
    }
  }

  // الاتصال فقط بعد اكتمال الإشعارات والجاهزية (مع استعادة نية الخادم).
  await DriverReadiness.syncDriverOnlineFromReadiness(
    driver: driver,
    taxiProvider: taxiProvider,
    phone: phone,
    captureLocationIfMissing: true,
  );
}
