import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers/app_provider.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';

/// نشر أو تعديل منتج داخل متجر «التسوق من الخارج».
/// المنتج يحتاج موافقة الإدارة قبل أن يظهر للزبائن.
class GlobalStoreProductFormScreen extends StatefulWidget {
  final String storeId;
  final String storeName;
  final Map<String, dynamic>? existing;

  const GlobalStoreProductFormScreen({
    super.key,
    required this.storeId,
    required this.storeName,
    this.existing,
  });

  @override
  State<GlobalStoreProductFormScreen> createState() =>
      _GlobalStoreProductFormScreenState();
}

class _GlobalStoreProductFormScreenState
    extends State<GlobalStoreProductFormScreen> {
  final _nameController = TextEditingController();
  final _nameEnController = TextEditingController();
  final _descController = TextEditingController();
  final _descEnController = TextEditingController();
  final _priceController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String? _imageUrl;
  late bool _isAvailable;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _isAvailable = existing == null ||
        (existing['isAvailable'] ?? existing['is_available'] ?? true) == true;
    if (existing == null) return;

    _nameController.text =
        (existing['name_ar'] ?? existing['nameAr'] ?? '').toString();
    _nameEnController.text =
        (existing['name_en'] ?? existing['nameEn'] ?? '').toString();
    _descController.text =
        (existing['description_ar'] ?? existing['descriptionAr'] ?? '')
            .toString();
    _descEnController.text =
        (existing['description_en'] ?? existing['descriptionEn'] ?? '')
            .toString();
    _priceController.text = (existing['price'] ?? '').toString();
    _imageUrl = (existing['image'] ?? existing['image_url'] ?? '').toString();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameEnController.dispose();
    _descController.dispose();
    _descEnController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_saving) return;
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final url =
        await context.read<AppProvider>().uploadImage(File(picked.path));
    if (url != null && mounted) setState(() => _imageUrl = url);
  }

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeImage() => setState(() => _imageUrl = null);

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final nameAr = _nameController.text.trim();
      final nameEn = _nameEnController.text.trim();
      final descriptionAr = _descController.text.trim();
      final descriptionEn = _descEnController.text.trim();
      final payload = <String, dynamic>{
        if (widget.existing != null) 'id': widget.existing!['id'],
        'store_id': widget.storeId,
        'name_ar': nameAr,
        'name_en': nameEn.isEmpty ? nameAr : nameEn,
        'description_ar': descriptionAr,
        'description_en': descriptionEn.isEmpty ? descriptionAr : descriptionEn,
        'price': int.parse(_priceController.text.trim().replaceAll(',', '')),
        'is_available': _isAvailable,
        ...ImageStorageService.productImageFields(_imageUrl),
      };

      if (widget.existing == null) {
        await SupabaseService.saveGlobalStoreProduct(payload);
      } else {
        await SupabaseService.updateGlobalStoreProduct(payload);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.existing == null
                ? 'تم إرسال المنتج — سيظهر بعد موافقة الإدارة.'
                : 'تم حفظ التعديلات — المنتجات المعدّلة تعود للمراجعة.',
            style: const TextStyle(fontFamily: 'Cairo'),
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
          isEdit ? 'تعديل المنتج' : 'إضافة منتج جديد',
          style:
              const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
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
              child: Text(
                'سيظهر المنتج داخل متجر «${widget.storeName}» بعد موافقة الإدارة. '
                'يشتري الزبائن بالتواصل مع المتجر فقط، دون سلة أو توصيل عبر التطبيق.',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('اسم المنتج بالعربي *'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'أدخل اسم المنتج'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameEnController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('اسم المنتج بالإنجليزي'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descController,
              style: const TextStyle(fontFamily: 'Cairo'),
              maxLines: 4,
              decoration: _decoration('الوصف بالعربي'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descEnController,
              style: const TextStyle(fontFamily: 'Cairo'),
              maxLines: 4,
              decoration: _decoration('الوصف بالإنجليزي'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _priceController,
              style: const TextStyle(fontFamily: 'Cairo'),
              keyboardType: TextInputType.number,
              decoration: _decoration('السعر (د.ع) *'),
              validator: (value) {
                final raw = (value ?? '').trim().replaceAll(',', '');
                final price = int.tryParse(raw);
                if (raw.isEmpty || price == null || price < 0) {
                  return 'أدخل سعراً صحيحاً';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text(
                'إظهار المنتج في المتجر',
                style:
                    TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
              ),
              subtitle: const Text(
                'يمكنك إخفاؤه مؤقتاً دون حذفه.',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
              value: _isAvailable,
              onChanged: (value) => setState(() => _isAvailable = value),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _pickImage,
              child: Container(
                height: 170,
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
                          Text('أضف صورة للمنتج',
                              style: TextStyle(fontFamily: 'Cairo')),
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
                        isEdit ? 'حفظ التعديل' : 'إرسال المنتج للمراجعة',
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

  InputDecoration _decoration(String label) => InputDecoration(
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
