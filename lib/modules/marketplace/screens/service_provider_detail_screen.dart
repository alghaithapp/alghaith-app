import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/image_storage_service.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/internal_contact_buttons.dart';
import '../../../widgets/whatsapp_icon.dart';
import 'shopping_shared_widgets.dart';

/// صفحة تفاصيل مزوّد خدمة تواصل (صيدلية، عيادة، صالون...) بدون سلة أو منتجات.
class ServiceProviderDetailScreen extends StatelessWidget {
  final Map<String, dynamic> profile;
  final String titleAr;

  const ServiceProviderDetailScreen({
    super.key,
    required this.profile,
    required this.titleAr,
  });

  bool get _isPharmacy => titleAr == 'صيدلية';

  bool get _isLab => titleAr == 'مختبرات طبية' || titleAr.contains('مختبر');

  bool get _isPharmacyLike => _isPharmacy || _isLab;

  bool get _isDoctors =>
      titleAr == 'أطباء وعيادات' || titleAr.contains('أطباء');

  bool get _isSalon =>
      titleAr == 'صالون نسائي' ||
      titleAr == 'صالون رجالي' ||
      titleAr.contains('صالون');

  String get _storeName => MerchantProfileFields.name(profile);

  String get _phone => MerchantProfileFields.customerVisiblePhone(profile);

  String get _whatsapp => MerchantProfileFields.customerVisibleWhatsApp(profile);

  String get _hours => MerchantProfileFields.workingHoursLabel(profile);

  String get _specialty => MerchantProfileFields.specialtiesLabel(profile);

  String get _doctorName => MerchantProfileFields.doctorName(profile);

  String get _address => MerchantProfileFields.addressFromMap(profile);

  String get _workingDays => MerchantProfileFields.workingDaysLabel(profile);

  String get _workingDaysCount =>
      MerchantProfileFields.workingDaysCountLabel(profile);

