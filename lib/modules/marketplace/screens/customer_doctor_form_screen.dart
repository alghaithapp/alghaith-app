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
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/location_picker_screen.dart';
import '../../merchant/widgets/doctor_working_hours_picker.dart';
import '../beauty_publish_flow.dart';

/// نموذج تسجيل/تعديل طبيب أو عيادة من حساب الزبون — تدفق 5 خطوات.
class CustomerDoctorFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const CustomerDoctorFormScreen({
    super.key,
    this.existing,
  });

  static const String serviceSubCategory = 'أطباء وعيادات';

  @override
  State<CustomerDoctorFormScreen> createState() =>
      _CustomerDoctorFormScreenState();
}

class _CustomerDoctorFormScreenState extends State<CustomerDoctorFormScreen> {
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);
  static const Color _soft = Color(0xFFF7F9FA);
  static const int _totalSteps = 5;
  static const String _sub = CustomerDoctorFormScreen.serviceSubCategory;

  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _addressController = TextEditingController();
  final List<String> _selectedDoctorSpecialties = [];
  final List<String> _selectedWorkingDays = [];

  String? _coverImageUrl;
  String? _logoImageUrl;
  double? _latitude;
  double? _longitude;
  bool _saving = false;
  int _step = 0;

  /// `doctor` | `clinic`
  String? _listingKind;
  DoctorShiftHours _doctorShifts = DoctorShiftHours.defaults;

  bool get _isEdit => widget.existing != null;
  bool get _isDoctorPerson => _listingKind == 'doctor';
  bool get _isClinic => _listingKind == 'clinic';
  String get _entity =>
      BeautyPublishFlow.entityLabel(_sub, listingKind: _listingKind);
  String get _kindLabel =>
      _isDoctorPerson ? 'طبيب' : _isClinic ? 'عيادة' : 'أطباء وعيادات';

  static const _stepMeta = [
    (
      title: 'نوع التسجيل',
      hint: 'الخطوة 1 من 5 — اختر طبيب أو عيادة',
      next: 'التالي',
    ),
    (
      title: 'الصور',
      hint: 'الخطوة 2 من 5 — صورة الواجهة والشعار',
      next: 'التالي',
    ),
    (
      title: 'البيانات الأساسية',
      hint: 'الخطوة 3 من 5 — الاسم والهاتف والعنوان',
      next: 'التالي',
    ),
    (
      title: 'التخصص والدوام',
      hint: 'الخطوة 4 من 5 — التخصصات وأيام وساعات الدوام',
      next: 'التالي',
    ),
    (
      title: 'الموقع والمراجعة',
      hint: 'الخطوة 5 من 5 — الخريطة ثم إرسال للمراجعة',
      next: 'إرسال للمراجعة',
    ),
  ];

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
          ..addAll(
            specs.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
          );
      }
      final days = existing['workingDays'] ?? existing['working_days'];
      if (days is List) {
        _selectedWorkingDays
          ..clear()
          ..addAll(
            days.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
          );
      }
      final info = existing['professional_info'] ?? existing['professionalInfo'];
      if (info is Map) {
        final infoSpecs = info['specialties'];
        if (_selectedDoctorSpecialties.isEmpty && infoSpecs is List) {
          _selectedDoctorSpecialties.addAll(
            infoSpecs
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty),
          );
        }
        final infoDays = info['workingDays'] ?? info['working_days'];
        if (_selectedWorkingDays.isEmpty && infoDays is List) {
          _selectedWorkingDays.addAll(
            infoDays.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
          );
        }
      }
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
    } else {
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
    super.dispose();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontFamily: 'Cairo')),
      ),
    );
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

  bool _validateStep(int step) {
    switch (step) {
      case 0:
        if (_listingKind != 'doctor' && _listingKind != 'clinic') {
          _showSnack('اختر نوع التسجيل: طبيب أو عيادة.');
          return false;
        }
        return true;
      case 1:
        if (_coverImageUrl == null || _coverImageUrl!.trim().isEmpty) {
          _showSnack(
            _isDoctorPerson
                ? 'أضف صورة شخصية أو صورة واجهة العيادة.'
                : 'أضف صورة واجهة العيادة.',
          );
          return false;
        }
        if (_logoImageUrl == null || _logoImageUrl!.trim().isEmpty) {
          _showSnack(
            _isDoctorPerson
                ? 'أضف شعاراً أو صورة للطبيب.'
                : 'أضف شعار العيادة.',
          );
          return false;
        }
        return true;
      case 2:
        if (_nameController.text.trim().isEmpty) {
          _showSnack(
            _isDoctorPerson ? 'اسم الطبيب مطلوب' : 'اسم العيادة مطلوب',
          );
          return false;
        }
        if (!PhoneUtils.isValidIraqiMobile(_whatsappController.text.trim())) {
          _showSnack('رقم هاتف عراقي صحيح مطلوب (07XXXXXXXXX)');
          return false;
        }
        if (_addressController.text.trim().isEmpty) {
          _showSnack(_isClinic ? 'عنوان العيادة مطلوب' : 'العنوان مطلوب');
          return false;
        }
        return true;
      case 3:
        if (_selectedDoctorSpecialties.isEmpty) {
          _showSnack('اختر تخصصاً طبياً واحداً على الأقل.');
          return false;
        }
        if (!_doctorShifts.morningEnabled && !_doctorShifts.eveningEnabled) {
          _showSnack(
            _isClinic
                ? 'فعّل فترة دوام واحدة على الأقل للعيادة.'
                : 'فعّل فترة دوام واحدة على الأقل.',
          );
          return false;
        }
        return true;
      case 4:
        if (_latitude == null || _longitude == null) {
          _showSnack('حدّد الموقع على الخريطة.');
          return false;
        }
        return true;
      default:
        return true;
    }
  }

  void _goNext() {
    if (!_validateStep(_step)) return;
    if (_step >= _totalSteps - 1) {
      _submit();
      return;
    }
    setState(() => _step++);
  }

  void _goBack() {
    if (_step > 0) {
      setState(() => _step--);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _submit() async {
    if (!_validateStep(0) ||
        !_validateStep(1) ||
        !_validateStep(2) ||
        !_validateStep(3) ||
        !_validateStep(4)) {
      return;
    }

    setState(() => _saving = true);
    try {
      final shiftPayload = _doctorShifts.toPayload();
      final payload = <String, dynamic>{
        'name': _nameController.text.trim(),
        'store_name': _nameController.text.trim(),
        'description': _descController.text.trim(),
        'whatsapp': PhoneUtils.normalize(_whatsappController.text.trim()),
        'clinicPhone': PhoneUtils.normalize(_whatsappController.text.trim()),
        'address': _addressController.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'openTime': shiftPayload['openTime'] ?? '',
        'closeTime': shiftPayload['closeTime'] ?? '',
        'coverImageBase64': _coverImageUrl,
        'logoImageBase64': _logoImageUrl,
        'service_sub_category': _sub,
        'serviceSubCategory': _sub,
        'listingKind': _listingKind,
        'listing_kind': _listingKind,
        'specialties': List<String>.from(_selectedDoctorSpecialties),
        'workingDays': List<String>.from(_selectedWorkingDays),
        ...shiftPayload,
      };
      await SupabaseService.saveCustomerBeauty(payload);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isDoctorPerson
                ? 'تم إرسال بيانات الطبيب. ستظهر بعد موافقة الإدارة.'
                : 'تم إرسال بيانات العيادة. ستظهر بعد موافقة الإدارة.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      _showSnack(msg.isEmpty ? 'تعذّر الحفظ. حاول مرة أخرى.' : msg);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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

  Widget _labeledField({required String label, required Widget child}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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

  String get _headerTitle {
    if (_isEdit && _step == 0) {
      return _listingKind == null ? 'تعديل التسجيل' : 'تعديل $_entity';
    }
    if (_step == 0 && _listingKind == null) return 'سجّل طبيب أو عيادة';
    return _stepMeta[_step].title;
  }

  Widget _buildStepContent() {
    switch (_step) {
      case 0:
        return _buildKindStep();
      case 1:
        return _buildMediaStep();
      case 2:
        return _buildBasicsStep();
      case 3:
        return _buildSpecialtyHoursStep();
      default:
        return _buildMapReviewStep();
    }
  }

  Widget _buildKindStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _IntroBanner(
          icon: Icons.medical_services_outlined,
          richText: Text.rich(
            TextSpan(
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.55,
                fontWeight: FontWeight.w600,
                color: _muted,
              ),
              children: [
                TextSpan(
                  text:
                      'اختر أولاً نوع التسجيل (طبيب أو عيادة)، ثم أكمل البيانات للمراجعة من الإدارة قبل الظهور في قسم ',
                ),
                TextSpan(
                  text: 'أطباء وعيادات',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
                TextSpan(text: '.'),
              ],
            ),
          ),
        ),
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
                  onTap: () => setState(() => _listingKind = 'doctor'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ListingKindCard(
                  selected: _listingKind == 'clinic',
                  title: 'عيادة',
                  subtitle: 'تسجيل باسم العيادة',
                  icon: Icons.apartment_rounded,
                  onTap: () => setState(() => _listingKind = 'clinic'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMediaStep() {
    final coverLabel = _isDoctorPerson
        ? 'أضف صورة شخصية أو واجهة العيادة'
        : 'أضف صورة الواجهة';
    final coverHint = _isDoctorPerson
        ? 'صورة شخصية واضحة أو واجهة العيادة تساعد الزبون على التعرف.'
        : 'صورة واضحة لمدخل العيادة تساعد الزبون على التعرف.';
    final coverFieldLabel = _isDoctorPerson ? 'الصورة' : 'صورة الواجهة';
    final logoTitle = _isDoctorPerson ? 'الشعار / الصورة' : 'الشعار';
    final logoLabel = _isDoctorPerson
        ? 'أضف شعاراً أو صورة للطبيب'
        : 'أضف الشعار';
    final mediaTitle = _isDoctorPerson ? 'الصورة' : 'الصور';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _IntroBanner(
          icon: Icons.medical_services_outlined,
          richText: Text.rich(
            TextSpan(
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.55,
                fontWeight: FontWeight.w600,
                color: _muted,
              ),
              children: [
                TextSpan(
                  text: _isDoctorPerson
                      ? 'أدخل بياناتك كطبيب وسيتم مراجعتها من الإدارة قبل الظهور للزبائن.'
                      : 'أدخل بيانات العيادة وسيتم مراجعتها من الإدارة قبل الظهور للزبائن.',
                ),
              ],
            ),
          ),
        ),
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
                          coverFieldLabel,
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
      ],
    );
  }

  Widget _buildBasicsStep() {
    final nameLabel = _isDoctorPerson
        ? 'اسم الطبيب'
        : _isClinic
            ? 'اسم العيادة'
            : 'اسم الطبيب أو العيادة';
    final descLabel = _isDoctorPerson
        ? 'نبذة عن الطبيب (اختياري)'
        : _isClinic
            ? 'وصف العيادة (اختياري)'
            : 'وصف مختصر (اختياري)';
    final phoneLabel = _isClinic
        ? 'واتساب / هاتف العيادة'
        : 'واتساب / هاتف الطبيب';
    final addressLabel = _isClinic ? 'عنوان العيادة' : 'العنوان';

    return _FormCard(
      title: 'البيانات الأساسية',
      child: Column(
        children: [
          _labeledField(
            label: nameLabel,
            child: TextField(
              controller: _nameController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration(nameLabel),
              textInputAction: TextInputAction.next,
            ),
          ),
          _labeledField(
            label: descLabel,
            child: TextField(
              controller: _descController,
              maxLines: 3,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration(descLabel),
            ),
          ),
          _labeledField(
            label: phoneLabel,
            child: TextField(
              controller: _whatsappController,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('07XXXXXXXXX'),
            ),
          ),
          _labeledField(
            label: addressLabel,
            child: TextField(
              controller: _addressController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration(
                'المحافظة · المنطقة · أقرب نقطة دالة',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecialtyHoursStep() {
    final daysTitle = _isClinic ? 'أيام دوام العيادة' : 'أيام التواجد';
    final specsTitle = _isClinic ? 'تخصصات العيادة' : 'التخصصات الطبية';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FormCard(
          title: specsTitle,
          highlight: true,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                    .where((item) => !_selectedDoctorSpecialties.contains(item))
                    .map(
                      (item) => DropdownMenuItem(
                        value: item,
                        child: Text(
                          item,
                          style: const TextStyle(fontFamily: 'Cairo'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null || value.isEmpty) return;
                  setState(() {
                    if (!_selectedDoctorSpecialties.contains(value)) {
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
                  children: _selectedDoctorSpecialties.map((id) {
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
                        setState(() => _selectedDoctorSpecialties.remove(id));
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
            children: MarketplaceCatalog.doctorWorkingDays.map((d) {
              final on = _selectedWorkingDays.contains(d.id);
              return Material(
                color: on
                    ? const Color(0xFF68C828).withValues(alpha: 0.12)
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
                        color: on ? const Color(0xFF68C828) : _line,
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
                        color: on ? AppColors.primaryDark : _muted,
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
            onChanged: (value) => setState(() => _doctorShifts = value),
          ),
        ),
      ],
    );
  }

  Widget _buildMapReviewStep() {
    final name = _nameController.text.trim();
    final desc = _descController.text.trim();
    final monogram =
        name.isNotEmpty ? String.fromCharCode(name.runes.first) : 'ط';
    final daysLabels = MarketplaceCatalog.doctorWorkingDays
        .where((d) => _selectedWorkingDays.contains(d.id))
        .map((d) => d.labelAr)
        .toList();
    final shiftSummary = <String>[];
    if (_doctorShifts.morningEnabled) {
      shiftSummary.add(
        'صباحاً ${_doctorShifts.morningOpenTime}–${_doctorShifts.morningCloseTime}',
      );
    }
    if (_doctorShifts.eveningEnabled) {
      shiftSummary.add(
        'مساءً ${_doctorShifts.eveningOpenTime}–${_doctorShifts.eveningCloseTime}',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FormCard(
          title: 'الموقع على الخريطة',
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: _pickLocation,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 160,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _latitude != null
                        ? AppColors.accent.withValues(alpha: 0.7)
                        : _line,
                    width: 1.5,
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFF4FBEA), Color(0xFFE8F8D8)],
                  ),
                  boxShadow: _latitude != null
                      ? [
                          BoxShadow(
                            color: AppColors.accent.withValues(alpha: 0.2),
                            blurRadius: 22,
                            offset: const Offset(0, 8),
                          ),
                        ]
                      : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _MapGridPainter()),
                    ),
                    if (_latitude != null)
                      const Align(
                        alignment: Alignment(0, -0.15),
                        child: Icon(
                          Icons.location_on,
                          color: AppColors.accent,
                          size: 36,
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Color(0xF2FFFFFF),
                            ],
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.location_on,
                                color: _latitude != null
                                    ? AppColors.accentDark
                                    : AppColors.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _latitude != null
                                        ? 'تم تحديد الموقع'
                                        : _isClinic
                                            ? 'تحديد موقع العيادة على الخريطة'
                                            : 'تحديد الموقع على الخريطة',
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _latitude != null
                                        ? (_addressController.text
                                                .trim()
                                                .isNotEmpty
                                            ? _addressController.text.trim()
                                            : '${_latitude!.toStringAsFixed(4)}°, ${_longitude!.toStringAsFixed(4)}°')
                                        : 'اضغط لتثبيت الدبوس',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: _latitude != null
                                          ? AppColors.primary
                                          : _muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 120,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_coverImageUrl != null && _coverImageUrl!.trim().isNotEmpty)
                  AppImage(imageData: _coverImageUrl, fit: BoxFit.cover)
                else
                  const ColoredBox(color: _soft),
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Color(0xB80F282D),
                      ],
                      stops: [0.3, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _logoImageUrl != null &&
                                _logoImageUrl!.trim().isNotEmpty
                            ? AppImage(
                                imageData: _logoImageUrl,
                                fit: BoxFit.cover,
                              )
                            : Center(
                                child: Text(
                                  monogram,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isEmpty ? '—' : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              _kindLabel,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.85),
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
          ),
        ),
        const SizedBox(height: 12),
        _FormCard(
          title: 'ملخص التسجيل',
          child: Column(
            children: [
              _ReviewRow(
                label: 'النوع',
                valueWidget: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _kindLabel,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ),
              _ReviewRow(
                label: 'الهاتف',
                value: _whatsappController.text.trim().isEmpty
                    ? '—'
                    : _whatsappController.text.trim(),
                ltr: true,
              ),
              _ReviewRow(
                label: 'العنوان',
                value: _addressController.text.trim().isEmpty
                    ? '—'
                    : _addressController.text.trim(),
              ),
              _ReviewRow(
                label: 'التخصصات',
                value: _selectedDoctorSpecialties.isEmpty
                    ? '—'
                    : _selectedDoctorSpecialties.join(' · '),
              ),
              _ReviewRow(
                label: 'أيام الدوام',
                value: daysLabels.isEmpty ? '—' : daysLabels.join(' · '),
              ),
              _ReviewRow(
                label: 'ساعات الدوام',
                value: shiftSummary.isEmpty ? '—' : shiftSummary.join(' · '),
              ),
              _ReviewRow(
                label: 'الموقع',
                value: _latitude != null
                    ? '${_latitude!.toStringAsFixed(4)}°, ${_longitude!.toStringAsFixed(4)}°'
                    : 'غير محدد',
                last: desc.isEmpty,
              ),
              if (desc.isNotEmpty)
                _ReviewRow(label: 'الوصف', value: desc, last: true),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _IntroBanner(
          icon: Icons.check_rounded,
          richText: Text.rich(
            TextSpan(
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.55,
                fontWeight: FontWeight.w600,
                color: _muted,
              ),
              children: [
                TextSpan(
                  text: _isDoctorPerson
                      ? 'بعد الإرسال ستُراجع الإدارة بيانات الطبيب قبل الظهور للزبائن في قسم '
                      : 'بعد الإرسال ستُراجع الإدارة بيانات العيادة قبل الظهور للزبائن في قسم ',
                ),
                const TextSpan(
                  text: 'أطباء وعيادات',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final meta = _stepMeta[_step];
    final nextLabel = _step == _totalSteps - 1
        ? (_isEdit ? 'حفظ التعديلات' : meta.next)
        : meta.next;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        body: Column(
          children: [
            _DoctorFormHeader(
              title: _headerTitle,
              subtitle: 'قسم أطباء وعيادات · من حساب الزبون',
              step: _step,
              total: _totalSteps,
              onBack: _goBack,
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  final offset = Tween<Offset>(
                    begin: const Offset(0.06, 0),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: offset, child: child),
                  );
                },
                child: SingleChildScrollView(
                  key: ValueKey<int>(_step),
                  padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + bottomInset),
                  child: _buildStepContent(),
                ),
              ),
            ),
            _StepFooter(
              hint: meta.hint,
              backEnabled: _step > 0 && !_saving,
              nextLabel: nextLabel,
              saving: _saving,
              onBack: _step > 0 ? _goBack : null,
              onNext: _saving ? null : _goNext,
            ),
          ],
        ),
      ),
    );
  }
}

class _DoctorFormHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final int step;
  final int total;
  final VoidCallback onBack;

  const _DoctorFormHeader({
    required this.title,
    required this.subtitle,
    required this.step,
    required this.total,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14, top + 10, 14, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-0.6, -1),
          end: Alignment(0.8, 1),
          colors: [Color(0xFF58B810), AppColors.primaryDark],
        ),
      ),
      child: Column(
        children: [
          Row(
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
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white,
                    ),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
              const SizedBox(width: 8),
              _StepFractionBadge(step: step, total: total),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(total, (i) {
              final on = i == step;
              final done = i < step;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: on ? 22 : 7,
                height: 7,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: on
                      ? Colors.white
                      : done
                          ? Colors.white.withValues(alpha: 0.7)
                          : Colors.white.withValues(alpha: 0.3),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _StepFractionBadge extends StatelessWidget {
  final int step;
  final int total;

  const _StepFractionBadge({required this.step, required this.total});

  @override
  Widget build(BuildContext context) {
    final progress = (step + 1) / total;
    return SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 42,
            height: 42,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 3.5,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              strokeCap: StrokeCap.round,
            ),
          ),
          Text(
            '${step + 1}/$total',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 11.5,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepFooter extends StatelessWidget {
  final String hint;
  final bool backEnabled;
  final String nextLabel;
  final bool saving;
  final VoidCallback? onBack;
  final VoidCallback? onNext;

  const _StepFooter({
    required this.hint,
    required this.backEnabled,
    required this.nextLabel,
    required this.saving,
    required this.onBack,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14, 12, 14, 14 + bottom),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: const Color(0xFFE4EAEC).withValues(alpha: 0.8)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: backEnabled ? onBack : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: Color(0xFFE4EAEC), width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: const Text(
                    'رجوع',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: onNext == null
                          ? null
                          : const LinearGradient(
                              colors: [AppColors.primary, AppColors.primaryDark],
                            ),
                      color: onNext == null ? const Color(0xFFCBD5E1) : null,
                      boxShadow: onNext == null
                          ? null
                          : [
                              BoxShadow(
                                color:
                                    AppColors.primary.withValues(alpha: 0.35),
                                blurRadius: 22,
                                offset: const Offset(0, 8),
                              ),
                            ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onNext,
                        borderRadius: BorderRadius.circular(14),
                        child: Center(
                          child: saving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  nextLabel,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IntroBanner extends StatelessWidget {
  final IconData icon;
  final Widget richText;

  const _IntroBanner({
    required this.icon,
    required this.richText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.22),
        ),
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.12),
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
                  color: AppColors.primary.withValues(alpha: 0.14),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Icon(icon, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(child: richText),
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
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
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

class _ReviewRow extends StatelessWidget {
  final String label;
  final String? value;
  final Widget? valueWidget;
  final bool ltr;
  final bool last;

  const _ReviewRow({
    required this.label,
    this.value,
    this.valueWidget,
    this.ltr = false,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(
                bottom: BorderSide(color: Color(0xFFE4EAEC)),
              ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF6B7C80),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: valueWidget ??
                  Text(
                    value ?? '—',
                    textAlign: TextAlign.left,
                    textDirection: ltr ? TextDirection.ltr : null,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    const step = 24.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
