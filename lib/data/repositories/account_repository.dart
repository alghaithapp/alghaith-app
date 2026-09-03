import '../../core/config/app_config.dart';
import '../../modules/auth/storage/local_session_store.dart';
import '../models/account_snapshot.dart';
import 'database_repository.dart';

/// تنسيق الجلسة والاستعادة من السحابة والتخزين المحلي.
class AccountRepository {
  AccountRepository._();

  static final AccountRepository instance = AccountRepository._();

  final _db = DatabaseRepository.instance;
  final _local = LocalSessionStore.instance;

  bool get isBackendReady => AppConfig.isBackendConfigured;

  Future<StoredSession?> readStoredSession() => _local.readSession();

  Future<void> persistSession({
    required String phone,
    String? token,
    String? role,
  }) =>
      _local.writeSession(phone: phone, token: token, role: role);

  Future<void> persistActiveRole(String role) =>
      _local.writeActiveRole(role);

  Future<void> clearSession({String? phone}) => _local.clearSession(phone: phone);

  /// يمسح بيانات الحساب المحلية نهائياً — يُستدعى فقط عند حذف الحساب.
  Future<void> clearSnapshot(String phone) => _local.clearSnapshot(phone);

  Future<AccountSnapshot?> readLocalSnapshot(String phone) =>
      _local.readSnapshot(phone);

  Future<void> writeLocalSnapshot(String phone, AccountSnapshot snapshot) =>
      _local.writeSnapshot(phone, snapshot);

  Future<RemoteAccountBundle> fetchRemoteAccount(
    String phone, {
    bool includeMerchant = true,
    bool includeDriver = true,
    bool includeCourier = true,
    bool includeMerchantProducts = true,
  }) =>
      _db.loadAccountBundle(
        phone,
        includeMerchant: includeMerchant,
        includeDriver: includeDriver,
        includeCourier: includeCourier,
        includeMerchantProducts: includeMerchantProducts,
      );
}
