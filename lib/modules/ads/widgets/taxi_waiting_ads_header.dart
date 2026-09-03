import 'package:flutter/material.dart';

/// شريط إعلانات أعلى شاشة البحث عن سائق — معطّل.
class TaxiWaitingAdsHeader extends StatelessWidget {
  const TaxiWaitingAdsHeader({
    super.key,
    this.enabled = true,
  });

  final bool enabled;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
