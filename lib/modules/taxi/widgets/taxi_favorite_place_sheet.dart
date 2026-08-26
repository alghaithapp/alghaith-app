import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../services/app_location_service.dart';
import '../../../../widgets/location_picker_screen.dart';
import '../models/taxi_favorite_place.dart';
import '../services/taxi_place_search_service.dart';
import '../services/taxi_places_service.dart';
import '../utils/taxi_distance_calculator.dart';

/// حوار إضافة/تعديل مكان مفضل.
Future<TaxiFavoritePlace?> showTaxiFavoritePlaceSheet(
  BuildContext context, {
  TaxiFavoritePlace? existing,
  String? presetLabel,
}) {
  return showModalBottomSheet<TaxiFavoritePlace>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFFF8FAFB),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => _TaxiFavoritePlaceSheet(
      existing: existing,
      presetLabel: presetLabel,
    ),
  );
}

class _TaxiFavoritePlaceSheet extends StatefulWidget {
  final TaxiFavoritePlace? existing;
  final String? presetLabel;

  const _TaxiFavoritePlaceSheet({this.existing, this.presetLabel});

  @override
  State<_TaxiFavoritePlaceSheet> createState() => _TaxiFavoritePlaceSheetState();
}

class _TaxiFavoritePlaceSheetState extends State<_TaxiFavoritePlaceSheet> {
  late final TextEditingController _labelController;
  late final TextEditingController _addressController;
  LatLng? _coord;
  bool _isLocating = false;
  List<TaxiPlaceSuggestion> _suggestions = [];
  Timer? _debounce;
  bool _isSaving = false;

