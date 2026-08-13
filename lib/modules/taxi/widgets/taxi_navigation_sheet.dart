import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../utils/helpers.dart';
import '../models/taxi_request.dart';
import '../utils/taxi_labels.dart';

enum TaxiNavigationTarget { pickup, dropoff, stop }

Future<TaxiNavigationTarget?> showTaxiNavigationTargetSheet(
  BuildContext context, {
  required TaxiRequest request,
}) {
  final hasPickup = request.pickupLat.abs() > 0.001 && request.pickupLng.abs() > 0.001;
  final hasDropoff = request.dropoffLat.abs() > 0.001 && request.dropoffLng.abs() > 0.001;
  final stops = request.waypoints.where((w) => w.lat.abs() > 0.001 && w.lng.abs() > 0.001).toList();

  if (!hasPickup && !hasDropoff && stops.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          TaxiLabels.driverNavCoordsMissing,
          style: TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
    return Future.value(null);
  }

  if (hasPickup && !hasDropoff && stops.isEmpty) {
    return Future.value(TaxiNavigationTarget.pickup);
  }
  if (hasDropoff && !hasPickup && stops.isEmpty) {
    return Future.value(TaxiNavigationTarget.dropoff);
  }

  return showModalBottomSheet<TaxiNavigationTarget>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            TaxiLabels.driverNavSheetTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          _NavTargetTile(
            icon: Icons.person_pin_circle_rounded,
            title: 'إلى ${TaxiLabels.driverPickupLabel}',
            subtitle: request.pickupAddress,
            onTap: () => Navigator.pop(ctx, TaxiNavigationTarget.pickup),
          ),
          if (stops.isNotEmpty) ...[
            const SizedBox(height: 10),
            _NavTargetTile(
              icon: Icons.flag_rounded,
              title: 'إلى نقطة التوقف',
              subtitle: stops.first.address,
              onTap: () => Navigator.pop(ctx, TaxiNavigationTarget.stop),
            ),
          ],
          const SizedBox(height: 10),
          _NavTargetTile(
            icon: Icons.place_rounded,
            title: 'إلى ${TaxiLabels.driverDropoffLabel}',
            subtitle: request.dropoffAddress,
            onTap: () => Navigator.pop(ctx, TaxiNavigationTarget.dropoff),
          ),
        ],
      ),
    ),
  );
}

Future<void> openTaxiNavigation(
  BuildContext context, {
  required TaxiRequest request,
}) async {
  if (request.isInReturnPhase &&
      request.returnDestinationLat.abs() > 0.001 &&
      request.returnDestinationLng.abs() > 0.001) {
    await AppHelpers.openExternalMapNavigation(
      context: context,
      latitude: request.returnDestinationLat,
      longitude: request.returnDestinationLng,
    );
    return;
  }

  final target = await showTaxiNavigationTargetSheet(context, request: request);
  if (target == null || !context.mounted) return;

  final validStops = request.waypoints
      .where((w) => w.lat.abs() > 0.001 && w.lng.abs() > 0.001)
      .toList();
  final LatLng? coords = switch (target) {
    TaxiNavigationTarget.pickup =>
      request.pickupLat.abs() > 0.001 ? LatLng(request.pickupLat, request.pickupLng) : null,
    TaxiNavigationTarget.dropoff =>
      request.dropoffLat.abs() > 0.001 ? LatLng(request.dropoffLat, request.dropoffLng) : null,
    TaxiNavigationTarget.stop => validStops.isNotEmpty
        ? LatLng(validStops.first.lat, validStops.first.lng)
        : null,
  };

  if (coords == null) return;
  await AppHelpers.openExternalMapNavigation(
    context: context,
    latitude: coords.latitude,
    longitude: coords.longitude,
  );
}

class _NavTargetTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _NavTargetTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
