import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../models/app_models.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';

/// نموذج نشر/تعديل ملف مهني من حساب الزبون — تصميم موكاب professional-publish-form.
class CustomerProfessionalFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final String? initialProfessionId;

  const CustomerProfessionalFormScreen({
    super.key,
    this.existing,
    this.initialProfessionId,
  });

  @override
  State<CustomerProfessionalFormScreen> createState() =>
      _CustomerProfessionalFormScreenState();
}

class _CustomerProfessionalFormScreenState
    extends State<CustomerProfessionalFormScreen> {
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _phoneController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _addressController = TextEditingController();
  final _openTimeController = TextEditingController();
  final _closeTimeController = TextEditingController();

  String? _professionId;
  String? _carSpecialtyId;
  String? _profileImageUrl;
  final List<String> _workSamples = [];
  bool _saving = false;

  List<ServiceCategory> get _professions => DummyData.professionalsSubCategories;
  List<ServiceCategory> get _carSpecialties => DummyData.carServiceSpecialties;

  bool get _isEdit => widget.existing != null;

  bool get _professionLocked =>
      (widget.initialProfessionId?.trim().isNotEmpty ?? false);

  String get _formTitle => _isEdit ? 'تعديل ملفي' : 'نشر ملف مهني';

  String get _ctaLabel =>
      _isEdit ? 'حفظ التعديلات' : 'إرسال للمراجعة';

  ServiceCategory? get _selectedProfession {
    final id = _professionId?.trim() ?? '';
    if (id.isEmpty) return null;
    for (final p in _professions) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      final info = existing['professional_info'] ?? existing['professionalInfo'];
      final infoMap =
          info is Map ? Map<String, dynamic>.from(info) : <String, dynamic>{};
      _nameController.text =
          infoMap['name']?.toString() ??
          existing['store_name']?.toString() ??
          '';
      _descController.text =
          infoMap['description']?.toString() ??
          existing['description']?.toString() ??
          '';
      _phoneController.text = PhoneUtils.toLocalDisplay(
        infoMap['phone']?.toString() ?? existing['phone']?.toString() ?? '',
      );
      _whatsappController.text = PhoneUtils.toLocalDisplay(
        infoMap['whatsapp']?.toString() ?? '',
      );
      _addressController.text =
          infoMap['address']?.toString() ?? existing['address']?.toString() ?? '';
      _openTimeController.text =
          infoMap['openTime']?.toString() ??
          existing['open_time']?.toString() ??
          '';
      _closeTimeController.text =
          infoMap['closeTime']?.toString() ??
          existing['close_time']?.toString() ??
          '';
      _professionId = (existing['professional_category_id'] ??
              infoMap['professionId'] ??
              '')
          .toString()
          .trim();
      _carSpecialtyId =
          (infoMap['carServiceSpecialtyId'] ?? '').toString().trim();
      _profileImageUrl = ImageStorageService.normalizeImageRef(
        infoMap['profileImageBase64']?.toString() ??
            existing['profile_image_base64']?.toString(),
      );
      final samples = infoMap['workSampleImagesBase64'] ??
          existing['work_sample_images_base64'];
      if (samples is List) {
        _workSamples.addAll(
          samples.map((e) => e.toString()).where((url) => url.trim().isNotEmpty),
        );
      }
    } else {
      _professionId = widget.initialProfessionId?.trim();
      if (_professionId != null &&
          _professionId!.isNotEmpty &&
          !_professions.any((p) => p.id == _professionId)) {
        _professionId = null;
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.existing != null) return;
      final sessionPhone = (context.authProvider.authPhone ?? '').trim();
      if (_phoneController.text.trim().isEmpty && sessionPhone.isNotEmpty) {
        setState(() {
          _phoneController.text = PhoneUtils.toLocalDisplay(sessionPhone);
          if (_whatsappController.text.trim().isEmpty) {
            _whatsappController.text = PhoneUtils.toLocalDisplay(sessionPhone);
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _phoneController.dispose();
    _whatsappController.dispose();
    _addressController.dispose();
    _openTimeController.dispose();
    _closeTimeController.dispose();
    super.dispose();
  }

  Future<void> _pickProfileImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) setState(() => _profileImageUrl = url);
  }

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeProfileImage() => setState(() => _profileImageUrl = null);

  Future<void> _pickWorkSample() async {
    if (_workSamples.length >= 4) return;
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) setState(() => _workSamples.add(url));
  }

  Future<void> _pickProfession() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: _line,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'اختر التخصص المهني',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: _professions.length,
                      itemBuilder: (_, index) {
                        final p = _professions[index];
                        final active = p.id == _professionId;
                        return ListTile(
                          title: Text(
                            p.titleAr,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight:
                                  active ? FontWeight.w900 : FontWeight.w700,
                              color: active
                                  ? AppColors.primary
                                  : AppColors.textPrimary,
                            ),
                          ),
                          trailing: active
                              ? const Icon(Icons.check_circle,
                                  color: AppColors.primary)
                              : null,
                          onTap: () => Navigator.of(ctx).pop(p.id),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (selected == null || !mounted) return;
    setState(() {
      _professionId = selected;
      if (selected != 'car_services') _carSpecialtyId = null;
    });
  }

  Future<void> _pickCarSpecialty() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'تخصص خدمات السيارات',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: _carSpecialties
                      .map(
                        (s) => ListTile(
                          title: Text(
                            s.titleAr,
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                          onTap: () => Navigator.of(ctx).pop(s.id),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (selected != null && mounted) {
      setState(() => _carSpecialtyId = selected);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final professionId = _professionId?.trim() ?? '';
    if (professionId.isEmpty || !_professions.any((p) => p.id == professionId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اختر تخصصك المهني.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    if ((_profileImageUrl ?? '').trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أضف صورة شخصية.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    if (professionId == 'car_services') {
      final carId = _carSpecialtyId?.trim() ?? '';
      if (carId.isEmpty || !_carSpecialties.any((s) => s.id == carId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'اختر تخصص خدمات السيارات.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'name': _nameController.text.trim(),
        'description': _descController.text.trim(),
        'professional_category_id': professionId,
        'professionId': professionId,
        'address': _addressController.text.trim(),
        'phone': PhoneUtils.normalize(_phoneController.text.trim()),
        'whatsapp': PhoneUtils.normalize(
          _whatsappController.text.trim().isEmpty
              ? _phoneController.text.trim()
              : _whatsappController.text.trim(),
        ),
        'open_time': _openTimeController.text.trim(),
        'close_time': _closeTimeController.text.trim(),
        'profile_image_base64': _profileImageUrl,
        'work_sample_images_base64': List<String>.from(_workSamples),
      };
      if (professionId == 'car_services' && _carSpecialtyId != null) {
        final specialty =
            _carSpecialties.firstWhere((s) => s.id == _carSpecialtyId);
        payload['car_service_specialty_id'] = specialty.id;
        payload['car_service_specialty_ar'] = specialty.titleAr;
        payload['car_service_specialty_en'] = specialty.titleEn;
      }

      await SupabaseService.saveCustomerProfessionalProfile(payload);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إرسال ملفك. سيظهر في قسم المهنيين بعد موافقة الإدارة.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profession = _selectedProfession;
    final professionLabel = profession?.titleAr ?? 'اختر التخصص';
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FormHeader(
              title: _formTitle,
              professionLabel: professionLabel,
              onBack: _saving ? null : () => Navigator.of(context).maybePop(),
            ),
            if (_saving) const LinearProgressIndicator(minHeight: 3),
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  children: [
                    const _ProgressDots(activeCount: 2),
                    const SizedBox(height: 12),
                    _HintBanner(
                      text: _professionLocked
                          ? 'يمكنك التسجيل في أكثر من تخصص — كل قسم له ملف مستقل. '
                              'بعد الإرسال يبقى الملف «بانتظار الموافقة» حتى تفعّله الإدارة.'
                          : 'ملاحظة: بعد الإرسال يبقى ملفك «بانتظار الموافقة» حتى تفعّله الإدارة — مثل المستعمل والعروض.',
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'التخصص',
                      badge: _professionLocked
                          ? 'مُختار من القسم'
                          : 'مطلوب',
                      child: Column(
                        children: [
                          _ProfessionPill(
                            label: professionLabel,
                            locked: _professionLocked,
                            onTap: _professionLocked ? null : _pickProfession,
                          ),
                          if (_professionId == 'car_services') ...[
                            const SizedBox(height: 12),
                            _ProfessionPill(
                              label: _carSpecialties
                                      .where((s) => s.id == _carSpecialtyId)
                                      .map((s) => s.titleAr)
                                      .firstOrNull ??
                                  'اختر تخصص السيارات',
                              subtitle: 'تخصص فرعي لخدمات السيارات',
                              onTap: _pickCarSpecialty,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'بياناتك',
                      badge: 'مطلوب',
                      child: Column(
                        children: [
                          _LabeledField(
                            label: 'الاسم أو اسم النشاط',
                            required: true,
                            child: _StyledInput(
                              controller: _nameController,
                              hint: 'مثال: كرار — سباكة وصيانة',
                              validator: (v) =>
                                  (v ?? '').trim().isEmpty ? 'أدخل الاسم' : null,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _LabeledField(
                            label: 'نبذة عن خدماتك',
                            optional: true,
                            child: _StyledInput(
                              controller: _descController,
                              hint:
                                  'صف خبرتك، نوع الأعمال التي تنفذها، والمناطق التي تغطيها…',
                              maxLines: 4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'التواصل',
                      badge: 'مطلوب',
                      child: Row(
                        children: [
                          Expanded(
                            child: _LabeledField(
                              label: 'الهاتف',
                              required: true,
                              child: _StyledInput(
                                controller: _phoneController,
                                hint: '07XXXXXXXXX',
                                keyboardType: TextInputType.phone,
                                prefixIcon: Icons.phone_rounded,
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? 'مطلوب'
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _LabeledField(
                              label: 'واتساب',
                              child: _StyledInput(
                                controller: _whatsappController,
                                hint: '07XXXXXXXXX',
                                keyboardType: TextInputType.phone,
                                prefixIcon: Icons.chat_rounded,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'الموقع والدوام',
                      badge: 'مطلوب',
                      child: Column(
                        children: [
                          _LabeledField(
                            label: 'العنوان',
                            required: true,
                            child: _StyledInput(
                              controller: _addressController,
                              hint: 'الحي، المنطقة، أقرب نقطة دالة',
                              validator: (v) => (v ?? '').trim().isEmpty
                                  ? 'أدخل العنوان'
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _LabeledField(
                            label: 'ساعات العمل',
                            required: true,
                            child: Row(
                              children: [
                                Expanded(
                                  child: _StyledInput(
                                    controller: _openTimeController,
                                    hint: '08:00',
                                    validator: (v) => (v ?? '').trim().isEmpty
                                        ? 'مطلوب'
                                        : null,
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8),
                                  child: Text(
                                    'إلى',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      color: _muted,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _StyledInput(
                                    controller: _closeTimeController,
                                    hint: '18:00',
                                    validator: (v) => (v ?? '').trim().isEmpty
                                        ? 'مطلوب'
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'الصور',
                      badge: 'مطلوب',
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _AvatarUploadSlot(
                            imageUrl: _profileImageUrl,
                            onTap: _pickProfileImage,
                            onRemove: _removeProfileImage,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'صورتك الشخصية',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'تظهر في بطاقتك داخل دليل المهنيين — يُفضّل صورة واضحة ووجهك أو شعار نشاطك.',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    height: 1.5,
                                    color: _muted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: _pickProfileImage,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    backgroundColor:
                                        AppColors.primary.withValues(alpha: 0.08),
                                    foregroundColor: AppColors.primary,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: Text(
                                    (_profileImageUrl ?? '').isNotEmpty
                                        ? 'تغيير الصورة'
                                        : 'إضافة صورة',
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'نماذج أعمال',
                      badge: 'اختياري — حتى 4',
                      badgeOptional: true,
                      child: _WorkSamplesRow(
                        samples: _workSamples,
                        onAdd: _workSamples.length < 4 ? _pickWorkSample : null,
                        onRemove: (index) =>
                            setState(() => _workSamples.removeAt(index)),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            _FooterCta(
              label: _ctaLabel,
              saving: _saving,
              bottomInset: bottomInset,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _FormHeader extends StatelessWidget {
  final String title;
  final String professionLabel;
  final VoidCallback? onBack;

  const _FormHeader({
    required this.title,
    required this.professionLabel,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(14, top + 8, 14, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onBack,
                  borderRadius: BorderRadius.circular(14),
                  child: Ink(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white24),
                      color: Colors.white12,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 42),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      colors: [AppColors.primaryDark, AppColors.primary],
                    ),
                  ),
                  child: const Icon(
                    Icons.engineering_rounded,
                    size: 18,
                    color: Color(0xFF1A1200),
                  ),
                ),
                const SizedBox(width: 8),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                    children: [
                      const TextSpan(text: 'التخصص: '),
                      TextSpan(
                        text: professionLabel,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 4),
            child: Text(
              'املأ بياناتك — سيُراجع الملف ثم يظهر في دليل المهنيين',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                height: 1.55,
                fontWeight: FontWeight.w600,
                color: Colors.white70,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  final int activeCount;

  const _ProgressDots({required this.activeCount});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(3, (index) {
        final active = index < activeCount;
        return Container(
          width: 28,
          height: 4,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: active
                ? const LinearGradient(
                    colors: [AppColors.primary, AppColors.accent],
                  )
                : null,
            color: active ? null : const Color(0xFFE4EAEC),
          ),
        );
      }),
    );
  }
}

class _HintBanner extends StatelessWidget {
  final String text;

  const _HintBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.08)),
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.08),
            AppColors.accent.withValues(alpha: 0.1),
          ],
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12.5,
          height: 1.55,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String badge;
  final bool badgeOptional;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.badge,
    required this.child,
    this.badgeOptional = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeOptional
                      ? AppColors.accent.withValues(alpha: 0.14)
                      : AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: badgeOptional
                        ? const Color(0xFF9A6400)
                        : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _ProfessionPill extends StatelessWidget {
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool locked;

  const _ProfessionPill({
    required this.label,
    this.onTap,
    this.subtitle,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.handyman_rounded,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
                Text(
                  locked
                      ? 'من القسم الذي دخلت منه'
                      : (subtitle ?? 'يمكنك تغيير التخصص إن لزم'),
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                    color: Color(0xFF6B7C80),
                  ),
                ),
              ],
            ),
          ),
          if (!locked)
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Color(0xFF6B7C80),
            ),
        ],
      ),
    );

    final decoration = BoxDecoration(
      color: const Color(0xFFF7F8FC),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
    );

    if (locked || onTap == null) {
      return DecoratedBox(decoration: decoration, child: content);
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(decoration: decoration, child: content),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final bool required;
  final bool optional;
  final Widget child;

  const _LabeledField({
    required this.label,
    required this.child,
    this.required = false,
    this.optional = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF6B7C80),
              ),
            ),
            if (required)
              const Text(
                ' *',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  color: AppColors.error,
                ),
              ),
            if (optional) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'اختياري',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF9A6400),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 7),
        child,
      ],
    );
  }
}

class _StyledInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final IconData? prefixIcon;
  final String? Function(String?)? validator;

  const _StyledInput({
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.prefixIcon,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      validator: validator,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w700,
        fontSize: 14.5,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w600,
          color: const Color(0xFF6B7C80).withValues(alpha: 0.75),
        ),
        filled: true,
        fillColor: const Color(0xFFF7F8FC),
        contentPadding: EdgeInsets.fromLTRB(
          prefixIcon != null ? 40 : 14,
          13,
          14,
          13,
        ),
        prefixIcon: prefixIcon == null
            ? null
            : Padding(
                padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
                child: Icon(prefixIcon, size: 18, color: AppColors.primary),
              ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.35),
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.error),
        ),
      ),
    );
  }
}

class _AvatarUploadSlot extends StatelessWidget {
  final String? imageUrl;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  const _AvatarUploadSlot({
    required this.imageUrl,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = (imageUrl ?? '').trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: hasImage
                  ? AppColors.accent.withValues(alpha: 0.45)
                  : AppColors.primary.withValues(alpha: 0.28),
              width: 2,
            ),
            gradient: hasImage
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A6D7A), AppColors.primaryDark],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.04),
                      AppColors.accent.withValues(alpha: 0.06),
                    ],
                  ),
          ),
          child: hasImage
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: AppImage(imageData: imageUrl!, fit: BoxFit.cover),
                    ),
                    if (onRemove != null)
                      Positioned(
                        top: 4,
                        left: 4,
                        child: ImageRemoveButton(
                          onRemove: onRemove!,
                          padding: 5,
                          iconSize: 14,
                        ),
                      ),
                  ],
                )
              : Center(
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _WorkSamplesRow extends StatelessWidget {
  final List<String> samples;
  final VoidCallback? onAdd;
  final void Function(int index) onRemove;

  const _WorkSamplesRow({
    required this.samples,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final slots = <Widget>[
      for (var i = 0; i < samples.length; i++)
        _SampleTile(
          imageUrl: samples[i],
          onRemove: () => onRemove(i),
        ),
      if (samples.length < 4)
        _SampleTile(onTap: onAdd, empty: true),
    ];

    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: slots.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, index) => slots[index],
      ),
    );
  }
}

class _SampleTile extends StatelessWidget {
  final String? imageUrl;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final bool empty;

  const _SampleTile({
    this.imageUrl,
    this.onTap,
    this.onRemove,
    this.empty = false,
  });

  @override
  Widget build(BuildContext context) {
    final filled = (imageUrl ?? '').trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: filled
                  ? AppColors.primary.withValues(alpha: 0.15)
                  : AppColors.primary.withValues(alpha: 0.25),
              width: 1.5,
            ),
            gradient: filled
                ? null
                : const LinearGradient(
                    colors: [Color(0xFFF7F8FC), Color(0xFFF7F8FC)],
                  ),
            color: filled ? null : const Color(0xFFF7F8FC),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (filled)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AppImage(imageData: imageUrl!, fit: BoxFit.cover),
                )
              else
                const Center(
                  child: Icon(
                    Icons.add_rounded,
                    color: AppColors.primary,
                    size: 26,
                  ),
                ),
              if (filled && onRemove != null)
                Positioned(
                  top: 4,
                  left: 4,
                  child: ImageRemoveButton(
                    onRemove: onRemove!,
                    padding: 4,
                    iconSize: 13,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FooterCta extends StatelessWidget {
  final String label;
  final bool saving;
  final double bottomInset;
  final VoidCallback onPressed;

  const _FooterCta({
    required this.label,
    required this.saving,
    required this.bottomInset,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(14, 12, 14, 14 + bottomInset),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.scaffold.withValues(alpha: 0),
            AppColors.scaffold.withValues(alpha: 0.92),
            AppColors.scaffold,
          ],
          stops: const [0, 0.35, 0.55],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: AppColors.primaryGradientLinear,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: saving ? null : onPressed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: const Color(0xFF1A1200),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF1A1200),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.check_rounded, size: 20),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'بالإرسال توافق على ظهور بيانات التواصل للزبائن بعد الموافقة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF6B7C80),
            ),
          ),
        ],
      ),
    );
  }
}