  String get _clinicPhone {
    for (final key in [
      'clinic_phone',
      'clinicPhone',
      'doctor_phone',
      'doctorPhone',
    ]) {
      final value = profile[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    final info = profile['professional_info'] ?? profile['professionalInfo'];
    if (info is Map) {
      for (final key in ['clinicPhone', 'clinic_phone', 'doctorPhone', 'phone']) {
        final value = info[key]?.toString().trim() ?? '';
        if (value.isNotEmpty) return value;
      }
    }
    return '';
  }

  String get _pharmacyPhone {
    if (_clinicPhone.isNotEmpty) return _clinicPhone;
    if (_phone.isNotEmpty) return _phone;
    return MerchantProfileFields.merchantInternalContactPhone(profile);
  }

  String get _salonPhone => _pharmacyPhone;

  String get _servicesLabel {
    if (_specialty.isNotEmpty) return _specialty;
    for (final key in [
      'services',
      'services_ar',
      'service_label_ar',
      'salon_services',
    ]) {
      final value = profile[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  Future<void> _openWhatsApp() async {
    final target = _whatsapp.isNotEmpty ? _whatsapp : _phone;
    if (target.isEmpty) return;
    await AppHelpers.launchWhatsApp(target, 'مرحباً $_storeName');
  }

  @override
  Widget build(BuildContext context) {
    final description = profile['description']?.toString().trim() ?? '';
    final isOpen = MerchantProfileFields.isAcceptingCustomerCalls(profile);
    final coverRef = ImageStorageService.merchantUploadedImageRef(
      profile['cover_image_url'] ?? profile['coverImageBase64'],
    );
    final logoRef = ImageStorageService.merchantUploadedImageRef(
      profile['logo_image_url'] ??
          profile['logoImageBase64'] ??
          profile['profile_image_url'] ??
          profile['profile_image_base64'],
    );
    final typeLine = _isPharmacy
        ? 'صيدلية · صحة وجمال'
        : _isLab
            ? 'مختبر طبي · صحة وجمال'
            : _isSalon
                ? '$titleAr · صحة وجمال'
                : [
                    if (_specialty.isNotEmpty) _specialty,
                    titleAr,
                  ].join(' · ');
    final contactPhone = _phone.isNotEmpty
        ? _phone
        : MerchantProfileFields.merchantInternalContactPhone(profile);
    final canWhatsApp = _whatsapp.isNotEmpty || contactPhone.isNotEmpty;
    final coverFallbackIcon = _isPharmacy
        ? Icons.local_pharmacy_outlined
        : _isLab
            ? Icons.science_outlined
            : _isSalon
                ? Icons.content_cut_rounded
                : Icons.local_hospital_outlined;
    final logoFallbackIcon = _isPharmacy
        ? Icons.local_pharmacy
        : _isLab
            ? Icons.biotech_outlined
            : _isSalon
                ? Icons.spa_outlined
                : Icons.person_outline;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: SizedBox(
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 52),
                        child: Text(
                          titleAr,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const Row(
                        children: [
                          ShopBackButton(onPrimary: true),
                          Spacer(),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFE8EEF0)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x10000000),
                        blurRadius: 14,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(22),
                            ),
                            child: SizedBox(
                              height: 168,
                              width: double.infinity,
                              child: coverRef != null && coverRef.isNotEmpty
                                  ? AppImage(
                                      imageData: coverRef,
                                      fit: BoxFit.cover,
                                    )
                                  : ColoredBox(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.12),
                                      child: Center(
                                        child: Icon(
                                          coverFallbackIcon,
                                          size: 48,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          Positioned(
                            bottom: -36,
                            right: 16,
                            child: Container(
                              width: 84,
                              height: 84,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        Colors.black.withValues(alpha: 0.12),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(15),
                                child: logoRef != null && logoRef.isNotEmpty
                                    ? AppImage(
                                        imageData: logoRef,
                                        width: 84,
                                        height: 84,
                                        fit: BoxFit.cover,
                                      )
                                    : ColoredBox(
                                        color: AppColors.primary
                                            .withValues(alpha: 0.1),
                                        child: Icon(
                                          logoFallbackIcon,
                                          color: AppColors.primary,
                                          size: 36,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 44),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _storeName,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w900,
                                fontSize: 20,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (typeLine.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                typeLine,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF7A8A8D),
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isOpen
                                    ? AppColors.primary
                                    : const Color(0xFF6B7280),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                isOpen ? 'مفتوح الآن' : 'مغلق',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (description.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              Text(
                                description,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13.5,
                                  height: 1.55,
                                  color: Color(0xFF374151),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            if (_isPharmacyLike) ...[
                              if (_isPharmacy && _doctorName.isNotEmpty)
                                _infoTile(
                                  Icons.person_outline,
                                  'الصيدلاني',
                                  _doctorName,
                                ),
                              _infoTile(
                                Icons.access_time_rounded,
                                'الدوام',
                                _hours,
                              ),
                              if (_address.trim().isNotEmpty)
                                _infoTile(
                                  Icons.location_on_outlined,
                                  'الموقع',
                                  _address,
                                ),
                              if (_pharmacyPhone.isNotEmpty)
                                _infoTile(
                                  Icons.phone_outlined,
                                  _isLab ? 'هاتف المختبر' : 'هاتف الصيدلية',
                                  _pharmacyPhone,
                                ),
                            ] else if (_isSalon) ...[
                              if (_servicesLabel.isNotEmpty)
                                _infoTile(
                                  Icons.spa_outlined,
                                  'الخدمات',
                                  _servicesLabel,
                                ),
                              _infoTile(
                                Icons.access_time_rounded,
                                'الدوام',
                                _hours,
                              ),
                              if (_address.trim().isNotEmpty)
                                _infoTile(
                                  Icons.location_on_outlined,
                                  'الموقع',
                                  _address,
                                ),
                              if (_salonPhone.isNotEmpty)
                                _infoTile(
                                  Icons.phone_outlined,
                                  'هاتف الصالون',
                                  _salonPhone,
                                ),
                            ] else ...[
                              if (_isDoctors &&
                                  _doctorName.isNotEmpty &&
                                  _doctorName != _storeName)
                                _infoTile(
                                  Icons.medical_services_outlined,
                                  'الطبيب',
                                  _doctorName,
                                ),
                              if (_specialty.isNotEmpty)
                                _infoTile(
                                  Icons.medical_information_outlined,
                                  'التخصص',
                                  _specialty,
                                ),
                              if (_isDoctors && _clinicPhone.isNotEmpty)
                                _infoTile(
                                  Icons.phone_outlined,
                                  'هاتف العيادة',
                                  _clinicPhone,
                                ),
                              if (_isDoctors && _workingDays.isNotEmpty)
                                _infoTile(
                                  Icons.calendar_month_outlined,
                                  _workingDaysCount.isEmpty
                                      ? 'أيام الدوام'
                                      : 'أيام الدوام ($_workingDaysCount)',
                                  _workingDays,
                                ),
                              _infoTile(
                                Icons.access_time_rounded,
                                'الدوام',
                                _hours,
                              ),
                              if (_address.trim().isNotEmpty)
                                _infoTile(
                                  Icons.location_on_outlined,
                                  'الموقع',
                                  _address,
                                ),
                            ],
                            // لا خريطة في موكابات بروفايل الصحة/الجمال
                            const SizedBox(height: 14),
                            if (canWhatsApp) ...[
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: _openWhatsApp,
                                  icon: const WhatsAppIcon(size: 18),
                                  label: const Text(
                                    'واتساب',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF25D366),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 13,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (contactPhone.isNotEmpty)
                              InternalContactButtons.store(
                                merchantPhone: contactPhone,
                                storeName: _storeName,
                                merchantProfile: profile,
                                chatLabel: 'مراسلة',
                                callLabel: 'اتصال',
                                filledPair: true,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E8),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: Colors.amber.shade800,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isPharmacy
                              ? 'التطبيق وسيط للتواصل فقط — الاستفسار عن الأدوية والتوصيل مباشرة مع الصيدلية عبر المراسلة أو واتساب.'
                              : _isLab
                                  ? 'التطبيق وسيط للتواصل فقط — الاستفسار عن التحاليل والمواعيد مباشرة مع المختبر عبر المراسلة أو واتساب.'
                                  : _isSalon
                                      ? 'التطبيق وسيط للتواصل فقط — الحجز والتفاصيل مباشرة مع الصالون عبر المراسلة أو واتساب.'
                                      : 'التطبيق وسيط للتواصل فقط — الاتفاق يتم مباشرة مع $titleAr عبر المراسلة أو واتساب.',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            height: 1.45,
                            color: Color(0xFF8A5A00),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoTile(IconData icon, String label, String value) {
    if (value.trim().isEmpty || value == 'غير محدد') {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFFE8EEF0)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF7A8A8D),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      height: 1.35,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