  static const _presetLabels = ['المنزل', 'العمل', 'الجامعة', 'أخرى'];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final initialLabel = existing?.label ?? widget.presetLabel ?? 'المنزل';
    _labelController = TextEditingController(text: initialLabel);
    _addressController = TextEditingController(text: existing?.address ?? '');
    if (existing != null && existing.lat != 0 && existing.lng != 0) {
      _coord = existing.coord;
    }
    _addressController.addListener(_onAddressChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _labelController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _onAddressChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final query = _addressController.text.trim();
      if (query.length < 2) {
        if (mounted) setState(() => _suggestions = []);
        return;
      }
      final results = await TaxiPlaceSearchService.search(
        query: query,
        bias: _coord,
      );
      if (!mounted) return;
      setState(() => _suggestions = results);
    });
  }

  Future<void> _selectSuggestion(TaxiPlaceSuggestion suggestion) async {
    LatLng? coord = suggestion.latLng;
    var address = suggestion.displayName;

    if (coord == null &&
        suggestion.googlePlaceId != null &&
        suggestion.googlePlaceId!.isNotEmpty) {
      final resolved = await TaxiPlaceSearchService.resolve(suggestion);
      coord = resolved.coord;
      address = resolved.address;
    }

    if (!mounted) return;
    _addressController.text = address;
    _coord = coord;
    setState(() => _suggestions = []);
  }

  /// تحديد من الخريطة بنفس أسلوب طلب التكسي: حرّك الخريطة ثم أكّد المركز.
  Future<void> _pickFromMap() async {
    final initial = _coord;
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'تحديد الموقع من الخريطة',
          initialLatitude: initial?.latitude,
          initialLongitude: initial?.longitude,
        ),
      ),
    );
    if (picked == null || !mounted) return;

    var address = picked.address.trim();
    final point = LatLng(picked.latitude, picked.longitude);
    try {
      final place = await TaxiPlacesService.resolveMapTapPlace(point);
      if (place.displayName.trim().isNotEmpty) {
        address = place.displayName.trim();
      }
    } catch (_) {}

    if (!mounted) return;
    _addressController.text = address;
    _coord = point;
    setState(() => _suggestions = []);
  }

  /// تحديد الموقع الحالي عبر GPS — يعبّئ الإحداثيات والعنوان مباشرة.
  Future<void> _useCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      final permission2 = await Geolocator.checkPermission();
      if (permission2 == LocationPermission.denied ||
          permission2 == LocationPermission.deniedForever) {
        _showMessage('فعّل صلاحية الموقع أولاً');
        return;
      }
      final pos = await AppLocationService.instance
          .refreshIfPermitted()
          .then((p) => p)
          .catchError((_) => null);
      final position = pos ??
          (await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 12),
            ),
          ).catchError((_) => null));
      if (position == null) {
        _showMessage('تعذر تحديد موقعك. فعّل GPS وحاول مجدداً.');
        return;
      }
      final point = LatLng(position.latitude, position.longitude);
      final address =
          await TaxiPlacesService.reverseGeocode(point).catchError((_) => '');
      if (!mounted) return;
      _coord = point;
      if (address.isNotEmpty) {
        _addressController.text = address;
      }
      setState(() {});
    } catch (error) {
      debugPrint('saved place locate error: $error');
      _showMessage('تعذر تحديد موقعك. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _save() async {
    final label = _labelController.text.trim();
    final address = _addressController.text.trim();
    if (label.isEmpty || address.isEmpty) {
      _showMessage('أدخل اسم المكان والعنوان');
      return;
    }
    if (_coord == null) {
      final results = await TaxiPlacesService.autocomplete(address);
      if (results.isNotEmpty) {
        await _selectSuggestion(results.first);
      }
    }
    final coord = _coord;
    if (coord == null || coord.latitude == 0 || coord.longitude == 0) {
      _showMessage('اختر عنواناً من الاقتراحات أو حدّده من الخريطة أو GPS');
      return;
    }

    setState(() => _isSaving = true);
    final place = TaxiFavoritePlace(
      id: widget.existing?.id ?? 'fav-${DateTime.now().millisecondsSinceEpoch}',
      label: label,
      address: address,
      lat: coord.latitude,
      lng: coord.longitude,
      sortOrder: widget.existing?.sortOrder ?? 0,
    );
    if (!mounted) return;
    Navigator.of(context).pop(place);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontFamily: 'Cairo')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final labelText = _labelController.text.trim();

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 22 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFD0D5DD),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.existing == null ? 'إضافة مكان مفضل' : 'تعديل المكان',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'اختر نوعاً سريعاً أو اكتب اسماً خاصاً، ثم حدّد العنوان من البحث أو الخريطة أو موقعك.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.6,
              color: Color(0xFF667085),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _presetLabels.map((label) {
              final selected = label == 'أخرى'
                  ? !_presetLabels
                      .where((p) => p != 'أخرى')
                      .contains(labelText)
                  : labelText == label;
              return Material(
                color: selected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  onTap: () {
                    _labelController.text = label == 'أخرى' ? '' : label;
                    setState(() {});
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected
                            ? AppColors.primary
                            : const Color(0xFFE6EEF0),
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : AppColors.primary,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _labeledField(
            label: 'اسم المكان',
            child: TextField(
              controller: _labelController,
              onChanged: (_) => setState(() {}),
              decoration: _inputDecoration(),
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          _labeledField(
            label: 'العنوان',
            child: TextField(
              controller: _addressController,
              decoration: _inputDecoration(hint: 'ابحث عن العنوان...'),
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: _pickFromMap,
              icon: const Icon(Icons.map_rounded, size: 18),
              label: const Text(
                'تحديد من الخريطة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: _isLocating ? null : _useCurrentLocation,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                _isLocating ? 'جاري تحديد موقعك...' : 'استخدم موقعي الحالي',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          if (_coord != null) ...[
            const SizedBox(height: 8),
            const Text(
              'تم تحديد الموقع — يمكنك الحفظ الآن',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFF2E7D32),
              ),
            ),
          ],
          if (_suggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFEEF2F4)),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, __) => const Divider(
                    height: 1,
                    color: Color(0xFFF1F4F5),
                  ),
                  itemBuilder: (context, index) {
                    final item = _suggestions[index];
                    return ListTile(
                      dense: true,
                      title: Text(
                        item.displayName,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: item.subtitle == null
                          ? null
                          : Text(
                              item.subtitle!,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF667085),
                              ),
                            ),
                      trailing: item.distanceKm != null
                          ? Text(
                              TaxiDistanceCalculator.formatDistanceKm(
                                item.distanceKm!,
                              ),
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF475467),
                              ),
                            )
                          : null,
                      onTap: () => _selectSuggestion(item),
                    );
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _isSaving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'حفظ المكان',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _labeledField({required String label, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: Color(0xFF667085),
          ),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }

  InputDecoration _inputDecoration({String? hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: Color(0xFF98A2B3),
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFEEF2F4)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFEEF2F4)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary),
      ),
    );
  }
}
