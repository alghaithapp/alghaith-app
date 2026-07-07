import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';

/// Convenience accessors for the registered [AuthService] provider.
extension AuthProviderContext on BuildContext {
  AuthService get authProvider => read<AuthService>();

  AuthService watchAuthProvider() => watch<AuthService>();
}
