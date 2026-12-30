import 'dart:convert';

/// A fingerprint of everything in a realtime trip row except live coordinates.
/// Any unknown or non-location change must still refresh the authoritative trip.
String? taxiTripNonLocationFingerprint(Map<String, dynamic> row) {
  final payload = row['request_payload'];
  if (row['id'] == null || row['status_key'] == null || payload is! Map) {
    return null;
  }
  final details = Map<String, dynamic>.from(payload);
  for (final key in const [
    'driverLat', 'driverLng', 'driverLocationUpdatedAt', 'updatedAt',
    'liveEtaSeconds', 'liveEtaDistanceKm',
  ]) {
    details.remove(key);
  }
  final stable = Map<String, dynamic>.from(row)
    ..remove('updated_at')
    ..['request_payload'] = details;
  return jsonEncode(stable);
}

DateTime? taxiTripLocationTimestamp(Map<String, dynamic> row) {
  final payload = row['request_payload'];
  if (payload is! Map) return null;
  return DateTime.tryParse('${payload['driverLocationUpdatedAt'] ?? ''}');
}
