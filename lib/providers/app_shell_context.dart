import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'app_shell_provider.dart';

extension AppShellContext on BuildContext {
  AppShellProvider get shellProvider => read<AppShellProvider>();

  AppShellProvider watchShellProvider() => watch<AppShellProvider>();
}
