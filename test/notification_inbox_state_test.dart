import 'package:alghaith_app/providers/app_notification_inbox_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const minute = 60 * 1000;
  final base = DateTime(2026, 12, 4, 10).millisecondsSinceEpoch;

  test('same event from push and server sync is stored once', () {
    final inbox = AppNotificationInboxState();
    final first = inbox.insert(
      'تم قبول طلبك',
      'نص من الدفع',
      audience: 'customer',
      eventKey: 'order:12:accepted',
      createdAtMs: base,
    );
    final again = inbox.insert(
      'تم قبول طلبك',
      'نص من الخادم',
      audience: 'customer',
      eventKey: 'order:12:accepted',
      createdAtMs: base + 30 * 1000,
    );
    expect(first.wasAdded, isTrue);
    expect(again.wasAdded, isFalse);
    expect(inbox.items, hasLength(1));
  });

  test('a fixed event key repeated later is a new notification', () {
    final inbox = AppNotificationInboxState();
    inbox.insert(
      'رسالة جديدة',
      'مرحبا',
      audience: 'customer',
      eventKey: 'chat:new',
      createdAtMs: base,
    );
    final later = inbox.insert(
      'رسالة جديدة',
      'هل الطلب جاهز؟',
      audience: 'customer',
      eventKey: 'chat:new',
      createdAtMs: base + 10 * minute,
    );
    expect(later.wasAdded, isTrue);
    expect(inbox.items, hasLength(2));
  });

  test('reset clears the previous account notifications', () {
    final inbox = AppNotificationInboxState();
    inbox.insert('إشعار', 'نص', audience: 'customer', createdAtMs: base);
    inbox.reset();
    expect(inbox.items, isEmpty);
  });
}
