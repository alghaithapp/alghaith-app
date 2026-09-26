import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../providers/customer_provider_context.dart';

/// نموذج نشر منتج مستعمل من حساب الزبون (7 أيام بعد موافقة الأدمن).
class CustomerUsedFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const CustomerUsedFormScreen({super.key, this.existing});

  @override
  State<CustomerUsedFormScreen> createState() => _CustomerUsedFormScreenState();
}

class _CustomerUsedFormScreenState extends State<CustomerUsedFormScreen> {
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _priceController = TextEditingController();
  final _phoneController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String? _subCategoryId;
  String? _imageUrl;
  bool _saving = false;

  List<MarketplaceSubCategory> get _subs {
    final def = MarketplaceCatalog.find('used');
    return def?.subCategories ?? const [];
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _nameController.text =
          existing['name_ar']?.toString() ?? existing['nameAr']?.toString() ?? '';
      _descController.text = existing['description_ar']?.toString() ??
          existing['descriptionAr']?.toString() ??
          '';
      final price = existing['price'];
      _priceController.text = price == null ? '' : price.toString();
      final sub =
          (existing['sub_category'] ?? existing['subCategory'] ?? '').toString().trim();
      if (_subs.any((s) => s.id == sub)) {
        _subCategoryId = sub;
      }
      _imageUrl = ImageStorageService.normalizeImageRef(
        existing['image']?.toString() ?? existing['image_url']?.toString(),
      );
      final contact = (existing['contact_phone'] ??
              existing['action_label_en'] ??
              existing['phone'] ??
              '')
          .toString();
      _phoneController.text = PhoneUtils.toLocalDisplay(contact);
    } else if (_subs.isNotEmpty) {
      _subCategoryId = 'used_other';
      if (!_subs.any((s) => s.id == _subCategoryId)) {
        _subCategoryId = _subs.first.id;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.existing != null) return;
      final sessionPhone = (context.authProvider.authPhone ?? '').trim();
      final profilePhone = context.customerProvider.customerPhone.trim();
      final authPhone =
          sessionPhone.isNotEmpty ? sessionPhone : profilePhone;
      if (_phoneController.text.trim().isEmpty && authPhone.isNotEmpty) {
        setState(() {
          _phoneController.text = PhoneUtils.toLocalDisplay(authPhone);
        });
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _priceController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) {
      setState(() => _imageUrl = url);
    }
  }

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeImage() => setState(() => _imageUrl = null);

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final sub = _subCategoryId?.trim() ?? '';
    if (sub.isEmpty || !_subs.any((s) => s.id == sub)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اختر تصنيف المنتج المستعمل.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final name = _nameController.text.trim();
    final description = _descController.text.trim();
    final price = int.tryParse(_priceController.text.trim().replaceAll(',', ''));
    if (price == null || price < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أدخل سعراً صحيحاً.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final imageFields = ImageStorageService.productImageFields(_imageUrl);
      final contact = PhoneUtils.normalize(_phoneController.text);
      final publisherName = context.customerProvider.customerName.trim();
      final payload = <String, dynamic>{
        if (widget.existing?['id'] != null) 'id': widget.existing!['id'],
        'name_ar': name,
        'name_en': name,
        'description_ar': description,
        'description_en': description,
        'price': price,
        'sub_category': sub,
        'contact_phone': contact,
        if (publisherName.isNotEmpty) 'publisher_name': publisherName,
        ...imageFields,
      };

      if (widget.existing != null) {
        await SupabaseService.updateCustomerUsedListing(payload);
      } else {
        await SupabaseService.saveCustomerUsedListing(payload);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم الإرسال — يظهر بعد موافقة الإدارة لمدة 7 أيام.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      Navigator.of(context).pop(true);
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
    final isEdit = widget.existing != null;
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(
          isEdit ? 'تعديل الإعلان' : 'انشر منتجك المستعمل',
          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: const Text(
                'يظهر الإعلان 7 أيام بعد موافقة الإدارة ثم يُحذف تلقائياً.',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'التصنيف',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _subs.any((s) => s.id == _subCategoryId)
                  ? _subCategoryId
                  : null,
              items: _subs
                  .map(
                    (sub) => DropdownMenuItem<String>(
                      value: sub.id,
                      child: Text(
                        sub.titleAr,
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _subCategoryId = value);
              },
              validator: (value) {
                if (value == null || value.isEmpty) return 'اختر التصنيف';
                return null;
              },
              decoration: _decoration('تصنيف المنتج المستعمل'),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('عنوان الإعلان'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'أدخل عنوان الإعلان' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descController,
              style: const TextStyle(fontFamily: 'Cairo'),
              maxLines: 4,
              decoration: _decoration('الوصف'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _priceController,
              style: const TextStyle(fontFamily: 'Cairo'),
              keyboardType: TextInputType.number,
              decoration: _decoration('السعر (د.ع)'),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'أدخل السعر';
                if (int.tryParse(v.trim().replaceAll(',', '')) == null) {
                  return 'سعر غير صالح';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneController,
              style: const TextStyle(fontFamily: 'Cairo'),
              keyboardType: TextInputType.phone,
              decoration: _decoration('هاتف التواصل'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'أدخل هاتف التواصل' : null,
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _saving ? null : _pickImage,
              child: Container(
                height: 160,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE8EEF0)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _imageUrl != null && _imageUrl!.isNotEmpty
                    ? Stack(
                        children: [
                          Positioned.fill(
                            child: AppImage(
                              imageData: _imageUrl!,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 8,
                            left: 8,
                            child:
                                ImageRemoveButton(onRemove: _removeImage),
                          ),
                        ],
                      )
                    : const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_photo_alternate_outlined, size: 36),
                          SizedBox(height: 8),
                          Text(
                            'أضف صورة للمنتج',
                            style: TextStyle(fontFamily: 'Cairo'),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _saving
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : Text(
                        isEdit ? 'حفظ التعديل' : 'إرسال للمراجعة',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontFamily: 'Cairo'),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
      ),
    );
  }
}
