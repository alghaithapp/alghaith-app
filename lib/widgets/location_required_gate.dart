import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../core/theme/app_colors.dart';
import '../services/app_location_service.dart';

/// يمنع استخدام التطبيق حتى تفعيل GPS ومنح صلاحية الموقع.
class LocationRequiredGate extends StatefulWidget {
  final Widget child;

  const LocationRequiredGate({super.key, required this.child});

  @override
  State<LocationRequiredGate> createState() => _LocationRequiredGateState();
}

class _LocationRequiredGateState extends State<LocationRequiredGate>
    with WidgetsBindingObserver {
  bool _checking = true;
  bool _allowed = false;
  String _message = 'جاري التحقق من الموقع...';
  bool _needOpenSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_evaluate(requestIfNeeded: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_evaluate(requestIfNeeded: false));
    }
  }

  Future<void> _evaluate({required bool requestIfNeeded}) async {
    if (kIsWeb) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _allowed = true;
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _checking = true;
      _message = 'جاري التحقق من الموقع...';
    });

    // نتحقق من GPS + الإذن فقط (سريع) ونمرر فوراً — لا ننتظر تثبيت موقع فعلي.
    // تحديد الموقع يتم في الخلفية (DriverPresenceService / refreshIfPermitted)،
    // حتى يفتح التطبيق مباشرة على طلب الزبون عند فتحه من إشعار.
    final result = await AppLocationService.instance.ensureAccess(
      requestPermission: requestIfNeeded,
      capturePosition: false,
    );

    if (!mounted) return;
    setState(() {
      _checking = false;
      _allowed = result.ok;
      _needOpenSettings = result.needOpenSettings;
      _message = result.messageAr;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_allowed) return widget.child;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.location_off_rounded,
                size: 72,
                color: AppColors.accent,
              ),
              const SizedBox(height: 20),
              const Text(
                'الموقع مطلوب لاستخدام التطبيق',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1A1A1A),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _checking
                    ? 'جاري التحقق من الموقع...'
                    : _message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  height: 1.7,
                  color: Color(0xFF666666),
                ),
              ),
              const SizedBox(height: 28),
              if (_checking)
                const SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(strokeWidth: 3),
                )
              else ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => unawaited(
                      _evaluate(requestIfNeeded: true),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'تفعيل الموقع والمتابعة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (_needOpenSettings) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () async {
                        final opened =
                            await Geolocator.openLocationSettings();
                        if (!opened) {
                          await ph.openAppSettings();
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'فتح إعدادات الموقع',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => unawaited(ph.openAppSettings()),
                    child: const Text(
                      'فتح إعدادات التطبيق',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                  ),
                ],
              ],
              if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) ...[
                const SizedBox(height: 18),
                const Text(
                  'بدون تفعيل GPS ومنح صلاحية الوصول لموقعك لن تتمكن من استخدام خدمات التطبيق.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: Color(0xFF999999),
                    height: 1.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
