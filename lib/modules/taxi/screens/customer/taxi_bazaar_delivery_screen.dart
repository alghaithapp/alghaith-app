import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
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
import '../../services/taxi_api_service.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_collapse_panel_controls.dart';
import 'taxi_waiting_screen.dart';

/// طلب تكسي البازار من مكان الزبون إلى بازار ومطاعم الغيث (وجهة مقفلة).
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
  bool _loadingLocation = true;
  bool _loadingRoute = false;
  bool _panelCollapsed = false;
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
    HapticFeedback.mediumImpact();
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
      final fare = await _estimateBazaarFare(km, pickup);
      if (!mounted) return;
      setState(() {
        _routePoints =
            route.points.length >= 2 ? route.points : [_pickupCoord!, _dropoffCoord];
        _distanceKm = km;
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
      final fare = await _estimateBazaarFare(km, pickup);
      if (!mounted) return;
      setState(() {
        _routePoints = [pickup, _dropoffCoord];
        _distanceKm = km;
        _fare = fare;
        _loadingRoute = false;
      });
    }
  }

  Future<int> _estimateBazaarFare(double km, LatLng pickup) async {
    try {
      final fares = await TaxiApiService.estimateFares(
        distanceKm: km,
        isRoundTrip: false,
        pickupAddress: _pickupController.text,
        dropoffAddress: _destinationName,
        pickupLat: pickup.latitude,
        pickupLng: pickup.longitude,
        dropoffLat: _dropoffCoord.latitude,
        dropoffLng: _dropoffCoord.longitude,
      );
      return fares['economic'] ?? 0;
    } catch (_) {
      return 0;
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, style: const TextStyle(fontFamily: 'Cairo'))),
    );
  }

  Future<void> _confirm() async {
    if (!GuestGate.requireAccount(context, message: 'سجّل دخولك لطلب تكسي البازار.')) {
      return;
    }
    final pickup = _pickupCoord;
    if (pickup == null) {
      _showSnack('حدّد نقطة الانطلاق أولاً.');
      return;
    }
    if (_fare <= 0 || !TaxiDistanceCalculator.isValidTripDistance(_distanceKm)) {
      _showSnack(
        TaxiDistanceCalculator.tooShortDistanceMessage(distanceKm: _distanceKm),
      );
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
    final hasActive =
        active != null && !active.isCompleted && !active.isCancelled;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        body: Column(
          children: [
            ColoredBox(
              color: AppColors.primary,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: SizedBox(
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Text(
                          'تكسي البازار',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Row(
                          children: [
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () =>
                                    Navigator.of(context).maybePop(),
                                borderRadius: BorderRadius.circular(16),
                                child: const SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 20,
                                    color: AppColors.accent,
                                  ),
                                ),
                              ),
                            ),
                            const Spacer(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  TaxiMapWidget(
                    pickupLocation: _pickupCoord,
                    dropoffLocation: _dropoffCoord,
                    routePoints: _routePoints,
                    showCrosshair: _pickupCoord == null,
                    routeColor: AppColors.primary,
                    pickupInfoTitle: 'نقطة الانطلاق',
                    dropoffInfoTitle: _destinationName,
                    dropoffDraggable: false,
                    pickupMarkerHue: gmaps.BitmapDescriptor.hueCyan,
                    dropoffMarkerHue: gmaps.BitmapDescriptor.hueOrange,
                    onMapLongPress: hasActive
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
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _panelCollapsed
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            child: TaxiCollapsedTripBar(
                              pickupAddress: _pickupController.text.trim(),
                              dropoffAddress: _destinationName,
                              fareLabel: _fare > 0
                                  ? '${_fare.toLocaleString()} د.ع'
                                  : '—',
                              onExpand: () =>
                                  setState(() => _panelCollapsed = false),
                            ),
                          )
                        : Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 18,
                            offset: Offset(0, -4),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 42,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD7DEE0),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TaxiCollapsePanelButton(
                                  onTap: () =>
                                      setState(() => _panelCollapsed = true),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF4DE),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(
                                      Icons.info_outline_rounded,
                                      size: 18,
                                      color: AppColors.accent,
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'العودة مجانية • حد أقصى 4 ركاب',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: AppColors.accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              _BazaarLocationField(
                                label: 'نقطة الانطلاق',
                                value: _pickupController.text.isEmpty
                                    ? 'اضغط مطولاً على الخريطة أو استخدم موقعك'
                                    : _pickupController.text,
                                icon: Icons.location_on_rounded,
                                accent: AppColors.primary,
                                trailing: hasActive
                                    ? null
                                    : IconButton(
                                        onPressed: _useCurrentLocation,
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 36,
                                          minHeight: 36,
                                        ),
                                        icon: const Icon(
                                          Icons.my_location_rounded,
                                          size: 20,
                                          color: AppColors.primary,
                                        ),
                                      ),
                              ),
                              const SizedBox(height: 10),
                              _BazaarLocationField(
                                label: 'نقطة الوصول',
                                value: _destinationName,
                                icon: Icons.lock_rounded,
                                accent: AppColors.accent,
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFE8EEF0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _fare > 0
                                          ? Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${_distanceKm.toStringAsFixed(1)} كم • ${_fare.toLocaleString()} د.ع',
                                                  style: const TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 16,
                                                    color: AppColors.primary,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                const Text(
                                                  'الذهاب مدفوع • العودة مجانية',
                                                  style: TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFF5A6B6E),
                                                  ),
                                                ),
                                              ],
                                            )
                                          : const Text(
                                              'اختر نقطة الانطلاق لحساب الأجرة',
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                                color: Color(0xFF7A8A8D),
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF2F2F7),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: const Color(0xFFE8EEF0),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.account_balance_wallet_outlined,
                                        color: AppColors.primary,
                                        size: 22,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  onPressed: hasActive ||
                                          _loadingLocation ||
                                          _loadingRoute ||
                                          _fare <= 0
                                      ? null
                                      : _confirm,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    disabledBackgroundColor:
                                        const Color(0xFFB0BEC0),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  child: Text(
                                    hasActive
                                        ? 'لديك رحلة نشطة'
                                        : (_loadingLocation || _loadingRoute)
                                            ? 'جاري حساب الأجرة…'
                                            : (_fare <= 0
                                                ? 'حدّد نقطة الانطلاق أولاً'
                                                : 'تأكيد الطلب'),
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BazaarLocationField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final Widget? trailing;

  const _BazaarLocationField({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EEF0)),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 4),
            trailing!,
          ],
        ],
      ),
    );
  }
}
