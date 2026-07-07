import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/customer_checkout_service.dart';

extension CustomerCheckoutContext on BuildContext {
  CustomerCheckoutService get checkoutProvider => read<CustomerCheckoutService>();

  CustomerCheckoutService watchCheckoutProvider() =>
      watch<CustomerCheckoutService>();
}
