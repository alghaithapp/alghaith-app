/// حقول ملف سائق التكسي — توحيد القراءة بين التطبيق والإدارة.
class DriverProfileFields {
  const DriverProfileFields._();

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

  static String vehicle(Map<String, dynamic>? profile) =>
      profile?['vehicle']?.toString().trim() ?? '';

  static String plate(Map<String, dynamic>? profile) =>
      profile?['plate']?.toString().trim() ?? '';

  static String vehicleType(Map<String, dynamic>? profile) =>
      profile?['vehicle']?.toString().trim() ?? '';

  static String area(Map<String, dynamic>? profile) {
    final raw = profile?['area'];
    return raw?.toString().trim() ?? '';
  }

  static String governorate(Map<String, dynamic>? profile) =>
      profile?['governorate']?.toString().trim() ?? '';

  static String district(Map<String, dynamic>? profile) =>
      profile?['district']?.toString().trim() ?? '';

  static String locality(Map<String, dynamic>? profile) {
    final raw = profile?['locality'] ?? profile?['subArea'];
    return raw?.toString().trim() ?? '';
  }

  static String mukhtarName(Map<String, dynamic>? profile) =>
      profile?['mukhtarName']?.toString().trim() ?? '';

  static String profileImage(Map<String, dynamic>? profile) =>
      profile?['profileImage']?.toString().trim() ?? '';

  static String carImage(Map<String, dynamic>? profile) =>
      profile?['carImage']?.toString().trim() ?? '';

  static String idFrontImage(Map<String, dynamic>? profile) =>
      profile?['idFrontImage']?.toString().trim() ?? '';

  static String idBackImage(Map<String, dynamic>? profile) =>
      profile?['idBackImage']?.toString().trim() ?? '';

  static String residenceCardImage(Map<String, dynamic>? profile) =>
      profile?['residenceCardImage']?.toString().trim() ?? '';

  static String vehicleRegFrontImage(Map<String, dynamic>? profile) =>
      profile?['vehicleRegFrontImage']?.toString().trim() ?? '';

  static String vehicleRegBackImage(Map<String, dynamic>? profile) =>
      profile?['vehicleRegBackImage']?.toString().trim() ?? '';

  static String taxiType(Map<String, dynamic>? profile) =>
      profile?['taxiType']?.toString().trim() ?? '';

  static String taxiTypeOrDefault(Map<String, dynamic>? profile) {
    final raw = taxiType(profile);
    if (raw.isEmpty) return 'economic';
    return raw;
  }

  static String taxiTypeLabelAr(Map<String, dynamic>? profile) {
    switch (taxiTypeOrDefault(profile)) {
      case 'tuktuk':
        return 'تكتك';
      case 'wazz':
        return 'واز';
      case 'six_seater':
        return 'سيارة 6 مقعد';
      case 'starx11':
        return 'سيارة 11 راكب';
      default:
        return 'تكسي اقتصادي';
    }
  }

  static bool needsVehicleRegistration(String type) =>
      type == 'economic' || type == 'starx11';

  /// هل جميع المستندات المطلوبة مرفوعة؟
  static bool hasRequiredUploads(Map<String, dynamic>? profile) {
    final type = taxiTypeOrDefault(profile);
    final baseComplete = profileImage(profile).isNotEmpty &&
        carImage(profile).isNotEmpty &&
        idFrontImage(profile).isNotEmpty &&
        idBackImage(profile).isNotEmpty &&
        residenceCardImage(profile).isNotEmpty;
    if (!needsVehicleRegistration(type)) return baseComplete;
    return baseComplete &&
        vehicleRegFrontImage(profile).isNotEmpty &&
        vehicleRegBackImage(profile).isNotEmpty;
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
    return area(profile).isNotEmpty || name(profile).isNotEmpty;
  }

  static bool isComplete(Map<String, dynamic>? profile) {
    final type = taxiType(profile);
    final hasVehicleReg = !needsVehicleRegistration(type) ||
        (vehicleRegFrontImage(profile).isNotEmpty &&
            vehicleRegBackImage(profile).isNotEmpty);
    return name(profile).isNotEmpty &&
        phone(profile).isNotEmpty &&
        homeAddress(profile).isNotEmpty &&
        vehicleType(profile).isNotEmpty &&
        hasRequiredLocation(profile) &&
        plate(profile).isNotEmpty &&
        mukhtarName(profile).isNotEmpty &&
        (type == 'tuktuk' ||
            type == 'wazz' ||
            type == 'economic' ||
            type == 'starx11') &&
        profileImage(profile).isNotEmpty &&
        carImage(profile).isNotEmpty &&
        idFrontImage(profile).isNotEmpty &&
        idBackImage(profile).isNotEmpty &&
        residenceCardImage(profile).isNotEmpty &&
        hasVehicleReg;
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
}
