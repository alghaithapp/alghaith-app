import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../utils/guest_gate.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../controllers/taxi_trip_draft_controller.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../services/taxi_places_service.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_open_trip_meter.dart';
import '../../widgets/taxi_place_suggestions_panel.dart';
import '../../widgets/taxi_search_bottom_sheet.dart';
import '../customer/taxi_live_tracking_screen.dart';
import '../customer/taxi_waiting_screen.dart';

/// صفحة "الرحلة المفتوحة" — طلب تكسي بدون وجهة، بالسعر بالعداد.
///
/// تعرض كافة معلومات الرحلة: تسعير العداد، نقطة الانطلاق، وتفاصيل الرحلة
/// النشطة (العداد الحالي + المسافة + الوقت + الكابتن).
class TaxiOpenTripScreen extends StatefulWidget {
  const TaxiOpenTripScreen({super.key});

  @override
  State<TaxiOpenTripScreen> createState() => _TaxiOpenTripScreenState();
}

class _TaxiOpenTripScreenState extends State<TaxiOpenTripScreen> {
  late final TaxiTripDraftController _draft;
  bool _gettingLocation = false;
  bool _isRequesting = false;

  @override
  void initState() {
    super.initState();
    _draft = TaxiTripDraftController()..isOpenTrip = true;
    _draft.addListener(_onDraftChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final phone = context.authProvider.authPhone;
      final provider = context.read<TaxiProvider>();
      provider.startPolling(phone: phone);
      unawaited(provider.loadActiveRequest());
      unawaited(_autoSetPickupFromCurrentLocation());
    });
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _draft.removeListener(_onDraftChanged);
    _draft.dispose();
    super.dispose();
  }

  Future<void> _autoSetPickupFromCurrentLocation() async {
    if (_draft.pickupCoord != null) return;
    final active = context.read<TaxiProvider>().currentRequest;
    if (active != null &&
        !active.isCompleted &&
        !active.isCancelled &&
        (active.hasAssignedDriver || active.isPending)) {
      return;
    }
    await _useCurrentLocation();
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _gettingLocation = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _gettingLocation = false);
          _showSnack('فعّل إذن الموقع لتحديد نقطة الانطلاق.');
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      await _setPickup(
        LatLng(pos.latitude, pos.longitude),
        address: await TaxiPlacesService.reverseGeocode(
          LatLng(pos.latitude, pos.longitude),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _gettingLocation = false);
        _showSnack('تعذر الحصول على موقعك الحالي.');
      }
    }
  }

  Future<void> _setPickup(LatLng coord, {String? address}) async {
    final resolved = (address != null && address.trim().isNotEmpty)
        ? address.trim()
        : await TaxiPlacesService.reverseGeocode(coord);
    if (!mounted) return;
    _draft.clearSuggestions();
    _draft.setAddressSilently(
      isPickup: true,
      address: resolved.trim().isNotEmpty ? resolved.trim() : 'موقعي الحالي',
    );
    _draft.pickupCoord = coord;
    setState(() => _gettingLocation = false);
  }

  Future<void> _setPickupFromMap(LatLng coord) async {
    if (_isRequesting) return;
    final place = await TaxiPlacesService.resolveMapTapPlace(coord);
    if (!mounted) return;
    _draft.clearSuggestions();
    _draft.setAddressSilently(
      isPickup: true,
      address: place.displayName,
    );
    _draft.pickupCoord = place.latLng ?? coord;
    setState(() {});
  }

  Future<void> _openSearchSheet() async {
    _draft.clearSuggestions();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TaxiSearchBottomSheet(
        draft: _draft,
        isPickup: true,
        onSelected: (suggestion) async {
          final result = await _draft.applySuggestion(suggestion);
          if (result.animateTo != null && mounted) {
            // تحريك الخريطة لا نحتاجه — الخريطة تُحدّث عبر pickupCoord.
          }
          _draft.clearSuggestions();
        },
      ),
    );
    _draft.clearSuggestions();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, style: const TextStyle(fontFamily: 'Cairo'))),
    );
  }

  Future<void> _requestOpenTrip() async {
    if (!GuestGate.requireAccount(context, message: 'سجّل دخولك لطلب رحلة مفتوحة.')) {
      return;
    }
    final pickup = _draft.pickupCoord;
    if (pickup == null) {
      _showSnack('حدّد نقطة الانطلاق أولاً.');
      return;
    }
    if (_isRequesting) return;
    setState(() => _isRequesting = true);
    try {
      final params = TaxiTripCreateParams(
        pickupAddress: _draft.pickupController.text.trim().isNotEmpty
            ? _draft.pickupController.text.trim()
            : 'موقعي الحالي',
        dropoffAddress: 'رحلة مفتوحة',
        pickupLat: pickup.latitude,
        pickupLng: pickup.longitude,
        dropoffLat: 0,
        dropoffLng: 0,
        distanceKm: 0,
        taxiType: 'economic',
        confirmedFare: 1500,
        tripMode: 'open',
      );
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TaxiWaitingScreen(createParams: params),
        ),
      );
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  void _openTracking() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TaxiLiveTrackingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TaxiProvider>();
    final active = provider.currentRequest;
    final hasActive = active != null && !active.isCompleted && !active.isCancelled;
    final activeOpenTrip = hasActive && active.isOpenTrip;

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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: SizedBox(
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Text(
                          'رحلة مفتوحة',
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
                                onTap: () => Navigator.of(context).maybePop(),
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
                    pickupLocation: _draft.pickupCoord,
                    showCrosshair: !hasActive && _draft.pickupCoord == null,
                    pickupInfoTitle: 'نقطة الانطلاق',
                    onMapTap: hasActive ? null : _setPickupFromMap,
                    onPickupDragEnd: hasActive ? null : _setPickupFromMap,
                  ),
                  if (_gettingLocation)
                    const Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: CircularProgressIndicator(color: AppColors.primary),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (hasActive)
                                _buildActiveTripCard(active, activeOpenTrip)
                              else ...[
                                _buildPickupField(),
                                if (_draft.suggestions.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxHeight: 210),
                                    child: TaxiPlaceSuggestionsPanel(
                                      suggestions: _draft.suggestions,
                                      isSearching: _draft.isSearching,
                                      onSelect: (suggestion) {
                                        unawaited(_draft.applySuggestion(suggestion));
                                        _draft.clearSuggestions();
                                        FocusScope.of(context).unfocus();
                                      },
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                const _OpenTripPricingCard(),
                                const SizedBox(height: 14),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton(
                                    onPressed: _requestOpenTrip,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: Text(
                                      _isRequesting ? 'جاري الطلب...' : 'اطلب رحلة مفتوحة',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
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

  Widget _buildPickupField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EEF0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on_rounded, color: AppColors.primary, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _draft.pickupController,
              readOnly: false,
              textInputAction: TextInputAction.done,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                hintText: 'نقطة الانطلاق — اكتب أو اختر من الخريطة',
                hintStyle: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: Color(0xFF9AA9AC),
                ),
                border: InputBorder.none,
                isDense: true,
              ),
              onSubmitted: (_) => FocusScope.of(context).unfocus(),
            ),
          ),
          IconButton(
            onPressed: _useCurrentLocation,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.my_location_rounded, size: 20, color: AppColors.primary),
          ),
          IconButton(
            onPressed: _openSearchSheet,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.search_rounded, size: 20, color: AppColors.primary),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTripCard(TaxiRequest request, bool isOpenTrip) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              const Icon(Icons.local_taxi_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isOpenTrip
                      ? 'رحلة مفتوحة نشطة'
                      : 'لديك رحلة نشطة',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const Icon(Icons.info_outline_rounded, color: AppColors.primary, size: 18),
            ],
          ),
        ),
        if (isOpenTrip && request.isPickedUp) ...[
          const SizedBox(height: 12),
          TaxiOpenTripMeter(request: request),
        ],
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _openTracking,
            icon: const Icon(Icons.route_rounded, size: 18),
            label: const Text(
              'عرض تفاصيل الرحلة',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 15),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }
}

/// بطاقة تسعير العداد للرحلة المفتوحة.
class _OpenTripPricingCard extends StatelessWidget {
  const _OpenTripPricingCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.speed_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 8),
              Text(
                'السعر بالعداد حسب المسافة والوقت',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          Row(
            children: [
              _PricingStat(value: '1,500 د.ع', label: 'بداية الرحلة'),
              SizedBox(width: 10),
              _PricingStat(value: '+400 د.ع', label: 'لكل كيلومتر'),
              SizedBox(width: 10),
              _PricingStat(value: '+60 د.ع', label: 'لكل دقيقة'),
            ],
          ),
          SizedBox(height: 10),
          Text(
            'بدون وجهة محددة — تركب وتدفع حسب العداد، والسعر النهائي يتحدد عند نهاية الرحلة.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              color: Color(0xFF5A6B6E),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _PricingStat extends StatelessWidget {
  const _PricingStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE8EEF0)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
