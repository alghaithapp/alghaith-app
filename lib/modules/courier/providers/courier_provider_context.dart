import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/delivery_service.dart';

extension CourierProviderContext on BuildContext {
  DeliveryService get courierProvider => read<DeliveryService>();

  DeliveryService watchCourierProvider() => watch<DeliveryService>();
}
