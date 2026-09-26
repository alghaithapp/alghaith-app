import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/food_venue_types.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/location_picker_screen.dart';

/// نموذج نشر/تعديل مطعم أو كافيه من حساب الزبون — يُحفظ عبر نفس
/// جداول المطاعم الحالية، ويظهر بعد موافقة الإدارة في قائمة المطاعم.
class CustomerRestaurantFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const CustomerRestaurantFormScreen({super.key, this.existing});

  @override
  State<CustomerRestaurantFormScreen> createState() =>
      _CustomerRestaurantFormScreenState();
}

class _CustomerRestaurantFormScreenState
    extends State<CustomerRestaurantFormScreen> {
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

  String? _venue;
  String? _cuisine;
  String? _coverImageUrl;
  double? _latitude;
  double? _longitude;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;
  bool get _isRestaurant => _venue == FoodVenueTypes.restaurants;
  bool get _isBakery => _venue == FoodVenueTypes.bakeries;
  bool get _isCafe => _venue == FoodVenueTypes.cafes;

  String get _formTitle {
    if (_isEdit) {
      if (_isRestaurant) return 'تعديل مطعمك';
      if (_isBakery) return 'تعديل المخبز';
      return 'تعديل كوفي الخاص بك';
    }
    if (_isRestaurant) return 'سجّل مطعمك';
    if (_isBakery) return 'سجّل مخبزاً';
    return 'سجّل كوفي الخاص بك';
  }

  String get _introKind {
    if (_isRestaurant) return 'مطعمك';
    if (_isBakery) return 'مخبزك';
    return 'كوفي الخاص بك';
  }

  String get _dataSectionTitle {
    if (_isRestaurant) return 'بيانات المطعم';
    if (_isBakery) return 'بيانات المخبز';
    return 'بيانات الكافيه';
  }

  String get _nameLabel {
    if (_isRestaurant) return 'اسم المطعم';
    if (_isBakery) return 'اسم المخبز';
    return 'اسم الكافيه';
  }

  String get _namePlaceholder {
    if (_isRestaurant) return 'مثال: مشويات أبو أحمد';
    if (_isBakery) return 'مثال: مخابز الريم';
    return 'مثال: كافيه الربيع';
  }

  String get _ctaLabel => _isEdit ? 'حفظ التعديلات' : 'إرسال للمراجعة';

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
      _openTimeController.text =
          existing['open_time']?.toString() ??
          existing['openTime']?.toString() ??
          '';
      _closeTimeController.text =
          existing['close_time']?.toString() ??
          existing['closeTime']?.toString() ??
          '';
      _venue = FoodVenueTypes.normalizeVenue(
        existing['restaurant_category']?.toString() ??
            existing['restaurantCategory']?.toString() ??
            '',
      );
      if (_venue == null || _venue!.isEmpty) {
        _venue = FoodVenueTypes.restaurants;
      }
      _cuisine = (existing['service_sub_category']?.toString() ??
              existing['serviceSubCategory']?.toString() ??
              '')
          .trim();
      if (_cuisine != null &&
          _cuisine!.isNotEmpty &&
          !FoodVenueTypes.restaurantCuisineOptions.contains(_cuisine)) {
        _cuisine = null;
      }
      _latitude = double.tryParse(existing['latitude']?.toString() ?? '');
      _longitude = double.tryParse(existing['longitude']?.toString() ?? '');
      final cover = (existing['cover_image_url']?.toString() ??
              existing['coverImageUrl']?.toString() ??
              '')
          .trim();
      if (cover.isNotEmpty) _coverImageUrl = cover;
    } else {
      _venue = FoodVenueTypes.restaurants;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final phone = context.authProvider.authPhone;
        final display = PhoneUtils.toLocalDisplay(phone ?? '');
        if (display.isNotEmpty && _whatsappController.text.trim().isEmpty) {
          setState(() => _whatsappController.text = display);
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

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeCoverImage() => setState(() => _coverImageUrl = null);

  Future<void> _pickLocation() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'حدّد الموقع على الخريطة',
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_venue == null) {
      _showError('اختر النوع (مطاعم أو كافيهات أو مخابز).');
      return;
    }
    if (_venue == FoodVenueTypes.restaurants) {
      final cuisine = _cuisine?.trim() ?? '';
      if (cuisine.isEmpty) {
        _showError('اختر تخصص المطبخ (مشويات أو وجبات سريعة).');
        return;
      }
    }
    if (_coverImageUrl == null || _coverImageUrl!.trim().isEmpty) {
      _showError('أضف صورة غلاف.');
      return;
    }
    if (_latitude == null || _longitude == null) {
      _showError('حدّد الموقع على الخريطة.');
      return;
    }

    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'name': _nameController.text.trim(),
        'store_name': _nameController.text.trim(),
        'description': _descController.text.trim(),
        'restaurantCategory': _venue,
        'restaurant_category': _venue,
        if (_venue == FoodVenueTypes.restaurants)
          'restaurantCuisine': _cuisine!.trim(),
        if (_venue == FoodVenueTypes.restaurants)
          'serviceSubCategory': _cuisine!.trim(),
        'whatsapp': PhoneUtils.normalize(_whatsappController.text.trim()),
        'address': _addressController.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'openTime': _openTimeController.text.trim(),
        'closeTime': _closeTimeController.text.trim(),
        'coverImageBase64': _coverImageUrl,
      };
      await SupabaseService.saveCustomerRestaurant(payload);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
              _isRestaurant
                  ? 'تم إرسال مطعمك. سيظهر في قسم المطاعم والكافيهات بعد موافقة الإدارة.'
                  : _isBakery
                      ? 'تم إرسال مخبزك. سيظهر ضمن المخابز والمعجنات بعد موافقة الإدارة.'
                      : 'تم إرسال كوفي الخاص بك. سيظهر في قسم المطاعم والكافيهات بعد موافقة الإدارة.',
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

  void _setVenue(String venue) {
    setState(() {
      _venue = venue;
      if (venue != FoodVenueTypes.restaurants) _cuisine = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        body: Form(
          key: _formKey,
          child: Column(
            children: [
              _FormHeader(
                title: _formTitle,
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                  children: [
                    _IntroBanner(kindLabel: _introKind),
                    const SizedBox(height: 14),
                    _SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _SectionTitle('النوع'),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _VenueOption(
                                  emoji: '🍽️',
                                  label: FoodVenueTypes.restaurantsDisplayAr,
                                  hint: 'وجبات وتوصيل',
                                  active: _venue == FoodVenueTypes.restaurants,
                                  onTap: () =>
                                      _setVenue(FoodVenueTypes.restaurants),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _VenueOption(
                                  emoji: '☕',
                                  label: FoodVenueTypes.cafesDisplayAr,
                                  hint: 'مشروبات وضيافة',
                                  active: _venue == FoodVenueTypes.cafes,
                                  onTap: () => _setVenue(FoodVenueTypes.cafes),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _VenueOption(
                                  emoji: '🥖',
                                  label: 'مخابز',
                                  hint: 'معجنات وطازج',
                                  active: _venue == FoodVenueTypes.bakeries,
                                  onTap: () =>
                                      _setVenue(FoodVenueTypes.bakeries),
                                ),
                              ),
                            ],
                          ),
                          if (_isRestaurant) ...[
                            const SizedBox(height: 12),
                            const _SectionTitle('المطبخ'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final cuisine
                                    in FoodVenueTypes.restaurantCuisineOptions)
                                  _CuisineChip(
                                    label: cuisine,
                                    active: _cuisine == cuisine,
                                    onTap: () =>
                                        setState(() => _cuisine = cuisine),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _SectionTitle('صورة الغلاف'),
                          const SizedBox(height: 10),
                          RemovableImageField(
                            imageRef: _coverImageUrl,
                            onRemove: _removeCoverImage,
                            child: _CoverPicker(
                              imageUrl: _coverImageUrl,
                              onTap: _pickCoverImage,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionTitle(_dataSectionTitle),
                          const SizedBox(height: 10),
                          _LabeledField(
                            label: _nameLabel,
                            child: TextFormField(
                              controller: _nameController,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: _fieldDecoration(_namePlaceholder),
                              validator: (value) => (value ?? '').trim().isEmpty
                                  ? 'أدخل الاسم'
                                  : null,
                            ),
                          ),
                          _LabeledField(
                            label: 'نبذة مختصرة (اختياري)',
                            child: TextFormField(
                              controller: _descController,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 3,
                              decoration: _fieldDecoration(
                                _isRestaurant
                                    ? 'عرّف الزبائن بمطبختك أو أجواء المكان'
                                    : 'عرّف الزبائن بمشروباتك أو أجواء الكافيه',
                              ),
                            ),
                          ),
                          _LabeledField(
                            label: 'واتساب للتواصل',
                            child: TextFormField(
                              controller: _whatsappController,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w600,
                              ),
                              keyboardType: TextInputType.phone,
                              decoration: _fieldDecoration('07XX XXX XXXX'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _SectionTitle('الموقع والدوام'),
                          const SizedBox(height: 10),
                          _LabeledField(
                            label: 'العنوان',
                            child: TextFormField(
                              controller: _addressController,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: _fieldDecoration(
                                'المحافظة · المنطقة · أقرب نقطة دالة',
                              ),
                              validator: (value) => (value ?? '').trim().isEmpty
                                  ? 'أدخل العنوان'
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _MapRow(
                            hasLocation: _latitude != null,
                            onTap: _pickLocation,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _LabeledField(
                                  label: 'يفتح',
                                  child: TextFormField(
                                    controller: _openTimeController,
                                    readOnly: true,
                                    onTap: () => _pickTime(_openTimeController),
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: _fieldDecoration('09:00'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _LabeledField(
                                  label: 'يغلق',
                                  child: TextFormField(
                                    controller: _closeTimeController,
                                    readOnly: true,
                                    onTap: () => _pickTime(_closeTimeController),
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: _fieldDecoration('23:00'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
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
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 13,
        color: _muted.withValues(alpha: 0.85),
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: _soft,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _line, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _line, width: 1.5),
      ),
    );
  }

  Future<void> _pickTime(TextEditingController controller) async {
    final now = DateTime.now();
    final parts = controller.text.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.firstOrNull ?? '') ?? now.hour,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? now.minute,
      ),
    );
    if (picked == null || !mounted) return;
    controller.text =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
  }
}

class _FormHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onBack;

  const _FormHeader({required this.title, this.onBack});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryLight, AppColors.primaryDark],
        ),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onBack,
              borderRadius: BorderRadius.circular(12),
              child: Ink(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.white.withValues(alpha: 0.16),
                ),
                child: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.white,
                  size: 16,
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
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'يظهر بعد موافقة الإدارة في القسم',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.88),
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
  final String kindLabel;

  const _IntroBanner({required this.kindLabel});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.1)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: 0.08),
            AppColors.accent.withValues(alpha: 0.1),
          ],
        ),
      ),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12.8,
            height: 1.55,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B7C80),
          ),
          children: [
            const TextSpan(text: 'أدخل بيانات '),
            TextSpan(
              text: kindLabel,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            const TextSpan(
              text:
                  ' بدقة. بعد المراجعة يظهر للزبائن في قسم المطاعم والكافيهات وتبدأ باستقبال الطلبات.',
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final Widget child;

  const _SectionCard({required this.child});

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
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w900,
        fontSize: 14.5,
        color: AppColors.textPrimary,
      ),
    );
  }
}

class _VenueOption extends StatelessWidget {
  final String emoji;
  final String label;
  final String hint;
  final bool active;
  final VoidCallback onTap;

  const _VenueOption({
    required this.emoji,
    required this.label,
    required this.hint,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? AppColors.primary.withValues(alpha: 0.07)
          : const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? AppColors.primary : const Color(0xFFE4EAEC),
              width: 2,
            ),
          ),
          child: Column(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 24)),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: active ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                hint,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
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

class _CuisineChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _CuisineChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.primary : const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? AppColors.primary : const Color(0xFFE4EAEC),
              width: 1.5,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: active ? Colors.white : const Color(0xFF6B7C80),
            ),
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
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            height: 150,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.28),
                width: 1.5,
              ),
              gradient: hasImage
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.primary.withValues(alpha: 0.12),
                        AppColors.accent.withValues(alpha: 0.14),
                      ],
                    ),
              color: hasImage ? null : const Color(0xFFF7F9FA),
            ),
            child: hasImage
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    AppImage(imageData: imageUrl, fit: BoxFit.cover),
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'تغيير الصورة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        color: AppColors.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'أضف صورة غلاف',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'واجهة المحل أو طبق مميز',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B7C80),
                      ),
                    ),
                  ],
                ),
          ),
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const _LabeledField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFF6B7C80),
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _MapRow extends StatelessWidget {
  final bool hasLocation;
  final VoidCallback onTap;

  const _MapRow({required this.hasLocation, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasLocation
                  ? AppColors.primary.withValues(alpha: 0.35)
                  : const Color(0xFFE4EAEC),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primaryDark, AppColors.primaryLight],
                  ),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasLocation
                          ? 'تغيير الموقع على الخريطة'
                          : 'حدّد الموقع على الخريطة',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasLocation
                          ? 'تم تحديد الموقع — اضغط للتعديل'
                          : 'مطلوب لظهورك للزبائن القريبين',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B7C80),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 14,
                color: Color(0xFF6B7C80),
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
      padding: EdgeInsets.fromLTRB(14, 12, 14, 12 + bottomInset),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.scaffold.withValues(alpha: 0),
            AppColors.scaffold.withValues(alpha: 0.92),
            AppColors.scaffold,
          ],
          stops: const [0, 0.28, 0.55],
        ),
      ),
      child: SizedBox(
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [AppColors.primaryDark, AppColors.primary],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.38),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: saving ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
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
                      color: Colors.white,
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
