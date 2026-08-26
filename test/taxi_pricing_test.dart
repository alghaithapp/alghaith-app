import 'package:flutter_test/flutter_test.dart';
import 'package:alghaith_app/modules/taxi/utils/taxi_fare_calculator.dart';
import 'package:alghaith_app/modules/taxi/models/taxi_request.dart';

void main() {
  group('TaxiFareCalculator', () {
    test('tuktuk: up to 2km is 1000', () {
      expect(TaxiFareCalculator.fareForType(1.0, TaxiType.tuktuk), 1000);
      expect(TaxiFareCalculator.fareForType(2.0, TaxiType.tuktuk), 1000);
    });

    test('tuktuk: 3km is 1250', () {
      expect(TaxiFareCalculator.fareForType(3.0, TaxiType.tuktuk), 1250);
    });

    test('wazz: up to 2km is 1500', () {
      expect(TaxiFareCalculator.fareForType(1.0, TaxiType.wazz), 1500);
      expect(TaxiFareCalculator.fareForType(2.0, TaxiType.wazz), 1500);
    });

    test('wazz: 3km rounds to nearest 250', () {
      // 1500 + 300 = 1800 → أقرب فئة 250 هي 1750
      expect(TaxiFareCalculator.fareForType(3.0, TaxiType.wazz), 1750);
    });

    test('economic: minimum 2000 through 1.5km', () {
      expect(TaxiFareCalculator.fareForType(1.0, TaxiType.economic), 2000);
      expect(TaxiFareCalculator.fareForType(1.5, TaxiType.economic), 2000);
      expect(TaxiFareCalculator.fareForType(2.0, TaxiType.economic), 2250);
    });

    test('economic: 3km is 2750', () {
      expect(TaxiFareCalculator.fareForType(3.0, TaxiType.economic), 2750);
    });

    test('economic: 5km is 3750', () {
      expect(TaxiFareCalculator.fareForType(5.0, TaxiType.economic), 3750);
    });

    test('economic city formula at 13km then 300 IQD/km above that', () {
      expect(TaxiFareCalculator.fareForType(13.0, TaxiType.economic), 7750);
      expect(
        TaxiFareCalculator.fareForType(35.0, TaxiType.economic, interGovernorate: true),
        10500,
      );
      expect(
        TaxiFareCalculator.fareForTypeWithRoundTrip(
          35.0,
          TaxiType.economic,
          true,
          interGovernorate: true,
        ),
        16750,
      );
    });

    test('only small types restricted above 10km; economic and starx11 allowed', () {
      expect(TaxiFareCalculator.isEconomicOnlyDistance(10.0), isFalse);
      expect(TaxiFareCalculator.isEconomicOnlyDistance(10.01), isTrue);
      expect(TaxiFareCalculator.isAllowedOnLongDistance(TaxiType.economic), isTrue);
      expect(TaxiFareCalculator.isAllowedOnLongDistance(TaxiType.starx11), isTrue);
      expect(TaxiFareCalculator.isAllowedOnLongDistance(TaxiType.tuktuk), isFalse);
    });

    test('starx11 is 50% above economic by default', () {
      final economic = TaxiFareCalculator.fareForType(3.0, TaxiType.economic);
      expect(economic, 2750);
      expect(
        TaxiFareCalculator.fareForType(3.0, TaxiType.starx11),
        TaxiFareCalculator.applyStarx11Markup(economic),
      );
      expect(TaxiFareCalculator.fareForType(3.0, TaxiType.starx11), 4250);
    });

    test('has no maximum fare cap', () {
      expect(
        TaxiFareCalculator.fareForType(200.0, TaxiType.economic, interGovernorate: true),
        60000,
      );
    });

    test('inter-governorate economic is 300 IQD per km without a floor', () {
      expect(
        TaxiFareCalculator.fareForType(63, TaxiType.economic, interGovernorate: true),
        19000,
      );
      expect(
        TaxiFareCalculator.fareForTypeWithRoundTrip(
          63,
          TaxiType.economic,
          true,
          interGovernorate: true,
        ),
        30500,
      );
      expect(
        TaxiFareCalculator.fareForType(93.5, TaxiType.economic, interGovernorate: true),
        28000,
      );
      expect(
        TaxiFareCalculator.fareForTypeWithRoundTrip(
          93.5,
          TaxiType.economic,
          true,
          interGovernorate: true,
        ),
        44750,
      );
    });

    test('detects Wasit to Karbala as inter-governorate', () {
      expect(
        TaxiFareCalculator.isInterGovernorateTrip(
          oneWayDistanceKm: 93.5,
          pickupAddress: 'الصويرة، محافظة واسط',
          dropoffAddress: 'شارع باب بغداد، كربلاء',
          pickupLat: 32.948441,
          pickupLng: 44.777220,
          dropoffLat: 32.621012,
          dropoffLng: 44.038816,
        ),
        isTrue,
      );
    });

    test('uses 300 IQD/km for any trip over 13km', () {
      expect(
        TaxiFareCalculator.isInterGovernorateTrip(
          oneWayDistanceKm: 13,
          pickupAddress: 'الصويرة، محافظة واسط',
          dropoffAddress: 'الكوت، محافظة واسط',
        ),
        isFalse,
      );
      expect(
        TaxiFareCalculator.isInterGovernorateTrip(
          oneWayDistanceKm: 35,
          pickupAddress: 'الصويرة، محافظة واسط',
          dropoffAddress: 'الكوت، محافظة واسط',
        ),
        isTrue,
      );
    });

    test('rounds to nearest 250 IQD', () {
      expect(TaxiFareCalculator.roundFareToNearestStep(1430), 1500);
      expect(TaxiFareCalculator.roundFareToNearestStep(1700), 1750);
      expect(TaxiFareCalculator.roundFareToNearestStep(1370), 1250);
    });

    test('TaxiType API mapping', () {
      expect(TaxiTypeX.fromApiName('tuktuk'), TaxiType.tuktuk);
      expect(TaxiTypeX.fromApiName('wazz'), TaxiType.wazz);
      expect(TaxiTypeX.fromApiName('starx11'), TaxiType.starx11);
      expect(TaxiTypeX.fromApiName('super'), TaxiType.economic);
      expect(TaxiType.tuktuk.toApiName, 'tuktuk');
      expect(TaxiType.starx11.toApiName, 'starx11');
    });
  });
}
