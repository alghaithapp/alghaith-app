import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../providers/customer_provider_context.dart';

/// نموذج إنشاء/تعديل متجر التسوق من الخارج
class GlobalStoreFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const GlobalStoreFormScreen({super.key, this.existing});

  @override
  State<GlobalStoreFormScreen> createState() => _GlobalStoreFormScreenState();
}

class _GlobalStoreFormScreenState extends State<GlobalStoreFormScreen> {
  final _nameController = TextEditingController();
  final _nameEnController = TextEditingController();
  final _descController = TextEditingController();
  final _descEnController = TextEditingController();
  final _addressController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _phoneController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String? _coverImageUrl;
  String? _logoImageUrl;
  bool _isOpen = true;
  bool _saving = false;

  String _cleanPhone(String value) =>
      value.replaceAll(RegExp(r'\s+'), '').trim();

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _nameController.text = existing['store_name']?.toString() ??
          existing['storeName']?.toString() ??
          '';
      _nameEnController.text = existing['store_name_en']?.toString() ??
          existing['storeNameEn']?.toString() ??
          '';
      _descController.text = existing['description']?.toString() ?? '';
      _descEnController.text = existing['description_en']?.toString() ??
          existing['descriptionEn']?.toString() ??
          '';
      _addressController.text = existing['address']?.toString() ?? '';
      _whatsappController.text = _cleanPhone(
        existing['whatsapp']?.toString() ?? '',
      );
      _phoneController.text = _cleanPhone(
        existing['phone']?.toString() ?? '',
      );
      _coverImageUrl = existing['cover_image_url']?.toString() ??
          existing['coverImageUrl']?.toString() ??
          '';
      _logoImageUrl = existing['logo_image_url']?.toString() ??
          existing['logoImageUrl']?.toString() ??
          '';
      _isOpen = existing['is_open'] ?? existing['isOpen'] ?? true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.existing != null) return;
      final sessionPhone = (context.authProvider.authPhone ?? '').trim();
      final profilePhone = context.customerProvider.customerPhone.trim();
      final authPhone = sessionPhone.isNotEmpty ? sessionPhone : profilePhone;
      if (_phoneController.text.trim().isEmpty && authPhone.isNotEmpty) {
        setState(() {
          _phoneController.text = _cleanPhone(authPhone);
        });
      }
      if (_whatsappController.text.trim().isEmpty && authPhone.isNotEmpty) {
        setState(() {
          _whatsappController.text = _cleanPhone(authPhone);
        });
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameEnController.dispose();
    _descController.dispose();
    _descEnController.dispose();
    _addressController.dispose();
    _whatsappController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickCoverImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) {
      setState(() => _coverImageUrl = url);
    }
  }

  Future<void> _pickLogoImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) {
      setState(() => _logoImageUrl = url);
    }
  }

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeCoverImage() => setState(() => _coverImageUrl = null);

  void _removeLogoImage() => setState(() => _logoImageUrl = null);

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        if (widget.existing?['id'] != null) 'id': widget.existing!['id'],
        'store_name': _nameController.text.trim(),
        'store_name_en': _nameEnController.text.trim(),
        'description': _descController.text.trim(),
        'description_en': _descEnController.text.trim(),
        'address': _addressController.text.trim(),
        'whatsapp': _cleanPhone(_whatsappController.text),
        'phone': _cleanPhone(_phoneController.text),
        'cover_image_url': _coverImageUrl?.trim() ?? '',
        'logo_image_url': _logoImageUrl?.trim() ?? '',
        'is_open': _isOpen,
      };

      if (widget.existing != null) {
        await SupabaseService.updateCustomerGlobalStore(payload);
      } else {
        await SupabaseService.saveCustomerGlobalStore(payload);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم حفظ المتجر بنجاح.',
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
          isEdit ? 'تعديل المتجر' : 'إنشاء متجر جديد',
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
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF81C784)),
              ),
              child: const Text(
                'يُنشأ المتجر دون موافقة إدارية. بعد حفظه، اطلب توثيق رقم التواصل من لوحة الإدارة قبل إضافة المنتجات.',
                style: TextStyle(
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
              decoration: _decoration('اسم المتجر بالعربي *'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'أدخل اسم المتجر' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameEnController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('اسم المتجر بالإنجليزي'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descController,
              style: const TextStyle(fontFamily: 'Cairo'),
              maxLines: 3,
              decoration: _decoration('وصف المتجر بالعربي'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descEnController,
              style: const TextStyle(fontFamily: 'Cairo'),
              maxLines: 3,
              decoration: _decoration('وصف المتجر بالإنجليزي'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _addressController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('العنوان/الموقع'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _whatsappController,
              style: const TextStyle(fontFamily: 'Cairo'),
              keyboardType: TextInputType.phone,
              decoration: _decoration('واتساب التواصل *').copyWith(
                helperText: 'اكتب الرقم كما سيظهر للزبائن.',
                helperStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'أدخل رقم واتساب' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneController,
              style: const TextStyle(fontFamily: 'Cairo'),
              keyboardType: TextInputType.phone,
              decoration: _decoration('هاتف التواصل'),
            ),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text(
                'المتجر مفتوح لاستقبال تواصل الزبائن',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: const Text(
                'يمكنك إيقاف ظهور حالة المتجر دون حذفه.',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
              value: _isOpen,
              onChanged: (value) => setState(() => _isOpen = value),
            ),
            const SizedBox(height: 20),
            const Text(
              'صور المتجر',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _ImagePickerField(
                    label: 'صورة الغلاف',
                    imageUrl: _coverImageUrl,
                    onPick: _pickCoverImage,
                    onRemove: _removeCoverImage,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ImagePickerField(
                    label: 'الشعار',
                    imageUrl: _logoImageUrl,
                    onPick: _pickLogoImage,
                    onRemove: _removeLogoImage,
                  ),
                ),
              ],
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
                        isEdit ? 'حفظ التعديلات' : 'إنشاء المتجر',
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

class _ImagePickerField extends StatelessWidget {
  final String label;
  final String? imageUrl;
  final VoidCallback onPick;
  final VoidCallback? onRemove;

  const _ImagePickerField({
    required this.label,
    required this.imageUrl,
    required this.onPick,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    return GestureDetector(
      onTap: onPick,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE8EEF0)),
        ),
        clipBehavior: Clip.antiAlias,
        child: hasImage
            ? Stack(
                fit: StackFit.expand,
                children: [
                  AppImage(imageData: imageUrl!, fit: BoxFit.cover),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.edit_rounded,
                          size: 16, color: AppColors.primary),
                    ),
                  ),
                  if (onRemove != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: ImageRemoveButton(
                        onRemove: onRemove!,
                        padding: 4,
                        iconSize: 14,
                      ),
                    ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_photo_alternate_outlined, size: 28),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                  ),
                ],
              ),
      ),
    );
  }
}
