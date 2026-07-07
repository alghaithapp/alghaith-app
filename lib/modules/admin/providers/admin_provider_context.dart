import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/admin_service.dart';

extension AdminProviderContext on BuildContext {
  AdminService get adminProvider => read<AdminService>();

  AdminService watchAdminProvider() => watch<AdminService>();
}
