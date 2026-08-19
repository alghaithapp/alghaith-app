import '../utils/taxi_distance_calculator.dart';
import 'taxi_request.dart';

class TaxiTripCreateParams {
  const TaxiTripCreateParams({
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropoffLat,
    required this.dropoffLng,
    required this.distanceKm,
    required this.taxiType,
    required this.confirmedFare,
    this.waypoints = const [],
    this.isRoundTrip = false,
    this.waitingMinutes,
    this.serviceKind,
    this.tripMode,
  });

  final String pickupAddress;
  final String dropoffAddress;
  final double pickupLat;
  final double pickupLng;
  final double dropoffLat;
  final double dropoffLng;
  final double distanceKm;
  final String taxiType;
  final int confirmedFare;
  final List<TaxiWaypoint> waypoints;
  final bool isRoundTrip;
  final int? waitingMinutes;
  final String? serviceKind;
  final String? tripMode;

  double get billedDistanceKm => TaxiDistanceCalculator.billedDistanceKm(
        distanceKm,
        isRoundTrip: isRoundTrip,
      );

  factory TaxiTripCreateParams.fromRequest(TaxiRequest request) {
    return TaxiTripCreateParams(
      pickupAddress: request.pickupAddress,
      dropoffAddress: request.dropoffAddress,
      pickupLat: request.pickupLat,
      pickupLng: request.pickupLng,
      dropoffLat: request.dropoffLat,
      dropoffLng: request.dropoffLng,
      distanceKm: request.distanceKm,
      taxiType: request.taxiType.toApiName,
      confirmedFare: request.fare,
      waypoints: request.waypoints,
      isRoundTrip: request.isRoundTrip,
      waitingMinutes: request.waitingMinutes,
      tripMode: request.tripMode,
    );
  }
}
