import 'package:alghaith_app/core/data/place_models.dart';
import 'package:alghaith_app/modules/taxi/models/taxi_request.dart';
import 'package:alghaith_app/modules/taxi/services/taxi_place_search_service.dart';
import 'package:alghaith_app/modules/taxi/services/taxi_places_service.dart';
import 'package:alghaith_app/modules/taxi/services/taxi_socket_service.dart';
import 'package:alghaith_app/modules/taxi/utils/taxi_fare_calculator.dart';
import 'package:alghaith_app/modules/taxi/widgets/taxi_trip_search_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('customer room is the same for local and international Iraqi numbers', () {
    expect(TaxiSocketService.customerRoom('07744009992'),
        'customer:+9647744009992');
    expect(TaxiSocketService.customerRoom('07744009992'),
        TaxiSocketService.customerRoom('+9647744009992'));
  });

  test('captain marker requires a recent reported location', () {
    const base = TaxiRequest(
      id: 'trip-1',
      requestNumber: 'TX-1',
      pickupAddress: 'Pickup',
      dropoffAddress: 'Dropoff',
      driverLat: 32.9,
      driverLng: 44.7,
    );
    expect(base.hasFreshDriverLocation, isFalse);
    expect(
      base.copyWith(
        driverLocationUpdatedAt:
            DateTime.now().subtract(const Duration(minutes: 3)),
      ).hasFreshDriverLocation,
      isFalse,
    );
    expect(
      base.copyWith(driverLocationUpdatedAt: DateTime.now())
          .hasFreshDriverLocation,
      isTrue,
    );
  });

  group('TaxiPlaceSearchService.mergeSuggestions', () {
    test('prefers local hits and deduplicates by display name', () {
      final from = const LatLng(32.9256, 44.7766);
      final merged = TaxiPlaceSearchService.mergeSuggestions(
        localHits: [
          PlaceSearchHit(
            place: const SuwayraPlace(
              name: 'مجمع الكفيل',
              latitude: 32.93,
              longitude: 44.77,
            ),
            source: 'server',
          ),
        ],
        googleResults: const [
          TaxiPlaceSuggestion(
            displayName: 'مجمع الكفيل',
            source: 'google',
            googlePlaceId: 'abc',
          ),
          TaxiPlaceSuggestion(
            displayName: 'مستشفى الصويرة',
            source: 'google',
            googlePlaceId: 'def',
          ),
        ],
        distanceFrom: from,
        maxResults: 5,
      );

      expect(merged.length, 2);
      expect(merged.first.source, 'server');
      expect(merged.first.distanceKm, isNotNull);
      expect(merged.first.distanceKm!, greaterThanOrEqualTo(0));
      expect(merged.last.displayName, 'مستشفى الصويرة');
    });
  });

  group('TaxiFareCalculator', () {
    test('uses included distance before extra km pricing', () {
      expect(
        TaxiFareCalculator.fareForType(1.5, TaxiType.sixSeater),
        TaxiFareCalculator.sixSeaterBase,
      );
      expect(
        TaxiFareCalculator.fareForType(3.0, TaxiType.sixSeater),
        greaterThan(TaxiFareCalculator.sixSeaterBase),
      );
    });

    test('doubles effective distance for round trip fares', () {
      final oneWay = TaxiFareCalculator.fareForTypeWithRoundTrip(
        4,
        TaxiType.economic,
        false,
      );
      final roundTrip = TaxiFareCalculator.fareForTypeWithRoundTrip(
        4,
        TaxiType.economic,
        true,
      );
      expect(roundTrip, greaterThan(oneWay));
    });
  });

  testWidgets('shows destination only after pickup is selected', (tester) async {
    final pickup = TextEditingController();
    final dropoff = TextEditingController();
    addTearDown(pickup.dispose);
    addTearDown(dropoff.dispose);

    Widget fields({required bool pickupSelected}) => MaterialApp(
      home: Scaffold(
        body: TaxiTripRouteFieldsCard(
          pickupController: pickup,
          dropoffController: dropoff,
          showPickup: !pickupSelected,
          showDropoff: pickupSelected,
          onPickupTap: () {},
          onDropoffTap: () {},
          onPickupClear: () {},
          onDropoffClear: () {},
        ),
      ),
    );

    await tester.pumpWidget(fields(pickupSelected: false));
    expect(tester.widget<TextField>(find.byType(TextField)).controller, pickup);

    await tester.pumpWidget(fields(pickupSelected: true));
    expect(tester.widget<TextField>(find.byType(TextField)).controller, dropoff);
  });
}
