import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/location_picker_screen.dart';
import '../../merchant/widgets/doctor_working_hours_picker.dart';
import '../../merchant/widgets/merchant_working_hours_picker.dart';
import '../beauty_publish_flow.dart';

/// نموذج نشر/تعديل نشاط صحة وجمال من حساب الزبون.
class CustomerBeautyFormScreen extends StatefulWidget {
  final String serviceSubCategory;
  final Map<String, dynamic>? existing;

  const CustomerBeautyFormScreen({
    super.key,
    required this.serviceSubCategory,
    this.existing,
  });

  @override
  State<CustomerBeautyFormScreen> createState() =>
      _CustomerBeautyFormScreenState();
}

class _CustomerBeautyFormScreenState extends State<CustomerBeautyFormScreen> {
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);
  static const Color _soft = Color(0xFFF7F9FA);

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _addressController = TextEditingController();
  final _openTimeController = TextEditingController();
  final _closeTimeController = TextEditingController();
  final List<String> _selectedDoctorSpecialties = [];
  final List<String> _selectedWorkingDays = [];

  String? _coverImageUrl;
  String? _logoImageUrl;
  double? _latitude;
  double? _longitude;
  bool _saving = false;
  /// `doctor` | `clinic` — فقط لقسم أطباء وعيادات.
  String? _listingKind;
  DoctorShiftHours _doctorShifts = DoctorShiftHours.defaults;

  String get _sub => widget.serviceSubCategory.trim();
  bool get _isDoctor => _sub == 'أطباء وعيادات';
  bool get _isPharmacy => _sub == 'صيدلية';
  bool get _isLab => _sub == 'مختبرات طبية';
  bool get _isEdit => widget.existing != null;
  bool get _isDoctorPerson => _isDoctor && _listingKind == 'doctor';
  bool get _isClinic => _isDoctor && _listingKind == 'clinic';
  String get _entity =>
      BeautyPublishFlow.entityLabel(_sub, listingKind: _listingKind);

  static const Color _labAccent = Color(0xFF0284C7);
  static const Color _labAccentDeep = Color(0xFF0369A1);

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _nameController.text =
          existing['store_name']?.toString() ??
          existing['storeName']?.toString() ??
          '';
      _descController.text = existing['description']?.toString() ?? '';
      _whatsappController.text = PhoneUtils.toLocalDisplay(
        existing['whatsapp']?.toString() ?? '',
      );
      _addressController.text = existing['address']?.toString() ?? '';
      _openTimeController.text = MerchantProfileFields.formatTimeDisplay(
        existing['open_time']?.toString() ??
            existing['openTime']?.toString() ??
            '',
      );
      _closeTimeController.text = MerchantProfileFields.formatTimeDisplay(
        existing['close_time']?.toString() ??
            existing['closeTime']?.toString() ??
            '',
      );
      _latitude = double.tryParse(existing['latitude']?.toString() ?? '');
      _longitude = double.tryParse(existing['longitude']?.toString() ?? '');
      final cover = (existing['cover_image_url']?.toString() ??
              existing['coverImageUrl']?.toString() ??
              '')
          .trim();
      if (cover.isNotEmpty) _coverImageUrl = cover;
      final logo = (existing['logo_image_url']?.toString() ??
              existing['logoImageUrl']?.toString() ??
              '')
          .trim();
      if (logo.isNotEmpty) _logoImageUrl = logo;

      final specs = existing['specialties'];
      if (specs is List) {
        _selectedDoctorSpecialties
          ..clear()
          ..addAll(specs.map((e) => e.toString().trim()).where((e) => e.isNotEmpty));
      }
      final days = existing['workingDays'] ?? existing['working_days'];
      if (days is List) {
        _selectedWorkingDays
          ..clear()
          ..addAll(days.map((e) => e.toString().trim()).where((e) => e.isNotEmpty));
      }
      final info = existing['professional_info'] ?? existing['professionalInfo'];
      if (info is Map) {
        final infoSpecs = info['specialties'];
        if (_selectedDoctorSpecialties.isEmpty && infoSpecs is List) {
          _selectedDoctorSpecialties.addAll(
            infoSpecs.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
          );
        }
        final infoDays = info['workingDays'] ?? info['working_days'];
        if (_selectedWorkingDays.isEmpty && infoDays is List) {
          _selectedWorkingDays.addAll(
            infoDays.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
          );
        }
      }
      if (_isDoctor) {
        final kindRaw = (existing['listingKind'] ??
                existing['listing_kind'] ??
                (info is Map
                    ? (info['listingKind'] ?? info['listing_kind'])
                    : null) ??
                '')
            .toString()
            .trim()
            .toLowerCase();
        if (kindRaw == 'doctor' || kindRaw == 'clinic') {
          _listingKind = kindRaw;
        }
        _doctorShifts = DoctorShiftHours.fromMap(
          Map<String, dynamic>.from(existing),
        );
      }
    } else {
      if (!_isDoctor) {
        _openTimeController.text = '08:00';
        _closeTimeController.text = _isLab ? '20:00' : '22:00';
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final phone = context.authProvider.authPhone;
        if (phone != null && phone.trim().isNotEmpty) {
          _whatsappController.text = PhoneUtils.toLocalDisplay(phone);
        }
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _whatsappController.dispose();
    _addressController.dispose();
    _openTimeController.dispose();
    _closeTimeController.dispose();
    super.dispose();
  }

  Future<void> _pickCoverImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) setState(() => _coverImageUrl = url);
  }

  Future<void> _pickLogoImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) setState(() => _logoImageUrl = url);
  }

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeCoverImage() => setState(() => _coverImageUrl = null);

  void _removeLogoImage() => setState(() => _logoImageUrl = null);

  Future<void> _pickLocation() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'موقع $_entity',
          initialLatitude: _latitude,
          initialLongitude: _longitude,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _latitude = picked.latitude;
      _longitude = picked.longitude;
      if (_addressController.text.trim().isEmpty) {
        _addressController.text = picked.address;
      }
    });
  }

  Future<void> _pickOpenCloseTime({required bool isOpen}) async {
    final controller = isOpen ? _openTimeController : _closeTimeController;
    final fallback = isOpen
        ? const TimeOfDay(hour: 8, minute: 0)
        : const TimeOfDay(hour: 22, minute: 0);
    final current =
        MerchantProfileFields.toTimeOfDay(controller.text) ?? fallback;
    final picked = await MerchantWorkingHoursPicker.showArabicTimePickerSheet(
      context,
      initial: current,
      title: isOpen ? 'وقت الفتح' : 'وقت الإغلاق',
      periodHint: isOpen ? 'صباحاً / مساءً' : 'صباحاً / مساءً',
    );
    if (picked == null || !mounted) return;
    setState(() {
      controller.text = MerchantProfileFields.storageFromTimeOfDay(picked);
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isDoctor &&
        (_listingKind != 'doctor' && _listingKind != 'clinic')) {
      _showError('اختر نوع التسجيل: طبيب أو عيادة.');
      return;
    }
    if (!_isDoctor) {
      final open = MerchantProfileFields.formatTimeDisplay(
        _openTimeController.text,
      );
      final close = MerchantProfileFields.formatTimeDisplay(
        _closeTimeController.text,
      );
      if (open.isEmpty || close.isEmpty) {
        _showError('حدّد وقت فتح وإغلاق $_entity.');
        return;
      }
    }
    if (_coverImageUrl == null || _coverImageUrl!.trim().isEmpty) {
      _showError(
        _isDoctorPerson
            ? 'أضف صورة شخصية أو صورة واجهة العيادة.'
            : _isPharmacy
                ? 'أضف صورة واجهة الصيدلية.'
                : _isLab
                    ? 'أضف صورة واجهة المختبر.'
                    : 'أضف صورة واجهة $_entity.',
      );
      return;
    }
    if (_logoImageUrl == null || _logoImageUrl!.trim().isEmpty) {
      _showError(
        _isDoctorPerson
            ? 'أضف شعاراً أو صورة للطبيب.'
            : _isPharmacy
                ? 'أضف شعار الصيدلية.'
                : _isLab
                    ? 'أضف شعار المختبر.'
                    : 'أضف شعار $_entity.',
      );
      return;
    }
    if (_latitude == null || _longitude == null) {
      _showError('حدّد الموقع على الخريطة.');
      return;
    }
    if (_isDoctor && _selectedDoctorSpecialties.isEmpty) {
      _showError('اختر تخصصاً طبياً واحداً على الأقل.');
      return;
    }
    if (_isDoctor &&
        !_doctorShifts.morningEnabled &&
        !_doctorShifts.eveningEnabled) {
      _showError(
        _isClinic
            ? 'فعّل فترة دوام واحدة على الأقل للعيادة.'
            : 'فعّل فترة دوام واحدة على الأقل.',
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final shiftPayload = _isDoctor ? _doctorShifts.toPayload() : null;
      final payload = <String, dynamic>{
        'name': _nameController.text.trim(),
        'store_name': _nameController.text.trim(),
        'description': _descController.text.trim(),
        'whatsapp': PhoneUtils.normalize(_whatsappController.text.trim()),
        'clinicPhone': PhoneUtils.normalize(_whatsappController.text.trim()),
        'address': _addressController.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'openTime': _isDoctor
            ? (shiftPayload?['openTime'] ?? '')
            : _openTimeController.text.trim(),
        'closeTime': _isDoctor
            ? (shiftPayload?['closeTime'] ?? '')
            : _closeTimeController.text.trim(),
        'coverImageBase64': _coverImageUrl,
        'logoImageBase64': _logoImageUrl,
        'service_sub_category': _sub,
        'serviceSubCategory': _sub,
        if (_isDoctor) ...{
          'listingKind': _listingKind,
          'listing_kind': _listingKind,
          'specialties': List<String>.from(_selectedDoctorSpecialties),
          'workingDays': List<String>.from(_selectedWorkingDays),
          ...?shiftPayload,
        },
      };
      await SupabaseService.saveCustomerBeauty(payload);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isDoctorPerson
                ? 'تم إرسال بيانات الطبيب. ستظهر بعد موافقة الإدارة.'
                : _isClinic
                    ? 'تم إرسال بيانات العيادة. ستظهر بعد موافقة الإدارة.'
                    : 'تم إرسال $_entity. ستظهر في القسم بعد موافقة الإدارة.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _showError(
        e.toString().replaceFirst('Exception: ', '').trim().isEmpty
            ? 'تعذّر الحفظ. حاول مرة أخرى.'
            : e.toString().replaceFirst('Exception: ', '').trim(),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontFamily: 'Cairo')),
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontFamily: 'Cairo', color: _muted, fontSize: 13),
      filled: true,
      fillColor: _soft,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _line, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _line, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }

  Widget _labeledField({
    required String label,
    required Widget child,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _muted,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  String get _footerHint {
    if (_isDoctorPerson) return 'سيظهر الطبيب للزبائن بعد موافقة الإدارة';
    if (_isClinic) return 'ستظهر العيادة للزبائن بعد موافقة الإدارة';
    if (_isDoctor) return 'اختر نوع التسجيل ثم أكمل البيانات قبل الإرسال';
    if (_isPharmacy) return 'ستظهر الصيدلية للزبائن بعد موافقة الإدارة';
    if (_isLab) return 'سيظهر المختبر للزبائن بعد موافقة الإدارة';
    return 'ستظهر $_entity للزبائن بعد موافقة الإدارة';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final accent = _isLab ? _labAccent : const Color(0xFF68C828);
    final nameLabel = _isDoctorPerson
        ? 'اسم الطبيب'
        : _isClinic
            ? 'اسم العيادة'
            : _isDoctor
                ? 'اسم الطبيب أو العيادة'
                : _isPharmacy
                    ? 'اسم الصيدلية'
                    : _isLab
                        ? 'اسم المختبر'
                        : 'اسم $_entity';
    final descLabel = _isDoctorPerson
        ? 'نبذة عن الطبيب (اختياري)'
        : _isClinic
            ? 'وصف العيادة (اختياري)'
            : 'وصف مختصر (اختياري)';
    final phoneLabel = _isClinic
        ? 'واتساب / هاتف العيادة'
        : _isDoctorPerson
            ? 'واتساب / هاتف الطبيب'
            : (_isPharmacy || _isLab)
                ? 'واتساب / هاتف'
                : 'واتساب / هاتف التواصل';
    final addressLabel = _isClinic ? 'عنوان العيادة' : 'العنوان';
    final introText = _isDoctorPerson
        ? 'أدخل بياناتك كطبيب وسيتم مراجعتها من الإدارة قبل الظهور للزبائن.'
        : _isClinic
            ? 'أدخل بيانات العيادة وسيتم مراجعتها من الإدارة قبل الظهور للزبائن.'
            : _isDoctor
                ? 'اختر أولاً نوع التسجيل (طبيب أو عيادة)، ثم أكمل البيانات للمراجعة من الإدارة.'
                : _isPharmacy
                    ? 'بيانات الصيدلية تُراجع من الإدارة قبل الظهور للزبائن في قسم الصيدليات.'
                    : _isLab
                        ? 'بيانات المختبر تُراجع من الإدارة قبل الظهور للزبائن في قسم المختبرات الطبية.'
                        : 'أدخل بيانات $_entity وسيتم مراجعتها من الإدارة قبل الظهور للزبائن.';
    final coverLabel = _isDoctorPerson
        ? 'أضف صورة شخصية أو واجهة العيادة'
        : _isPharmacy
            ? 'واجهة الصيدلية'
            : _isLab
                ? 'واجهة المختبر'
                : 'أضف صورة الواجهة';
    final coverHint = _isDoctorPerson
        ? 'صورة شخصية واضحة أو واجهة العيادة تساعد الزبون على التعرف.'
        : _isClinic
            ? 'صورة واضحة لمدخل العيادة تساعد الزبون على التعرف.'
            : _isPharmacy
                ? 'صورة واضحة لمدخل الصيدلية تساعد الزبون على التعرف بسهولة.'
                : _isLab
                    ? 'صورة واضحة لمدخل المختبر تساعد الزبون على التعرف بسهولة.'
                    : 'صورة واضحة تساعد الزبون على التعرف.';
    final logoTitle = _isDoctorPerson ? 'الشعار / الصورة' : 'الشعار';
    final logoLabel = _isDoctorPerson
        ? 'أضف شعاراً أو صورة للطبيب'
        : _isPharmacy
            ? 'أضف شعار الصيدلية'
            : _isLab
                ? 'أضف شعار المختبر'
                : 'أضف الشعار';
    final mediaTitle = _isDoctorPerson ? 'الصورة' : 'الصور';
    final daysTitle = _isClinic ? 'أيام دوام العيادة' : 'أيام التواجد';
    final specsTitle = _isClinic ? 'تخصصات العيادة' : 'التخصصات الطبية';
    final appBarTitle = _isEdit
        ? (_listingKind == null && _isDoctor
            ? 'تعديل التسجيل'
            : 'تعديل $_entity')
        : (_listingKind == null && _isDoctor
            ? 'سجّل طبيب أو عيادة'
            : _isPharmacy
                ? 'سجّل الصيدلية'
                : _isLab
                    ? 'سجّل المختبر'
                    : 'سجّل $_entity');
    final appBarSub = _isDoctor
        ? 'قسم أطباء وعيادات · من حساب الزبون'
        : _isPharmacy
            ? 'قسم الصيدليات · من حساب الزبون'
            : _isLab
                ? 'قسم المختبرات الطبية · من حساب الزبون'
                : 'صحة وجمال · من حساب الزبون';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        body: Form(
          key: _formKey,
          child: Column(
            children: [
              _FormHeader(
                title: appBarTitle,
                subtitle: appBarSub,
                labStyle: _isLab,
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + bottomInset),
                  children: [
                    _IntroBanner(
                      text: introText,
                      icon: _isLab
                          ? Icons.science_outlined
                          : _isPharmacy
                              ? Icons.local_pharmacy_outlined
                              : Icons.medical_services_outlined,
                      accent: accent,
                    ),
                    if (_isDoctor) ...[
                      const SizedBox(height: 12),
                      _FormCard(
                        title: 'نوع التسجيل',
                        child: Row(
                          children: [
                            Expanded(
                              child: _ListingKindCard(
                                selected: _listingKind == 'doctor',
                                title: 'طبيب',
                                subtitle: 'تسجيل باسم الطبيب الشخصي',
                                icon: Icons.person_rounded,
                                onTap: () =>
                                    setState(() => _listingKind = 'doctor'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _ListingKindCard(
                                selected: _listingKind == 'clinic',
                                title: 'عيادة',
                                subtitle: 'تسجيل باسم العيادة',
                                icon: Icons.apartment_rounded,
                                onTap: () =>
                                    setState(() => _listingKind = 'clinic'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    _FormCard(
                      title: mediaTitle,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RemovableImageField(
                            imageRef: _coverImageUrl,
                            onRemove: _removeCoverImage,
                            child: _CoverPicker(
                              imageUrl: _coverImageUrl,
                              label: coverLabel,
                              onTap: _pickCoverImage,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 7,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isPharmacy
                                          ? 'صورة الواجهة'
                                          : _isDoctorPerson
                                              ? 'الصورة'
                                              : 'صورة الواجهة',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: _muted,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      coverHint,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12,
                                        height: 1.45,
                                        fontWeight: FontWeight.w600,
                                        color: _muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 5,
                                child: RemovableImageField(
                                  imageRef: _logoImageUrl,
                                  onRemove: _removeLogoImage,
                                  child: _LogoPicker(
                                    imageUrl: _logoImageUrl,
                                    title: logoTitle,
                                    label: logoLabel,
                                    onTap: _pickLogoImage,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _FormCard(
                      title: 'البيانات الأساسية',
                      child: Column(
                        children: [
                          _labeledField(
                            label: nameLabel,
                            child: TextFormField(
                              controller: _nameController,
                              style: const TextStyle(fontFamily: 'Cairo'),
                              decoration: _decoration(nameLabel),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'مطلوب'
                                  : null,
                            ),
                          ),
                          _labeledField(
                            label: descLabel,
                            child: TextFormField(
                              controller: _descController,
                              maxLines: 3,
                              style: const TextStyle(fontFamily: 'Cairo'),
                              decoration: _decoration(descLabel),
                            ),
                          ),
                          _labeledField(
                            label: phoneLabel,
                            child: TextFormField(
                              controller: _whatsappController,
                              keyboardType: TextInputType.phone,
                              style: const TextStyle(fontFamily: 'Cairo'),
                              decoration: _decoration('07XXXXXXXXX'),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'مطلوب'
                                  : null,
                            ),
                          ),
                          _labeledField(
                            label: addressLabel,
                            child: TextFormField(
                              controller: _addressController,
                              style: const TextStyle(fontFamily: 'Cairo'),
                              decoration: _decoration(addressLabel),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'مطلوب'
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_isDoctor) ...[
                      const SizedBox(height: 12),
                      _FormCard(
                        title: specsTitle,
                        highlight: true,
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.accent.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Text(
                            'قائمة منسدلة',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF9A6508),
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'اختر من القائمة — يمكنك إضافة أكثر من تخصص',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                height: 1.45,
                                fontWeight: FontWeight.w600,
                                color: _muted,
                              ),
                            ),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              value: null,
                              isExpanded: true,
                              decoration: _decoration('اختر تخصصاً...'),
                              items: MarketplaceCatalog.doctorSpecialties
                                  .where(
                                    (item) => !_selectedDoctorSpecialties
                                        .contains(item),
                                  )
                                  .map(
                                    (item) => DropdownMenuItem(
                                      value: item,
                                      child: Text(
                                        item,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value == null || value.isEmpty) return;
                                setState(() {
                                  if (!_selectedDoctorSpecialties
                                      .contains(value)) {
                                    _selectedDoctorSpecialties.add(value);
                                  }
                                });
                              },
                            ),
                            if (_selectedDoctorSpecialties.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children:
                                    _selectedDoctorSpecialties.map((id) {
                                  return InputChip(
                                    label: Text(
                                      id,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    backgroundColor: const Color(0xFFE8F8D8),
                                    deleteIconColor: AppColors.primary,
                                    side: BorderSide.none,
                                    onDeleted: () {
                                      setState(
                                        () => _selectedDoctorSpecialties
                                            .remove(id),
                                      );
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _FormCard(
                        title: daysTitle,
                        child: GridView.count(
                          crossAxisCount: 4,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1.55,
                          children:
                              MarketplaceCatalog.doctorWorkingDays.map((d) {
                            final on = _selectedWorkingDays.contains(d.id);
                            return Material(
                              color: on
                                  ? const Color(0xFF68C828)
                                      .withValues(alpha: 0.12)
                                  : _soft,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                onTap: () {
                                  setState(() {
                                    if (on) {
                                      _selectedWorkingDays.remove(d.id);
                                    } else {
                                      _selectedWorkingDays.add(d.id);
                                    }
                                  });
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: on
                                          ? const Color(0xFF68C828)
                                          : _line,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    d.labelAr,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: on
                                          ? AppColors.primaryDark
                                          : _muted,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _FormCard(
                        title: 'ساعات الدوام',
                        child: DoctorWorkingHoursPicker(
                          value: _doctorShifts,
                          showTitle: false,
                          onChanged: (value) =>
                              setState(() => _doctorShifts = value),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      _FormCard(
                        title: 'ساعات العمل',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _isPharmacy
                                  ? 'حدّد وقت فتح وإغلاق الصيدلية — اضغط لاختيار الوقت بالعربية'
                                  : _isLab
                                      ? 'حدّد وقت فتح وإغلاق المختبر — اضغط لاختيار الوقت بالعربية'
                                      : 'حدّد وقت الفتح والإغلاق — اضغط لاختيار الوقت بالعربية',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                height: 1.45,
                                fontWeight: FontWeight.w600,
                                color: _muted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: _OpenCloseTimeButton(
                                    label: 'يفتح',
                                    value: MerchantProfileFields.formatArabic12h(
                                      _openTimeController.text,
                                    ),
                                    onTap: () =>
                                        _pickOpenCloseTime(isOpen: true),
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.only(
                                    bottom: 14,
                                    left: 8,
                                    right: 8,
                                  ),
                                  child: Text(
                                    '←',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w900,
                                      color: _muted,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _OpenCloseTimeButton(
                                    label: 'يغلق',
                                    value: MerchantProfileFields.formatArabic12h(
                                      _closeTimeController.text,
                                    ),
                                    onTap: () =>
                                        _pickOpenCloseTime(isOpen: false),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    _FormCard(
                      title: 'الموقع على الخريطة',
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: _pickLocation,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              gradient: LinearGradient(
                                begin: Alignment.centerRight,
                                end: Alignment.centerLeft,
                                colors: [
                                  accent.withValues(
                                    alpha: _latitude != null ? 0.12 : 0.06,
                                  ),
                                  _soft,
                                ],
                              ),
                              border: Border.all(
                                color: _latitude != null
                                    ? accent.withValues(alpha: 0.55)
                                    : _line,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: accent.withValues(alpha: 0.08),
                                        blurRadius: 12,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.location_on_rounded,
                                    color: _latitude != null
                                        ? accent
                                        : AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _latitude != null
                                            ? 'تم تحديد الموقع'
                                            : _isClinic
                                                ? 'تحديد موقع العيادة على الخريطة'
                                                : _isPharmacy
                                                    ? 'حدّد موقع الصيدلية'
                                                    : _isLab
                                                        ? 'حدّد موقع المختبر'
                                                        : 'تحديد الموقع على الخريطة',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.w900,
                                          fontSize: 14,
                                        ),
                                      ),
                                      if (_latitude != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          _addressController.text
                                                  .trim()
                                                  .isNotEmpty
                                              ? _addressController.text.trim()
                                              : 'الموقع جاهز للإرسال',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: _isLab
                                                ? _labAccentDeep
                                                : AppColors.primaryDark,
                                          ),
                                        ),
                                      ] else if (_addressController.text
                                          .trim()
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          _addressController.text.trim(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: _muted,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_left_rounded,
                                  color: _isLab ? _labAccentDeep : AppColors.primary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 88),
                  ],
                ),
              ),
              _SubmitFooter(
                saving: _saving,
                label: _isEdit ? 'حفظ التعديلات' : 'إرسال للمراجعة',
                hint: _footerHint,
                onPressed: _saving ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenCloseTimeButton extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _OpenCloseTimeButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final display = value.trim().isEmpty ? 'اختر الوقت' : value.trim();
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE4EAEC), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6B7C80),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                display,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: value.trim().isEmpty
                      ? const Color(0xFF6B7C80)
                      : AppColors.primary,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final bool labStyle;

  const _FormHeader({
    required this.title,
    required this.subtitle,
    required this.onBack,
    this.labStyle = false,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14, top + 10, 14, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: const Alignment(-0.6, -1),
          end: const Alignment(0.8, 1),
          colors: labStyle
              ? const [Color(0xFF68C828), AppColors.primaryDark]
              : const [Color(0xFF58B810), AppColors.primaryDark],
        ),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onBack,
              borderRadius: BorderRadius.circular(12),
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(Icons.chevron_right_rounded, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.9),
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

class _IntroBanner extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color accent;

  const _IntroBanner({
    required this.text,
    this.icon = Icons.medical_services_outlined,
    this.accent = const Color(0xFF68C828),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: 0.16),
        ),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.12),
            AppColors.accent.withValues(alpha: 0.1),
          ],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.14),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Icon(
              icon,
              color: accent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.55,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7C80),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool highlight;

  const _FormCard({
    required this.title,
    required this.child,
    this.trailing,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.primary.withValues(alpha: 0.035)
            : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlight
              ? AppColors.primary.withValues(alpha: 0.16)
              : const Color(0xFFE4EAEC),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.04),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: const Color(0xFF68C828),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF68C828).withValues(alpha: 0.35),
                      blurRadius: 0,
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _ListingKindCard extends StatelessWidget {
  final bool selected;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _ListingKindCard({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.08)
          : const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.primary : const Color(0xFFE4EAEC),
              width: 1.5,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      blurRadius: 0,
                      spreadRadius: 3,
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      blurRadius: 14,
                    ),
                  ],
                ),
                child: Icon(
                  icon,
                  color: selected ? Colors.white : AppColors.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: selected
                      ? AppColors.primary
                      : const Color(0xFF1A1A1A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B7C80),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverPicker extends StatelessWidget {
  final String? imageUrl;
  final String label;
  final VoidCallback onTap;

  const _CoverPicker({
    required this.imageUrl,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.trim().isNotEmpty;
    return Material(
      color: const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 158,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.14),
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImage)
                AppImage(imageData: imageUrl, fit: BoxFit.cover)
              else
                const ColoredBox(color: Color(0xFFF7F9FA)),
              if (!hasImage)
                const Center(
                  child: Icon(
                    Icons.add_a_photo_outlined,
                    color: Color(0xFF6B7C80),
                    size: 28,
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xB80F4F5C)],
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoPicker extends StatelessWidget {
  final String? imageUrl;
  final String title;
  final String label;
  final VoidCallback onTap;

  const _LogoPicker({
    required this.imageUrl,
    required this.title,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.trim().isNotEmpty;
    return Material(
      color: const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 110,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.28),
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasImage
              ? AppImage(imageData: imageUrl, fit: BoxFit.cover)
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    AppColors.primary.withValues(alpha: 0.1),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10.5,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6B7C80),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _SubmitFooter extends StatelessWidget {
  final bool saving;
  final String label;
  final String hint;
  final VoidCallback? onPressed;

  const _SubmitFooter({
    required this.saving,
    required this.label,
    required this.hint,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14, 12, 14, 12 + bottom),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.scaffold.withValues(alpha: 0),
            AppColors.scaffold.withValues(alpha: 0.96),
            AppColors.scaffold,
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    AppColors.primary.withValues(alpha: 0.55),
                elevation: 0,
                shadowColor: AppColors.primary.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6B7C80),
            ),
          ),
        ],
      ),
    );
  }
}
