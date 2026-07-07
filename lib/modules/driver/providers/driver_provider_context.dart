import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/driver_service.dart';

extension DriverProviderContext on BuildContext {
  DriverService get driverProvider => read<DriverService>();

  DriverService watchDriverProvider() => watch<DriverService>();
}
