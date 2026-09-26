import 'dart:io';

import 'package:flutter/material.dart';

import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/location_picker_screen.dart';

/// نموذج نشر منتج تسوق من حساب الزبون — تصميم مطابق لموكاب
/// `mockups/shopping-product-publish-form`.
class CustomerShoppingProductFormScreen extends StatefulWidget {
  const CustomerShoppingProductFormScreen({
    super.key,
    required this.subCategoryId,
    this.subCategoryTitleAr,
    this.existing,
  });

  final String subCategoryId;
  final String? subCategoryTitleAr;
  final Map<String, dynamic>? existing;

  @override
  State<CustomerShoppingProductFormScreen> createState() =>
      _CustomerShoppingProductFormScreenState();
}

class _CustomerShoppingProductFormScreenState
    extends State<CustomerShoppingProductFormScreen> {
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);
  static const Color _soft = Color(0xFFF7F9FA);

  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();
  final _storeNameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String? _imageUrl;
  File? _imageFile;
  double? _lat;
  double? _lng;
  bool _saving = false;
  bool _needsStoreSetup = false;
  bool _checkingStore = true;

  bool get _isEdit => widget.existing != null;

  String get _sectionTitle {
    final titled = widget.subCategoryTitleAr?.trim() ?? '';
    if (titled.isNotEmpty) return titled;
    return widget.subCategoryId;
  }

  bool get _hasImage =>
      _imageFile != null || (_imageUrl != null && _imageUrl!.trim().isNotEmpty);

  bool get _hasLocation => _lat != null && _lng != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _nameCtrl.text =
          existing['name_ar']?.toString() ?? existing['nameAr']?.toString() ?? '';
      _descCtrl.text = existing['description_ar']?.toString() ??
          existing['descriptionAr']?.toString() ??
          '';
      _priceCtrl.text = existing['price']?.toString() ?? '';
      _stockCtrl.text = existing['stock_quantity']?.toString() ??
          existing['stockQuantity']?.toString() ??
          '';
      _imageUrl = ImageStorageService.normalizeImageRef(
        existing['image']?.toString() ?? existing['image_url']?.toString(),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkStore());
  }

  Future<void> _checkStore() async {
    try {
      final has = await SupabaseService.hasMyShoppingStore();
      if (!mounted) return;
      setState(() {
        _needsStoreSetup = !has;
        _checkingStore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _needsStoreSetup = true;
        _checkingStore = false;
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    _storeNameCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w600,
        color: Color(0xFF9AA8AB),
        fontSize: 14,
      ),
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
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (file == null) return;
    setState(() {
      _imageFile = File(file.path);
      _imageUrl = null;
    });
  }

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeImage() {
    setState(() {
      _imageFile = null;
      _imageUrl = null;
    });
  }

  Future<void> _pickLocation() async {
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'حدّد موقع المتجر على الخريطة',
          initialLatitude: _lat,
          initialLongitude: _lng,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _lat = result.latitude;
      _lng = result.longitude;
      if (result.address.trim().isNotEmpty) {
        _addressCtrl.text = result.address.trim();
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_needsStoreSetup) {
      if (_storeNameCtrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'أدخل اسم المتجر',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
      if (_addressCtrl.text.trim().isEmpty || !_hasLocation) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'حدد عنوان وموقع المتجر على الخريطة',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      String? imageRef = _imageUrl;
      if (_imageFile != null) {
        imageRef = await ImageStorageService.uploadImageFile(_imageFile!);
      }

      final payload = <String, dynamic>{
        if (widget.existing != null) 'id': widget.existing!['id'],
        'name_ar': _nameCtrl.text.trim(),
        'description_ar': _descCtrl.text.trim(),
        'price': int.tryParse(_priceCtrl.text.trim().replaceAll(',', '')) ?? 0,
        'sub_category': widget.subCategoryId,
        'section_id': 'general',
        if (_stockCtrl.text.trim().isNotEmpty)
          'stock_quantity':
              int.tryParse(_stockCtrl.text.trim().replaceAll(',', '')),
        if (imageRef != null && imageRef.isNotEmpty) 'image': imageRef,
        if (_needsStoreSetup) ...{
          'store_name': _storeNameCtrl.text.trim(),
          'store_address': _addressCtrl.text.trim(),
          'latitude': _lat,
          'longitude': _lng,
        },
      };

      if (widget.existing != null) {
        await SupabaseService.updateCustomerShoppingProduct(payload);
      } else {
        await SupabaseService.saveCustomerShoppingProduct(payload);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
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
                title: _isEdit ? 'تعديل المنتج' : 'انشر منتجك',
                subtitle: 'قسم $_sectionTitle',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: _checkingStore
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                        children: [
                          const _IntroBanner(),
                          const SizedBox(height: 12),
                          _SectionBadge(label: 'القسم: $_sectionTitle'),
                          const SizedBox(height: 14),
                          if (_needsStoreSetup) ...[
                            _SectionCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _SectionTitle(
                                    'بيانات المتجر',
                                    hintPill: 'أول مرة',
                                  ),
                                  const SizedBox(height: 10),
                                  _LabeledField(
                                    label: 'اسم المتجر',
                                    child: TextFormField(
                                      controller: _storeNameCtrl,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w600,
                                      ),
                                      decoration: _fieldDecoration(
                                        'مثال: بقالة أبو علي',
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty)
                                              ? 'مطلوب'
                                              : null,
                                    ),
                                  ),
                                  _LabeledField(
                                    label: 'العنوان',
                                    child: TextFormField(
                                      controller: _addressCtrl,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w600,
                                      ),
                                      decoration: _fieldDecoration(
                                        'المحافظة · المنطقة · أقرب نقطة دالة',
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty)
                                              ? 'مطلوب'
                                              : null,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  _MapRow(
                                    hasLocation: _hasLocation,
                                    addressHint: _addressCtrl.text.trim(),
                                    onTap: _pickLocation,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          _SectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const _SectionTitle('صورة المنتج'),
                                const SizedBox(height: 10),
                                _ProductImagePicker(
                                  imageFile: _imageFile,
                                  imageUrl: _imageUrl,
                                  hasImage: _hasImage,
                                  onTap: _pickImage,
                                  onRemove: _removeImage,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _SectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const _SectionTitle('تفاصيل المنتج'),
                                const SizedBox(height: 10),
                                _LabeledField(
                                  label: 'اسم المنتج',
                                  child: TextFormField(
                                    controller: _nameCtrl,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: _fieldDecoration(
                                      'مثال: رز بسمتي ٥ كغ',
                                    ),
                                    validator: (v) =>
                                        (v == null || v.trim().isEmpty)
                                            ? 'أدخل اسم المنتج'
                                            : null,
                                  ),
                                ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 12,
                                      child: _LabeledField(
                                        label: 'السعر',
                                        child: TextFormField(
                                          controller: _priceCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontWeight: FontWeight.w600,
                                          ),
                                          decoration: _fieldDecoration(
                                            'مثال: 12500',
                                          ).copyWith(
                                            suffixText: 'د.ع',
                                            suffixStyle: const TextStyle(
                                              fontFamily: 'Cairo',
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                              color: _muted,
                                            ),
                                          ),
                                          validator: (v) {
                                            final n = int.tryParse(
                                              (v ?? '').replaceAll(',', ''),
                                            );
                                            if (n == null || n < 0) {
                                              return 'أدخل سعراً صالحاً';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 8,
                                      child: _LabeledField(
                                        label: 'الكمية',
                                        optional: true,
                                        child: TextFormField(
                                          controller: _stockCtrl,
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontWeight: FontWeight.w600,
                                          ),
                                          decoration: _fieldDecoration(
                                            'مثال: 10',
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                _LabeledField(
                                  label: 'الوصف',
                                  child: TextFormField(
                                    controller: _descCtrl,
                                    maxLines: 3,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: _fieldDecoration(
                                      'اكتب وصفاً مختصراً يساعد الزبون على اختيار المنتج',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
              _FooterCta(
                label: _isEdit ? 'حفظ التعديلات' : 'حفظ المنتج',
                saving: _saving,
                bottomInset: bottomInset,
                onPressed: _checkingStore ? null : _save,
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
  final VoidCallback? onBack;

  const _FormHeader({
    required this.title,
    required this.subtitle,
    this.onBack,
  });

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
                  subtitle,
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
  const _IntroBanner();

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
      child: const Text.rich(
        TextSpan(
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12.8,
            height: 1.55,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B7C80),
          ),
          children: [
            TextSpan(text: 'أضف '),
            TextSpan(
              text: 'منتجك',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            TextSpan(
              text:
                  ' ليظهر للزبائن في هذا القسم. أكمل بيانات المتجر مرة واحدة ثم أضف منتجاتك بسهولة.',
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionBadge extends StatelessWidget {
  final String label;

  const _SectionBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.16),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.lock_rounded,
                size: 12,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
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
  final String? hintPill;

  const _SectionTitle(this.text, {this.hintPill});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          text,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w900,
            fontSize: 14.5,
            color: AppColors.textPrimary,
          ),
        ),
        if (hintPill != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              hintPill!,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: AppColors.accentDark,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final bool optional;
  final Widget child;

  const _LabeledField({
    required this.label,
    required this.child,
    this.optional = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Color(0xFF6B7C80),
              ),
              children: [
                TextSpan(text: label),
                if (optional)
                  const TextSpan(
                    text: ' (اختياري)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF9AA8AB),
                    ),
                  ),
              ],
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
  final String addressHint;
  final VoidCallback onTap;

  const _MapRow({
    required this.hasLocation,
    required this.addressHint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: hasLocation
          ? const Color(0xFF1B8A5A).withValues(alpha: 0.06)
          : const Color(0xFFF7F9FA),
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
                  ? const Color(0xFF1B8A5A).withValues(alpha: 0.35)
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
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: hasLocation
                        ? const [Color(0xFF157A4E), Color(0xFF1B8A5A)]
                        : const [
                            AppColors.primaryDark,
                            AppColors.primaryLight,
                          ],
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
                          ? 'تم تحديد الموقع'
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
                          ? (addressHint.isNotEmpty
                              ? '$addressHint — اضغط للتغيير'
                              : 'تم حفظ الموقع — اضغط للتغيير')
                          : 'غير محدد — مطلوب لظهورك للقريبين',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: hasLocation
                            ? const Color(0xFF1B8A5A)
                            : const Color(0xFF6B7C80),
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

class _ProductImagePicker extends StatelessWidget {
  final File? imageFile;
  final String? imageUrl;
  final bool hasImage;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  const _ProductImagePicker({
    required this.imageFile,
    required this.imageUrl,
    required this.hasImage,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          height: 168,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: hasImage
                  ? AppColors.primary
                  : AppColors.primary.withValues(alpha: 0.28),
              width: 1.5,
              style: hasImage ? BorderStyle.solid : BorderStyle.solid,
            ),
            gradient: hasImage
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.12),
                      AppColors.accent.withValues(alpha: 0.14),
                      const Color(0xFFF7F9FA),
                    ],
                  ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: hasImage
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      if (imageFile != null)
                        Image.file(imageFile!, fit: BoxFit.cover)
                      else
                        AppImage(
                          imageData: imageUrl,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                        ),
                      Positioned(
                        bottom: 10,
                        right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Text(
                            'تم اختيار صورة',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                      if (onRemove != null)
                        Positioned(
                          top: 10,
                          left: 10,
                          child: ImageRemoveButton(onRemove: onRemove!),
                        ),
                    ],
                  )
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.add_photo_alternate_outlined,
                            color: AppColors.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'إضافة صورة المنتج',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'صورة واضحة للمنتج تظهر للزبائن',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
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

class _FooterCta extends StatelessWidget {
  final String label;
  final bool saving;
  final double bottomInset;
  final VoidCallback? onPressed;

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
            gradient: AppColors.primaryGradientLinear,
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
              disabledBackgroundColor: Colors.transparent,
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
