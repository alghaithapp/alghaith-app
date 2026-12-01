import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:alghaith_app/core/config/app_flavor.dart';
import 'package:alghaith_app/services/incoming_call_watcher.dart';

void main() {
  final watcher = IncomingCallWatcher.instance;

  tearDown(() {
    watcher.unbind();
    AppFlavor.isCaptain = false;
  });

  /// المؤقّتات الدورية (15 ثانية) التي ما زالت تعمل بعد تنفيذ [body].
  List<Timer> activePollTimers(void Function() body) {
    final timers = <Timer>[];
    runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        createPeriodicTimer: (self, parent, zone, period, callback) {
          final timer = parent.createPeriodicTimer(zone, period, callback);
          if (period == const Duration(seconds: 15)) timers.add(timer);
          return timer;
        },
      ),
    );
    return timers.where((timer) => timer.isActive).toList();
  }

  test('repeated bind keeps one timer', () {
    final active = activePollTimers(() {
      for (var i = 0; i < 5; i++) {
        watcher.bind('07700000000');
      }
    });
    expect(active, hasLength(1));
    expect(watcher.isActive, isTrue);
  });

  test('switching accounts and unbinding leave no extra timers', () {
    final active = activePollTimers(() {
      watcher.bind('07700000000');
      watcher.bind('07711111111');
      watcher.unbind();
      watcher.bind('07700000000');
    });
    expect(active, hasLength(1));
    watcher.unbind();
    expect(active.single.isActive, isFalse);
  });

  test('captain app never polls', () {
    AppFlavor.isCaptain = true;
    final active = activePollTimers(() => watcher.bind('07700000000'));
    expect(active, isEmpty);
    expect(watcher.isActive, isFalse);
  });
}
