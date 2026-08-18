/// Auth — phone OTP login, session, guest access.
library auth_module;

export 'services/auth_service.dart';
export 'providers/auth_provider_context.dart';
export 'services/phone_auth_api.dart';
export 'storage/local_session_store.dart';
export 'storage/guest_login_nudge_store.dart';
export 'widgets/guest_login_nudge_bar.dart';
export 'screens/phone_login_screen.dart';
export 'screens/customer_setup_screen.dart';
export 'screens/guest_account_view.dart';
