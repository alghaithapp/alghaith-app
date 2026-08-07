import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../services/app_config_service.dart';
import '../../../../utils/extensions.dart';
import '../../../../utils/guest_gate.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../services/taxi_places_service.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../utils/taxi_fare_calculator.dart';
import '../../widgets/taxi_map_widget.dart';
import 'taxi_waiting_screen.dart';

/// طلب تكسي توصيل من مكان الزبون إلى بازار ومطاعم الغيث (وجهة مقفلة).
class TaxiBazaarDeliveryScreen extends StatefulWidget {
  const TaxiBazaarDeliveryScreen({super.key});

  @override
  State<TaxiBazaarDeliveryScreen> createState() =>
      _TaxiBazaarDeliveryScreenState();
}

class _TaxiBazaarDeliveryScreenState extends State<TaxiBazaarDeliveryScreen> {
  final _pickupController = TextEditingController();
  LatLng? _pickupCoord;
  List<LatLng>? _routePoints;
  double _distanceKm = 0;
  int _fare = 0;
  int _fullFare = 0;
  bool _loadingLocation = true;
  bool _loadingRoute = false;
  String _destinationName = 'بازار ومطاعم الغيث';
  LatLng _dropoffCoord = const LatLng(32.9488919, 44.7766857);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<TaxiProvider>();
      final phone = context.authProvider.authPhone;
      provider.startPolling(phone: phone);
      unawaited(provider.loadActiveRequest());
    });
    _loadConfigAndLocation();
  }

  @override
  void dispose() {
    _pickupController.dispose();
    super.dispose();
  }

  Future<void> _loadConfigAndLocation() async {
    final cfg = AppConfigService.instance.taxiDeliveryConfig;
    if (cfg.isNotEmpty) {
      _destinationName = AppConfigService.instance.taxiDeliveryDestinationName;
      _dropoffCoord = LatLng(
        AppConfigService.instance.taxiDeliveryDestinationLat,
        AppConfigService.instance.taxiDeliveryDestinationLng,
      );
    }
    // حدّث من السيرفر إن أمكن
    unawaited(AppConfigService.instance.refreshTaxiDelivery().then((_) {
      if (!mounted) return;
      setState(() {
        _destinationName = AppConfigService.instance.taxiDeliveryDestinationName;
        _dropoffCoord = LatLng(
          AppConfigService.instance.taxiDeliveryDestinationLat,
          AppConfigService.instance.taxiDeliveryDestinationLng,
        );
        if (_pickupCoord != null) {
          unawaited(_updateRoute(_pickupCoord!));
        }
      });
    }));

    await _useCurrentLocation();
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _loadingLocation = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _loadingLocation = false);
          _showSnack('فعّل إذن الموقع لتحديد نقطة الانطلاق.');
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final coord = LatLng(pos.latitude, pos.longitude);
      final address = await TaxiPlacesService.reverseGeocode(coord);
      if (!mounted) return;
      setState(() {
        _pickupCoord = coord;
        _pickupController.text =
            address.trim().isNotEmpty ? address.trim() : 'موقعي الحالي';
        _loadingLocation = false;
      });
      await _updateRoute(coord);
    } catch (_) {
      if (mounted) {
        setState(() => _loadingLocation = false);
        _showSnack('تعذر الحصول على موقعك الحالي.');
      }
    }
  }

  Future<void> _setPickup(LatLng coord, {String? address}) async {
    final resolved =
        (address != null && address.trim().isNotEmpty)
            ? address.trim()
            : await TaxiPlacesService.reverseGeocode(coord);
    if (!mounted) return;
    setState(() {
      _pickupCoord = coord;
      _pickupController.text =
          resolved.trim().isNotEmpty ? resolved.trim() : 'نقطة الانطلاق';
    });
    await _updateRoute(coord);
  }

  Future<void> _updateRoute(LatLng pickup) async {
    setState(() => _loadingRoute = true);
    try {
      final route = await TaxiPlacesService.fetchDrivingRoute(pickup, _dropoffCoord);
      final km = route.distanceKm ??
          TaxiDistanceCalculator.calculateDistance(
            pickup.latitude,
            pickup.longitude,
            _dropoffCoord.latitude,
            _dropoffCoord.longitude,
          );
      final fullFare = TaxiFareCalculator.bazaarDeliveryFullFare(km);
      final fare = TaxiFareCalculator.bazaarDeliveryDiscountedFare(km);
      if (!mounted) return;
      setState(() {
        _routePoints =
            route.points.length >= 2 ? route.points : [_pickupCoord!, _dropoffCoord];
        _distanceKm = km;
        _fullFare = fullFare;
        _fare = fare;
        _loadingRoute = false;
      });
    } catch (_) {
      final km = TaxiDistanceCalculator.calculateDistance(
        pickup.latitude,
        pickup.longitude,
        _dropoffCoord.latitude,
        _dropoffCoord.longitude,
      );
      final fullFare = TaxiFareCalculator.bazaarDeliveryFullFare(km);
      final fare = TaxiFareCalculator.bazaarDeliveryDiscountedFare(km);
      if (!mounted) return;
      setState(() {
        _routePoints = [pickup, _dropoffCoord];
        _distanceKm = km;
        _fullFare = fullFare;
        _fare = fare;
        _loadingRoute = false;
      });
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, style: const TextStyle(fontFamily: 'Cairo'))),
    );
  }

  Future<void> _confirm() async {
    if (!GuestGate.requireAccount(context, message: 'سجّل دخولك لطلب تكسي التوصيل.')) {
      return;
    }
    final pickup = _pickupCoord;
    if (pickup == null) {
      _showSnack('حدّد نقطة الانطلاق أولاً.');
      return;
    }
    if (_fare <= 0 || _distanceKm <= 0) {
      _showSnack('تعذر حساب الأجرة. حاول مجدداً.');
      return;
    }

    final params = TaxiTripCreateParams(
      pickupAddress: _pickupController.text.trim().isNotEmpty
          ? _pickupController.text.trim()
          : 'نقطة الانطلاق',
      dropoffAddress: _destinationName,
      pickupLat: pickup.latitude,
      pickupLng: pickup.longitude,
      dropoffLat: _dropoffCoord.latitude,
      dropoffLng: _dropoffCoord.longitude,
      distanceKm: _distanceKm,
      taxiType: TaxiType.economic.toApiName,
      confirmedFare: _fare,
      serviceKind: 'taxi_delivery',
    );

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TaxiWaitingScreen(createParams: params),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TaxiProvider>();
    final active = provider.currentRequest;
    final hasActive = active != null && !active.isCompleted && !active.isCancelled;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text('تكسي توصيل'),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  TaxiMapWidget(
                    pickupLocation: _pickupCoord,
                    dropoffLocation: _dropoffCoord,
                    routePoints: _routePoints,
                    showCrosshair: _pickupCoord == null,
                    onMapTap: hasActive
                        ? null
                        : (latlng) => _setPickup(latlng),
                    onPickupDragEnd: hasActive
                        ? null
                        : (latlng) => _setPickup(latlng),
                  ),
                  if (_loadingLocation || _loadingRoute)
                    const Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 12,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'الوجهة ثابتة: توصيل إلى بازار ومطاعم الغيث فقط.',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _LockedField(
                      label: 'نقطة الانطلاق',
                      value: _pickupController.text.isEmpty
                          ? 'اضغط على الخريطة أو استخدم موقعك'
                          : _pickupController.text,
                      icon: Icons.my_location,
                      trailing: IconButton(
                        onPressed: hasActive ? null : _useCurrentLocation,
                        icon: const Icon(Icons.gps_fixed, color: AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LockedField(
                      label: 'نقطة الوصول',
                      value: _destinationName,
                      icon: Icons.storefront_rounded,
                      locked: true,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_fullFare > 0 && _fullFare != _fare)
                                Text(
                                  '${_fullFare.toLocaleString()} د.ع',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    color: Colors.grey.shade500,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                              Text(
                                _distanceKm > 0
                                    ? '${_distanceKm.toStringAsFixed(1)} كم · ${_fare.toLocaleString()} د.ع'
                                    : 'اختر نقطة الانطلاق لحساب الأجرة',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              if (_fare > 0)
                                Text(
                                  'خصم 50٪ على تكسي التوصيل',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        FilledButton(
                          onPressed: hasActive || _fare <= 0 ? null : _confirm,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 14,
                            ),
                          ),
                          child: Text(
                            hasActive ? 'لديك رحلة نشطة' : 'تأكيد الطلب',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LockedField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool locked;
  final Widget? trailing;

  const _LockedField({
    required this.label,
    required this.value,
    required this.icon,
    this.locked = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE6E6E6)),
        color: locked ? const Color(0xFFF7F7F7) : Colors.white,
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade600,
                  ),
                ),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (locked)
            const Icon(Icons.lock_outline, size: 18, color: Colors.grey)
          else if (trailing != null)
            trailing!,
        ],
      ),
    );
  }
}
