import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/customer_service.dart';

/// Convenience accessors for the registered [CustomerService] provider.
extension CustomerProviderContext on BuildContext {
  CustomerService get customerProvider => read<CustomerService>();

  CustomerService watchCustomerProvider() => watch<CustomerService>();
}
