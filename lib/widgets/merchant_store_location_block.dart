import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../utils/helpers.dart';
import '../utils/merchant_profile_fields.dart';

/// عنوان المتجر نصاً + زر لفتح الموقع الدقيق على الخريطة.
class MerchantStoreLocationBlock extends StatelessWidget {
  final String address;
  final double? latitude;
  final double? longitude;
  final String emptyAddressLabel;
  final bool compact;

  const MerchantStoreLocationBlock({
    super.key,
    required this.address,
    this.latitude,
    this.longitude,
    this.emptyAddressLabel = 'العنوان غير متوفر',
    this.compact = false,
  });

  factory MerchantStoreLocationBlock.fromProfile(
    Map<String, dynamic>? profile, {
    Key? key,
    String emptyAddressLabel = 'العنوان غير متوفر',
    bool compact = false,
  }) {
    return MerchantStoreLocationBlock(
      key: key,
      address: MerchantProfileFields.addressFromMap(profile),
      latitude: MerchantProfileFields.latitudeFromMap(profile),
      longitude: MerchantProfileFields.longitudeFromMap(profile),
      emptyAddressLabel: emptyAddressLabel,
      compact: compact,
    );
  }

  bool get _hasMap => latitude != null && longitude != null;

  Future<void> _openMap(BuildContext context) async {
    if (!_hasMap) return;
    await AppHelpers.openExternalMapNavigation(
      latitude: latitude!,
      longitude: longitude!,
      context: context,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayAddress =
        address.trim().isNotEmpty ? address.trim() : emptyAddressLabel;

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.location_on_rounded,
                  size: 18, color: Colors.grey.shade600),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  displayAddress,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (_hasMap) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _openMap(context),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text(
                  'عرض الموقع على الخريطة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.location_on_rounded,
                size: 18, color: Colors.grey.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'العنوان',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  Text(
                    displayAddress,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_hasMap) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: () => _openMap(context),
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text(
                'عرض الموقع على الخريطة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accent,
                side: BorderSide(color: AppColors.accent.withValues(alpha: 0.45)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
