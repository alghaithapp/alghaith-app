import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/merchant_service.dart';

/// Convenience accessors for the registered [MerchantService] provider.
extension MerchantProviderContext on BuildContext {
  MerchantService get merchantProvider => read<MerchantService>();

  MerchantService watchMerchantProvider() => watch<MerchantService>();
}
