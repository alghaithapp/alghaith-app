import 'package:flutter_test/flutter_test.dart';

import 'package:alghaith_app/modules/notifications/services/incoming_alert_ledger.dart';

void main() {
  test('Push متأخر للجولة نفسها لا يُنبِّه، والجولة الأحدث تُنبِّه', () {
    var now = DateTime(2026);
    final ledger = IncomingAlertLedger(now: () => now);
    expect(ledger.shouldAlertFromList('r', fare: 5000, round: 0), isTrue);
    now = now.add(const Duration(minutes: 1));
    expect(ledger.shouldAlertFromPush('r', fare: 5000, round: 0), isFalse);
    expect(ledger.shouldAlertFromPush('r', fare: 5000, round: 1), isTrue);
    expect(ledger.shouldAlertFromList('r', fare: 5000, round: 1), isFalse);
  });

  late DateTime now;
  late IncomingAlertLedger ledger;
  void pass(int seconds) => now = now.add(Duration(seconds: seconds));

  setUp(() {
    now = DateTime(2026, 1, 1);
    ledger = IncomingAlertLedger(now: () => now);
  });

  test('one alert per round whichever path sees it first', () {
    expect(ledger.shouldAlertFromList('a', fare: 5000), isTrue);
    expect(ledger.shouldAlertFromPush('a', fare: 5000), isFalse);
    pass(120);
    expect(ledger.shouldAlertFromList('a', fare: 5000), isFalse);

    expect(ledger.shouldAlertFromPush('b', fare: 5000), isTrue);
    expect(ledger.shouldAlertFromPush('b', fare: 5000), isFalse);
    expect(ledger.shouldAlertFromList('b', fare: 5000), isFalse);
  });

  test('a fare raise alerts again, even within seconds, and only once', () {
    expect(ledger.shouldAlertFromList('a', fare: 5000), isTrue);
    pass(3);
    expect(ledger.shouldAlertFromPush('a', fare: 6000), isTrue);
    expect(ledger.shouldAlertFromPush('a', fare: 6000), isFalse);
    expect(ledger.shouldAlertFromList('a', fare: 6000), isFalse);
  });

  test('transfer / rematch round alerts again, once', () {
    expect(ledger.shouldAlertFromList('a', fare: 5000), isTrue);
    pass(90);
    // الـ Push يسبق القائمة.
    expect(ledger.shouldAlertFromPush('a', fare: 5000), isTrue);
    expect(ledger.shouldAlertFromList('a', fare: 5000, round: 1), isFalse);
    pass(90);
    expect(ledger.shouldAlertFromList('a', fare: 5000, round: 1), isFalse);
    // والقائمة وحدها تكفي إن لم يصل Push.
    expect(ledger.shouldAlertFromList('a', fare: 5000, round: 2), isTrue);
    expect(ledger.shouldAlertFromPush('a', fare: 5000), isFalse);
  });
}
