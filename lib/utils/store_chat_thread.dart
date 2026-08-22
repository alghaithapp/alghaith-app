import 'merchant_service_labels.dart';

/// معرّف محادثة المتجر مع القسم: `phone` أو `phone|serviceId` أو `phone|serviceId|sub`.
class StoreChatThread {
  StoreChatThread._();

  static String buildId(
    String merchantPhone, {
    String? serviceId,
    String? serviceSubCategory,
    Map<String, dynamic>? merchantProfile,
  }) {
    final phone = merchantPhone.trim();
    if (phone.isEmpty) return phone;

    var service = (serviceId ?? '').trim();
    var sub = (serviceSubCategory ?? '').trim();
    if (service.isEmpty && merchantProfile != null) {
      service = _serviceIdFromProfile(merchantProfile);
      if (sub.isEmpty) {
        sub = (merchantProfile['serviceSubCategory'] ??
                merchantProfile['service_sub_category'] ??
                '')
            .toString()
            .trim();
      }
    }
    if (service.isEmpty) return phone;

    final buffer = StringBuffer('$phone|$service');
    if (sub.isNotEmpty) {
      buffer.write('|${Uri.encodeComponent(sub)}');
    }
    return buffer.toString();
  }

  static String merchantPhoneOf(String threadId) {
    final raw = threadId.trim();
    if (raw.isEmpty) return raw;
    final pipe = raw.indexOf('|');
    return pipe < 0 ? raw : raw.substring(0, pipe);
  }

  static String? serviceIdOf(String threadId) {
    final parts = threadId.trim().split('|');
    if (parts.length < 2) return null;
    final id = parts[1].trim();
    return id.isEmpty ? null : id;
  }

  static String? serviceSubCategoryOf(String threadId) {
    final parts = threadId.trim().split('|');
    if (parts.length < 3) return null;
    try {
      final sub = Uri.decodeComponent(parts.sublist(2).join('|')).trim();
      return sub.isEmpty ? null : sub;
    } catch (_) {
      final sub = parts.sublist(2).join('|').trim();
      return sub.isEmpty ? null : sub;
    }
  }

  /// يظهر للتاجر: من أي قسم جاء الزبون.
  static String contextLabelAr(String threadId) {
    final serviceId = serviceIdOf(threadId);
    if (serviceId == null || serviceId.isEmpty) return 'محادثة متجر';
    final sub = serviceSubCategoryOf(threadId);
    if (merchantIsPharmacySubCategory(sub) || serviceId == 'pharmacy') {
      return 'من قسم الصيدليات';
    }
    if (merchantIsDoctorSubCategory(sub)) {
      return 'من قسم الأطباء والعيادات';
    }
    if (merchantIsSalonSubCategory(sub)) {
      return 'من قسم الصالونات';
    }
    switch (normalizeMerchantServiceId(serviceId)) {
      case 'restaurant':
        return 'من قسم المطاعم';
      case 'product':
        return 'من قسم المتاجر';
      case 'beauty':
        return 'من قسم الصحة والجمال';
      case 'professionals':
        return 'من قسم المهنيين';
      case 'cars':
        return 'من قسم السيارات';
      case 'cars_request':
        return 'من قسم طلب السيارات';
      case 'real_estate':
        return 'من قسم العقارات';
      case 'tourism':
        return 'من قسم السياحة';
      case 'offers':
        return 'من قسم العروض';
      case 'used':
        return 'من قسم المستعمل';
      default:
        return 'من قسم ${merchantServiceLabels(serviceId).storeLabelAr}';
    }
  }

  static String _serviceIdFromProfile(Map<String, dynamic> profile) {
    var serviceId = profile['primary_service_id']?.toString().trim() ?? '';
    if (serviceId.isEmpty) {
      final ids = profile['service_ids'];
      if (ids is List && ids.isNotEmpty) {
        serviceId = ids.first.toString();
      }
    }
    if (serviceId.isEmpty) {
      serviceId = profile['category']?.toString().trim() ?? '';
    }
    return serviceId;
  }
}
