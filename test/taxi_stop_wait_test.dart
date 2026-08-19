import 'package:flutter_test/flutter_test.dart';
import 'package:alghaith_app/modules/taxi/utils/taxi_stop_wait_options.dart';

void main() {
  group('TaxiStopWaitOptions', () {
    test('city trips keep the original wait fees', () {
      expect(TaxiStopWaitOptions.feeForMinutes(15, distanceKm: 8), 500);
      expect(TaxiStopWaitOptions.feeForMinutes(60, distanceKm: 12), 4000);
      expect(TaxiStopWaitOptions.feeForMinutes(240, distanceKm: 19.9), 16000);
    });

    test('20km+ trips include 4 free hours then 4000 per extra hour', () {
      expect(TaxiStopWaitOptions.feeForMinutes(240, distanceKm: 20), 0);
      expect(TaxiStopWaitOptions.feeForMinutes(300, distanceKm: 20), 4000);
      expect(TaxiStopWaitOptions.feeForMinutes(360, distanceKm: 35), 8000);
    });
  });
}
