import 'package:flutter_test/flutter_test.dart';
import '../lib/modules/taxi/utils/taxi_realtime_location_filter.dart';

void main() {
  test('only coordinate and ETA changes share a fingerprint', () {
    final original = <String, dynamic>{'id':'trip', 'status_key':'accepted', 'updated_at':'old', 'request_payload': {'driverLat':32.0,'driverLng':44.0,'driverLocationUpdatedAt':'2026-12-30T12:00:00Z','fare':2000}};
    final next = <String, dynamic>{...original,'updated_at':'new','request_payload': {...original['request_payload'] as Map,'driverLat':32.1,'driverLocationUpdatedAt':'2026-12-30T12:00:03Z','liveEtaSeconds':30}};
    expect(taxiTripNonLocationFingerprint(original), taxiTripNonLocationFingerprint(next));
    expect(taxiTripLocationTimestamp(next), DateTime.utc(2026,12,30,12,0,3));
    expect(taxiTripNonLocationFingerprint({...next,'status_key':'picked_up'}), isNot(taxiTripNonLocationFingerprint(next)));
    expect(taxiTripNonLocationFingerprint({...next,'request_payload': {...next['request_payload'] as Map,'fare':2250}}), isNot(taxiTripNonLocationFingerprint(next)));
    expect(taxiTripNonLocationFingerprint({'id':'trip'}), isNull);
  });
}
