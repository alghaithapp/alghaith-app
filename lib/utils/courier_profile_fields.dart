/// حقول ملف مندوب التوصيل — توحيد القراءة بين التطبيق والإدارة.
class CourierProfileFields {
  const CourierProfileFields._();

  static String name(Map<String, dynamic>? profile) =>
      profile?['name']?.toString().trim() ?? '';

  static String phone(Map<String, dynamic>? profile) =>
      profile?['phone']?.toString().trim() ?? '';

  static String homeAddress(Map<String, dynamic>? profile) {
    final raw = profile?['homeAddress'] ??
        profile?['address'] ??
        profile?['area'];
    return raw?.toString().trim() ?? '';
  }

  static String vehicleImage(Map<String, dynamic>? profile) {
    final raw = profile?['vehicleImage'] ?? profile?['bikeImage'];
    return raw?.toString().trim() ?? '';
  }

  static String profileImage(Map<String, dynamic>? profile) {
    final raw = profile?['profileImage'] ?? profile?['avatar'];
    return raw?.toString().trim() ?? '';
  }

  static String residenceCardImage(Map<String, dynamic>? profile) =>
      profile?['residenceCardImage']?.toString().trim() ?? '';

  static String idFrontImage(Map<String, dynamic>? profile) =>
      profile?['idFrontImage']?.toString().trim() ?? '';

  static String idBackImage(Map<String, dynamic>? profile) =>
      profile?['idBackImage']?.toString().trim() ?? '';

  static String mukhtarName(Map<String, dynamic>? profile) =>
      profile?['mukhtarName']?.toString().trim() ?? '';

  static String governorate(Map<String, dynamic>? profile) =>
      profile?['governorate']?.toString().trim() ?? '';

  static String district(Map<String, dynamic>? profile) =>
      profile?['district']?.toString().trim() ?? '';

  static String locality(Map<String, dynamic>? profile) {
    final raw = profile?['locality'] ?? profile?['subArea'];
    return raw?.toString().trim() ?? '';
  }

  static String area(Map<String, dynamic>? profile) {
    final raw = profile?['area'];
    return raw?.toString().trim() ?? '';
  }

  static bool isTripleName(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
    return parts.length >= 3;
  }

  static bool hasRequiredLocation(Map<String, dynamic>? profile) {
    if (governorate(profile).isNotEmpty &&
        district(profile).isNotEmpty &&
        locality(profile).isNotEmpty) {
      return true;
    }
    // حساب قديم قبل إلزام المنطقة — يُعتبر ضمن الصويرة افتراضياً
    return homeAddress(profile).isNotEmpty || name(profile).isNotEmpty;
  }

  static bool isComplete(Map<String, dynamic>? profile) {
    return name(profile).isNotEmpty &&
        phone(profile).isNotEmpty &&
        homeAddress(profile).isNotEmpty &&
        hasRequiredLocation(profile) &&
        vehicleImage(profile).isNotEmpty &&
        profileImage(profile).isNotEmpty &&
        residenceCardImage(profile).isNotEmpty &&
        idFrontImage(profile).isNotEmpty &&
        idBackImage(profile).isNotEmpty &&
        mukhtarName(profile).isNotEmpty;
  }

  static bool isApproved(Map<String, dynamic>? profile) =>
      profile?['isApproved'] == true;

  static String approvalStatus(Map<String, dynamic>? profile) {
    if (isApproved(profile)) return 'approved';
    final status = profile?['approvalStatus']?.toString().trim();
    if (status == 'rejected') return 'rejected';
    return 'pending';
  }

  static bool isRejected(Map<String, dynamic>? profile) =>
      approvalStatus(profile) == 'rejected';

  static String rejectionMessage(Map<String, dynamic>? profile) =>
      profile?['rejectionMessageAr']?.toString().trim() ?? '';

  static bool hasRequiredUploads(Map<String, dynamic>? profile) {
    return profileImage(profile).isNotEmpty &&
        vehicleImage(profile).isNotEmpty &&
        idFrontImage(profile).isNotEmpty &&
        idBackImage(profile).isNotEmpty;
  }
}
