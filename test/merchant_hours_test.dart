import 'package:alghaith_app/utils/merchant_profile_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('platform is closed from 1 AM to 9 AM', () {
    expect(
      MerchantProfileFields.isPlatformNightClosed(now: DateTime(2026, 8, 19, 1, 0)),
      isTrue,
    );
    expect(
      MerchantProfileFields.isPlatformNightClosed(now: DateTime(2026, 8, 19, 8, 59)),
      isTrue,
    );
    expect(
      MerchantProfileFields.isPlatformNightClosed(now: DateTime(2026, 8, 19, 0, 59)),
      isFalse,
    );
    expect(
      MerchantProfileFields.isPlatformNightClosed(now: DateTime(2026, 8, 19, 9, 0)),
      isFalse,
    );
  });

  test('orders are blocked after 1 AM with closed message', () {
    final message = MerchantProfileFields.ordersUnavailableMessageAr(
      {'is_open': true, 'open_time': '10:00', 'close_time': '03:00'},
      now: DateTime(2026, 8, 19, 1, 10),
    );
    expect(message, MerchantProfileFields.platformNightClosedMessageAr);
  });
}
