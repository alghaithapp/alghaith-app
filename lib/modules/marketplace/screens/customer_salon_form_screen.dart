import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
import '../../merchant/widgets/merchant_working_hours_picker.dart';

/// نموذج تسجيل/تعديل صالون (نسائي أو رجالي) من حساب الزبون — تدفق 4 خطوات.
class CustomerSalonFormScreen extends StatefulWidget {
  final String serviceSubCategory; // 'صالون نسائي' | 'صالون رجالي'
  final Map<String, dynamic>? existing;

  const CustomerSalonFormScreen({
    super.key,
    required this.serviceSubCategory,
    this.existing,
  });

  @override
  State<CustomerSalonFormScreen> createState() =>
      _CustomerSalonFormScreenState();
}

class _CustomerSalonFormScreenState extends State<CustomerSalonFormScreen> {
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);
  static const Color _soft = Color(0xFFF7F9FA);
  static const int _totalSteps = 4;

  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _addressController = TextEditingController();
  final _openTimeController = TextEditingController();
  final _closeTimeController = TextEditingController();

  String? _coverImageUrl;
  String? _logoImageUrl;
  double? _latitude;
  double? _longitude;
  bool _saving = false;
  int _step = 0;

  String get _sub => widget.serviceSubCategory.trim();
  bool get _isMen => _sub == 'صالون رجالي';
  bool get _isEdit => widget.existing != null;
  String get _kindLabel => _isMen ? 'صالون رجالي' : 'صالون نسائي';
  String get _kindNoun => _isMen ? 'الصالون الرجالي' : 'الصالون النسائي';

  static const _stepMeta = [
    (
      title: 'سجّل الصالون',
      hint: 'الخطوة 1 من 4 — صورة الواجهة والشعار',
      next: 'التالي',
    ),
    (
      title: 'البيانات الأساسية',
      hint: 'الخطوة 2 من 4 — الاسم والهاتف والعنوان',
      next: 'التالي',
    ),
    (
      title: 'الوقت والموقع',
      hint: 'الخطوة 3 من 4 — ساعات العمل والخريطة',
      next: 'التالي',
    ),
    (
      title: 'مراجعة وإرسال',
      hint: 'الخطوة 4 من 4 — تأكد ثم أرسل للمراجعة',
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
    } else {
      _openTimeController.text = '08:00';
      _closeTimeController.text = '22:00';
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
          title: 'موقع الصالون',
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
      periodHint: 'صباحاً / مساءً',
    );
    if (picked == null || !mounted) return;
    setState(() {
      controller.text = MerchantProfileFields.storageFromTimeOfDay(picked);
    });
  }

  bool _validateStep(int step) {
    switch (step) {
      case 0:
        if (_coverImageUrl == null || _coverImageUrl!.trim().isEmpty) {
          _showSnack('صورة الواجهة مطلوبة');
          return false;
        }
        if (_logoImageUrl == null || _logoImageUrl!.trim().isEmpty) {
          _showSnack('شعار الصالون مطلوب');
          return false;
        }
        return true;
      case 1:
        if (_nameController.text.trim().isEmpty) {
          _showSnack('اسم الصالون مطلوب');
          return false;
        }
        if (!PhoneUtils.isValidIraqiMobile(_whatsappController.text.trim())) {
          _showSnack('رقم هاتف عراقي صحيح مطلوب (07XXXXXXXXX)');
          return false;
        }
        if (_addressController.text.trim().isEmpty) {
          _showSnack('العنوان مطلوب');
          return false;
        }
        return true;
      case 2:
        final open = MerchantProfileFields.formatTimeDisplay(
          _openTimeController.text,
        );
        final close = MerchantProfileFields.formatTimeDisplay(
          _closeTimeController.text,
        );
        if (open.isEmpty || close.isEmpty) {
          _showSnack('حدّد وقت الفتح والإغلاق');
          return false;
        }
        if (_latitude == null || _longitude == null) {
          _showSnack('حدّد موقع الصالون على الخريطة');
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
    if (!_validateStep(0) || !_validateStep(1) || !_validateStep(2)) return;

    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'name': _nameController.text.trim(),
        'store_name': _nameController.text.trim(),
        'description': _descController.text.trim(),
        'whatsapp': PhoneUtils.normalize(_whatsappController.text.trim()),
        'clinicPhone': PhoneUtils.normalize(_whatsappController.text.trim()),
        'address': _addressController.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'openTime': _openTimeController.text.trim(),
        'closeTime': _closeTimeController.text.trim(),
        'coverImageBase64': _coverImageUrl,
        'logoImageBase64': _logoImageUrl,
        'service_sub_category': _sub,
        'serviceSubCategory': _sub,
      };
      await SupabaseService.saveCustomerBeauty(payload);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إرسال بيانات الصالون. سيظهر بعد موافقة الإدارة.',
            style: TextStyle(fontFamily: 'Cairo'),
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

  Widget _buildStepContent() {
    switch (_step) {
      case 0:
        return _buildMediaStep();
      case 1:
        return _buildBasicsStep();
      case 2:
        return _buildHoursMapStep();
      default:
        return _buildReviewStep();
    }
  }

  Widget _buildMediaStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _IntroBanner(
          icon: Icons.content_cut_outlined,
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
                const TextSpan(text: 'بيانات '),
                TextSpan(
                  text: _kindNoun,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
                TextSpan(
                  text: ' تُراجع من الإدارة قبل الظهور في قسم $_kindLabel.',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _FormCard(
          title: 'الصور',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RemovableImageField(
                imageRef: _coverImageUrl,
                onRemove: _removeCoverImage,
                child: _CoverPicker(
                  imageUrl: _coverImageUrl,
                  onTap: _pickCoverImage,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    flex: 7,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'صورة الواجهة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: _muted,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'صورة واضحة لمدخل الصالون تساعد الزبون على التعرف بسهولة.',
                          style: TextStyle(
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
    return _FormCard(
      title: 'البيانات الأساسية',
      child: Column(
        children: [
          _labeledField(
            label: 'اسم الصالون',
            child: TextField(
              controller: _nameController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration(
                _isMen ? 'مثال: صالون الأناقة للرجال' : 'مثال: صالون لمسة أنيقة',
              ),
              textInputAction: TextInputAction.next,
            ),
          ),
          _labeledField(
            label: 'وصف مختصر',
            child: TextField(
              controller: _descController,
              maxLines: 3,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration(
                _isMen
                    ? 'حلاقة، لحية، عناية رجالية…'
                    : 'خدمات التجميل والعناية التي تقدّمها…',
              ),
            ),
          ),
          _labeledField(
            label: 'واتساب / هاتف',
            child: TextField(
              controller: _whatsappController,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('07XXXXXXXXX'),
            ),
          ),
          _labeledField(
            label: 'العنوان',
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

  Widget _buildHoursMapStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FormCard(
          title: 'ساعات العمل',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'حدّد وقت الفتح والإغلاق — اضغط لاختيار الوقت بالعربية',
                style: TextStyle(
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
                      onTap: () => _pickOpenCloseTime(isOpen: true),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 14, left: 8, right: 8),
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
                      onTap: () => _pickOpenCloseTime(isOpen: false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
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
      ],
    );
  }

  Widget _buildReviewStep() {
    final name = _nameController.text.trim();
    final desc = _descController.text.trim();
    final open = MerchantProfileFields.formatArabic12h(_openTimeController.text);
    final close =
        MerchantProfileFields.formatArabic12h(_closeTimeController.text);
    final monogram =
        name.isNotEmpty ? String.fromCharCode(name.runes.first) : 'ص';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                label: 'القسم',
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
                label: 'ساعات العمل',
                value: '$open ← $close',
              ),
              _ReviewRow(
                label: 'الموقع',
                value: _latitude != null
                    ? '${_latitude!.toStringAsFixed(4)}°, ${_longitude!.toStringAsFixed(4)}°'
                    : 'غير محدد',
              ),
              if (desc.isNotEmpty)
                _ReviewRow(label: 'الوصف', value: desc, last: true)
              else
                const SizedBox.shrink(),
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
                const TextSpan(
                  text:
                      'بعد الإرسال ستُراجع الإدارة البيانات قبل ظهور الصالون للزبائن في قسم ',
                ),
                TextSpan(
                  text: _kindLabel,
                  style: const TextStyle(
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
            _SalonFormHeader(
              title: _isEdit && _step == 0 ? 'تعديل الصالون' : meta.title,
              subtitle: 'قسم $_kindLabel · من حساب الزبون',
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

class _SalonFormHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final int step;
  final int total;
  final VoidCallback onBack;

  const _SalonFormHeader({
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

  const _FormCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4EAEC)),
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
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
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
    final set = value.trim().isNotEmpty;
    return Material(
      color: set ? Colors.white : const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: set ? AppColors.primary : const Color(0xFFE4EAEC),
              width: 1.5,
            ),
            boxShadow: set
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      blurRadius: 14,
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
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
                  color: set ? AppColors.primaryDark : const Color(0xFF6B7C80),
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

class _CoverPicker extends StatelessWidget {
  final String? imageUrl;
  final VoidCallback onTap;

  const _CoverPicker({required this.imageUrl, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.trim().isNotEmpty;
    return Material(
      color: const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 148,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasImage
                  ? AppColors.primary
                  : const Color(0xFFE4EAEC),
              width: 1.5,
            ),
            boxShadow: hasImage
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      blurRadius: 24,
                    ),
                  ]
                : null,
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.photo_camera,
                        color: Color(0xFF6B7C80),
                        size: 28,
                      ),
                      SizedBox(height: 6),
                      Text(
                        'أضف صورة الواجهة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Color(0xFF6B7C80),
                        ),
                      ),
                    ],
                  ),
                ),
              if (hasImage)
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'اضغط لتغيير الصورة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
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
  final VoidCallback onTap;

  const _LogoPicker({required this.imageUrl, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.trim().isNotEmpty;
    return Material(
      color: hasImage ? Colors.white : const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 100),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasImage ? AppColors.primary : const Color(0xFFE4EAEC),
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasImage
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: AppImage(imageData: imageUrl, fit: BoxFit.cover),
                  ),
                )
              : const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0x1F68C828),
                              Color(0x26F01008),
                            ],
                          ),
                        ),
                        child: Icon(Icons.add, color: AppColors.primary),
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'أضف الشعار',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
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
