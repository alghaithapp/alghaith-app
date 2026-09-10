import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../services/taxi_places_service.dart';
import '../utils/taxi_distance_calculator.dart';

/// قائمة اقتراحات البحث عن مكان.
class TaxiPlaceSuggestionsPanel extends StatelessWidget {
  const TaxiPlaceSuggestionsPanel({
    super.key,
    required this.suggestions,
    required this.isSearching,
    required this.onSelect,
    this.maxHeight = 340,
  });

  final List<TaxiPlaceSuggestion> suggestions;
  final bool isSearching;
  final ValueChanged<TaxiPlaceSuggestion> onSelect;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isSearching)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        if (suggestions.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(color: Colors.black26, blurRadius: 8),
              ],
            ),
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: suggestions.length,
              itemBuilder: (_, index) {
                final item = suggestions[index];
                return ListTile(
                  dense: true,
                  leading: Icon(
                    item.isGoogle
                        ? Icons.place_outlined
                        : item.source == 'server'
                            ? Icons.bookmark_outline
                            : Icons.location_city_outlined,
                    size: 20,
                    color: item.source == 'server'
                        ? AppColors.primaryDark
                        : AppColors.primary,
                  ),
                  title: Text(
                    item.displayName,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: _SuggestionSubtitle(item: item),
                  trailing: item.distanceKm != null
                      ? Text(
                          TaxiDistanceCalculator.formatDistanceKm(
                            item.distanceKm!,
                          ),
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey.shade700,
                          ),
                        )
                      : null,
                  onTap: () => onSelect(item),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _SuggestionSubtitle extends StatelessWidget {
  const _SuggestionSubtitle({required this.item});

  final TaxiPlaceSuggestion item;

  @override
  Widget build(BuildContext context) {
    final lines = <String>[];
    final secondary = item.subtitle?.trim();
    if (secondary != null && secondary.isNotEmpty) {
      lines.add(secondary);
    }
    final badge = item.sourceLabelAr;
    if (badge != null && badge.isNotEmpty) {
      lines.add(badge);
    }
    if (lines.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < lines.length; i++)
          Text(
            lines[i],
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: i == 0 && lines.length > 1 ? 11 : 10,
              color: i == 0 ? Colors.black87 : Colors.grey.shade600,
            ),
          ),
      ],
    );
  }
}
