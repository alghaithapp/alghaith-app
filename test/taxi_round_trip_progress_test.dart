import 'package:flutter_test/flutter_test.dart';
import 'package:alghaith_app/modules/taxi/models/taxi_request.dart';
import 'package:alghaith_app/modules/taxi/utils/taxi_status_confirmation.dart';

TaxiRequest trip(String status, {bool roundTrip = true, bool bazaar = false}) =>
    TaxiRequest(
      id: 'test-round-trip',
      requestNumber: 'TX-TEST',
      pickupAddress: 'start',
      dropoffAddress: 'destination',
      statusKey: status,
      isRoundTrip: roundTrip,
      serviceKind: bazaar ? 'taxi_delivery' : null,
    );

void main() {
  test('round trip completes only after all return stages', () {
    final stages = [
      'accepted',
      'arrived',
      'picked_up',
      'return_waiting',
      'return_on_way',
      'return_arrived',
      'completed'
    ];
    for (var i = 0; i < stages.length - 1; i++) {
      final request = trip(stages[i]);
      expect(request.driverNextTripStatus, stages[i + 1]);
      expect(request.driverShouldCollectFare, stages[i] == 'return_arrived');
    }
    expect(trip('completed').driverNextTripStatus, isNull);
    expect(trip('in_progress').driverNextTripStatus, 'return_waiting');
    expect(trip('picked_up').canCustomerCompleteTrip, isFalse);
  });

  test('one-way and bazaar outbound retain their own fare flow', () {
    final oneWay = trip('picked_up', roundTrip: false);
    expect(oneWay.driverNextTripStatus, 'completed');
    expect(oneWay.driverShouldCollectFare, isTrue);
    final bazaar = trip('picked_up', bazaar: true);
    expect(bazaar.isStandardRoundTrip, isFalse);
    expect(bazaar.driverShouldCollectFare, isTrue);
    expect(
        trip('return_arrived', bazaar: true).driverShouldCollectFare, isTrue);
  });

  test('lost acknowledgement is accepted only after reading saved state',
      () async {
    var sent = 0;
    await confirmTaxiStatus(
      expectedStatus: 'completed',
      send: () async {
        sent++;
        throw StateError('connection lost');
      },
      readStatus: () async => 'completed',
    );
    expect(sent, 1);
  });

  test('failed completion never becomes confirmed locally', () async {
    await expectLater(
        confirmTaxiStatus(
          expectedStatus: 'completed',
          send: () async => throw StateError('connection lost'),
          readStatus: () async => 'return_arrived',
        ),
        throwsStateError);
    await expectLater(
        confirmTaxiStatus(
          expectedStatus: 'completed',
          send: () async => throw StateError('connection lost'),
          readStatus: () async => throw StateError('offline'),
        ),
        throwsStateError);
  });
}
