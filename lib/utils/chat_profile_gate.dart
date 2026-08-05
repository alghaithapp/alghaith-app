import '../modules/auth/services/auth_service.dart';
import '../modules/courier/services/delivery_service.dart';
import '../modules/driver/services/driver_service.dart';
import '../modules/marketplace/services/customer_service.dart';
import '../modules/merchant/services/merchant_service.dart';
import 'driver_profile_fields.dart';

/// شروط إرسال رسائل المحادثة الداخلية: اسم ظاهر + رقم هاتف.
class ChatProfileGate {
  ChatProfileGate._();

  static const placeholderNames = {
    '',
    'مستخدم',
    'زبون',
    'عميل',
    'تاجر',
    'مندوب التوصيل',
    'كابتن الغيث',
    'سائق',
    'سائق الغيث',
  };

  static String? blockingReason({
    required AuthService auth,
    required CustomerService customer,
    required MerchantService merchant,
    required DeliveryService courier,
    required DriverService driver,
  }) {
    if (auth.isGuestMode || !auth.hasPhoneSession) {
      return 'سجّل دخولك وأكمل ملفك الشخصي قبل إرسال الرسائل.';
    }

    final phone = (auth.authPhone ?? customer.customerPhone).trim();
    if (phone.isEmpty) {
      return 'أضف رقم هاتفك في الملف الشخصي قبل إرسال الرسائل.';
    }

    final role = auth.userRole;
    final name = _displayName(
      role: role,
      customer: customer,
      merchant: merchant,
      courier: courier,
      driver: driver,
    );
    if (!_isRealName(name)) {
      return 'أكمل اسمك في الملف الشخصي حتى يظهر للمستقبل، ثم أعد المحاولة.';
    }
    return null;
  }

  static String _displayName({
    required String? role,
    required CustomerService customer,
    required MerchantService merchant,
    required DeliveryService courier,
    required DriverService driver,
  }) {
    if (role == 'merchant') {
      return merchant.merchantStoreName.trim();
    }
    if (role == 'delivery') {
      final name = courier.deliveryCourierName.trim();
      if (name == 'مندوب التوصيل') return '';
      return name;
    }
    if (role == 'driver') {
      final name = DriverProfileFields.name(driver.driverProfile);
      return name;
    }
    return customer.customerName.trim();
  }

  static bool _isRealName(String name) {
    final cleaned = name.trim();
    if (cleaned.length < 2) return false;
    final lower = cleaned.toLowerCase();
    if (placeholderNames.contains(cleaned) || placeholderNames.contains(lower)) {
      return false;
    }
    return true;
  }
}
