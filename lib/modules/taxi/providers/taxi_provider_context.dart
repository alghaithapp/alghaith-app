import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/taxi_provider.dart';

/// Convenience accessors for the registered [TaxiProvider].
extension TaxiProviderContext on BuildContext {
  TaxiProvider get taxiProvider => read<TaxiProvider>();

  TaxiProvider watchTaxiProvider() => watch<TaxiProvider>();
}
