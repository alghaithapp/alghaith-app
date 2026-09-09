import 'package:flutter/material.dart';

import '../../../core/theme/taxi_design_system.dart';

/// زر طيّ لوحة الطلب لإظهار الخريطة كاملة.
class TaxiCollapsePanelButton extends StatelessWidget {
  const TaxiCollapsePanelButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: TaxiD.primary.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: TaxiD.primary.withValues(alpha: 0.18),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.keyboard_arrow_down_rounded,
                  color: TaxiD.primary, size: 20),
              SizedBox(width: 4),
              Text(
                'إخفاء اللوحة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: TaxiD.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شريط عائم عند طيّ اللوحة — يظهر الخريطة كاملة مع ملخص الرحلة.
class TaxiCollapsedTripBar extends StatelessWidget {
  const TaxiCollapsedTripBar({
    super.key,
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.fareLabel,
    required this.onExpand,
  });

  final String pickupAddress;
  final String dropoffAddress;
  final String fareLabel;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onExpand,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: TaxiD.surfaceCard(radius: 20),
          child: Row(
            children: [
              const Icon(Icons.keyboard_arrow_up_rounded,
                  color: TaxiD.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'عرض تفاصيل الرحلة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: TaxiD.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pickupAddress.trim().isNotEmpty
                          ? (dropoffAddress.trim().isNotEmpty &&
                                  dropoffAddress.trim() != 'رحلة مفتوحة'
                              ? '$pickupAddress ← $dropoffAddress'
                              : pickupAddress)
                          : 'رحلة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                fareLabel,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: TaxiD.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
