import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../controllers/taxi_trip_draft_controller.dart';
import '../data/taxi_known_places.dart';
import '../data/taxi_service_areas.dart';
import '../providers/taxi_provider.dart';
import '../services/taxi_places_service.dart';
import '../utils/taxi_distance_calculator.dart';

/// Bottom Sheet منبثق للبحث عن الانطلاق/الوجهة (نمط أوبر).
class TaxiSearchBottomSheet extends StatefulWidget {
  const TaxiSearchBottomSheet({
    super.key,
    required this.draft,
    required this.isPickup,
    required this.onSelected,
  });

  final TaxiTripDraftController draft;
  final bool isPickup;
  final ValueChanged<TaxiPlaceSuggestion> onSelected;

  @override
  State<TaxiSearchBottomSheet> createState() => _TaxiSearchBottomSheetState();
}

class _TaxiSearchBottomSheetState extends State<TaxiSearchBottomSheet> {
  late final TextEditingController _searchController;
  final FocusNode _focusNode = FocusNode();

  bool get _isPickup => widget.isPickup;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: _isPickup
          ? widget.draft.pickupController.text
          : widget.draft.dropoffController.text,
    );
    _searchController.addListener(_onChanged);

    // تفعيل الحقل المطلوب في المسودة
    if (_isPickup) {
      widget.draft.focusPickupSearch();
    } else {
      widget.draft.focusDropoffSearch();
    }
    widget.draft.addListener(_onDraftChanged);

    // جلب الاقتراحات فوراً إذا كان هناك نص مسبق
    final initial = _searchController.text.trim();
    if (initial.isNotEmpty) {
      widget.draft.fetchSuggestions(initial);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    widget.draft.removeListener(_onDraftChanged);
    _searchController.removeListener(_onChanged);
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  void _onChanged() {
    if (!mounted) return;
    final q = _searchController.text.trim();
    if (q.isEmpty) {
      widget.draft.clearSuggestions();
    } else {
      widget.draft.fetchSuggestions(q);
    }
    setState(() {});
  }

  void _onClear() {
    _searchController.clear();
    widget.draft.clearSuggestions();
    setState(() {});
  }

  void _onSelect(TaxiPlaceSuggestion suggestion) {
    widget.onSelected(suggestion);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final suggestions = widget.draft.suggestions;
    final isSearching = widget.draft.isSearching;
    final bg = isDark ? const Color(0xFF1C1C1E) : Colors.white;

    return Padding(
      // حشوة أسفل حسب لوحة المفاتيح
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            // مقبض السحب
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.black12,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            // العنوان + زر إغلاق
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isPickup ? 'حدد نقطة الانطلاق' : 'حدد نقطة الوصول',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white12
                            : Colors.black.withValues(alpha: 0.05),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // حقل البحث
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                focusNode: _focusNode,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  hintText: 'ابحث عن حي، شارع، أو مكان...',
                  hintStyle: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: isDark ? Colors.white38 : Colors.grey.shade500,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: isDark ? Colors.white54 : Colors.grey.shade500,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? GestureDetector(
                          onTap: _onClear,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: isDark ? Colors.white54 : Colors.grey.shade500,
                            ),
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: isDark
                      ? Colors.white10
                      : const Color(0xFFF3F4F6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            // القائمة
            if (isSearching)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            else ...[
              _buildSavedPlacesSection(isDark),
              _buildKnownPlacesSection(isDark),
              if (suggestions.isEmpty && _searchController.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 32, bottom: 24),
                  child: Text(
                    'لا توجد نتائج مطابقة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      color: isDark ? Colors.white38 : Colors.grey.shade500,
                    ),
                  ),
                )
              else if (suggestions.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 32, bottom: 24),
                  child: Text(
                    'ابدأ بكتابة اسم المكان للبحث',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      color: isDark ? Colors.white38 : Colors.grey.shade500,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: suggestions.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      indent: 62,
                      endIndent: 16,
                      color: Color(0xFFF1F5F9),
                    ),
                    itemBuilder: (context, index) {
                      final item = suggestions[index];
                      return _SuggestionTile(
                        item: item,
                        onTap: () => _onSelect(item),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
  /// قسم الأماكن المعروفة ضمن منطقة الخدمة النشطة (الصويرة حالياً).
  Widget _buildKnownPlacesSection(bool isDark) {
    final query = _searchController.text.trim().toLowerCase();
    final area = TaxiServiceAreas.active;
    final matched = taxiKnownPlacesForArea(area.id).where((place) {
      if (query.isEmpty) return true;
      return place.displayName.toLowerCase().contains(query) ||
          (place.subtitle ?? '').toLowerCase().contains(query);
    }).toList();
    if (matched.isEmpty) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
          child: Row(
            children: [
              Icon(Icons.location_city_outlined,
                  size: 15,
                  color: isDark ? Colors.white38 : Colors.grey.shade500),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'أماكن معروفة — ${area.nameAr}',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white38 : Colors.grey.shade500,
                  ),
                ),
              ),
            ],
          ),
        ),
        ...matched.map((suggestion) {
          return _SuggestionTile(
            item: suggestion,
            onTap: () => _onSelect(suggestion),
          );
        }),
        const SizedBox(height: 6),
      ],
    );
  }

  /// قسم الأماكن المحفوظة (المفضلة) — يظهر أعلى النتائج أثناء الكتابة.
  Widget _buildSavedPlacesSection(bool isDark) {
    final query = _searchController.text.trim().toLowerCase();
    final favorites = context.watch<TaxiProvider>().favoritePlaces;
    final matched = favorites.where((place) {
      if (query.isEmpty) return true;
      return place.label.toLowerCase().contains(query) ||
          place.address.toLowerCase().contains(query);
    }).toList();
    if (matched.isEmpty) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
          child: Row(
            children: [
              Icon(Icons.bookmark_rounded,
                  size: 15,
                  color: isDark ? Colors.white38 : Colors.grey.shade500),
              const SizedBox(width: 6),
              Text(
                'الأماكن المحفوظة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white38 : Colors.grey.shade500,
                ),
              ),
            ],
          ),
        ),
        ...matched.map((place) {
          final suggestion = TaxiPlaceSuggestion(
            displayName: place.label,
            subtitle: place.address,
            latLng: place.coord,
            source: 'saved',
          );
          return _SuggestionTile(
            item: suggestion,
            onTap: () => _onSelect(suggestion),
          );
        }),
        const SizedBox(height: 6),
      ],
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.item, required this.onTap});

  final TaxiPlaceSuggestion item;
  final VoidCallback onTap;

  IconData get _icon {
    if (item.isGoogle) return Icons.place_outlined;
    if (item.source == 'server') return Icons.bookmark_outline;
    if (item.source == 'saved') return Icons.bookmark_rounded;
    return Icons.location_city_outlined;
  }

  Color get _iconColor {
    if (item.source == 'server') return AppColors.primaryDark;
    if (item.source == 'saved') return const Color(0xFF68C828);
    return AppColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtitle = item.subtitle?.trim();
    final badge = item.sourceLabelAr;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_icon, size: 20, color: _iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: isDark ? Colors.white38 : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    if (badge != null && badge.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            color: isDark ? Colors.white30 : Colors.grey.shade400,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (item.distanceKm != null) ...[
                Text(
                  TaxiDistanceCalculator.formatDistanceKm(item.distanceKm!),
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white54 : Colors.grey.shade700,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Icon(
                Icons.north_west_rounded,
                size: 18,
                color: isDark ? Colors.white24 : Colors.grey.shade400,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
