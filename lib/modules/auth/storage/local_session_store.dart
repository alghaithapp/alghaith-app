import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/phone_utils.dart';
import '../../../data/models/account_snapshot.dart';

class StoredSession {
  const StoredSession({required this.phone, this.token, this.role});

  final String phone;
  final String? token;

  /// آخر دور نشط اختاره المستخدم (customer/driver/delivery/merchant...).
  final String? role;
}

/// تخزين الجلسة والنسخة المحلية — بدون منطق أعمال.
class LocalSessionStore {
  LocalSessionStore._();

  static final LocalSessionStore instance = LocalSessionStore._();

  static const _phoneKey = 'auth_phone';
  static const _tokenKey = 'auth_session_token';
  static const _roleKey = 'auth_active_role';

  Future<StoredSession?> readSession() async {
    final prefs = await SharedPreferences.getInstance();
    final phone = prefs.getString(_phoneKey);
    if (phone == null || phone.trim().isEmpty) return null;
    final token = prefs.getString(_tokenKey);
    final role = prefs.getString(_roleKey);
    return StoredSession(
      phone: PhoneUtils.normalize(phone),
      token: token?.trim().isEmpty == true ? null : token?.trim(),
      role: role?.trim().isEmpty == true ? null : role?.trim(),
    );
  }

  Future<void> writeSession({
    required String phone,
    String? token,
    String? role,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_phoneKey, PhoneUtils.normalize(phone));
    final normalizedToken = token?.trim();
    if (normalizedToken != null && normalizedToken.isNotEmpty) {
      await prefs.setString(_tokenKey, normalizedToken);
    } else {
      await prefs.remove(_tokenKey);
    }
    final normalizedRole = role?.trim();
    if (normalizedRole != null && normalizedRole.isNotEmpty) {
      await prefs.setString(_roleKey, normalizedRole);
    }
  }

  Future<void> writeActiveRole(String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_roleKey, role.trim());
  }

  Future<void> clearSession({String? phone}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_phoneKey);
    await prefs.remove(_tokenKey);
    await prefs.remove(_roleKey);
  }

  /// يمسح النسخة المحلية لبيانات الحساب بشكل دائم.
  /// يُستدعى فقط عند حذف الحساب نهائياً.
  Future<void> clearSnapshot(String phone) async {
    if (phone.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_snapshotKey(phone));
  }

  Future<AccountSnapshot?> readSnapshot(String phone) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_snapshotKey(phone));
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return AccountSnapshot.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> writeSnapshot(String phone, AccountSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _snapshotKey(phone),
      jsonEncode(snapshot.toJson()),
    );
  }

  String _snapshotKey(String phone) {
    final digits = PhoneUtils.normalize(phone).replaceAll(RegExp(r'\D'), '');
    return 'account_snapshot_v2_$digits';
  }
}
