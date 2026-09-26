import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

/// نموذج نشر عرض من حساب الزبون (المدة يختارها المستخدم وتبدأ بعد موافقة الأدمن).
class CustomerOfferFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const CustomerOfferFormScreen({super.key, this.existing});

  @override
  State<CustomerOfferFormScreen> createState() =>
      _CustomerOfferFormScreenState();
}

class _CustomerOfferFormScreenState extends State<CustomerOfferFormScreen> {
  static const _durationOptions = [1, 3, 7, 14, 30];

  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _priceController = TextEditingController();
  final _phoneController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String _subCategory = 'discount';
  int _durationDays = 7;
  String? _imageUrl;
  bool _saving = false;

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
          (existing['sub_category'] ?? existing['subCategory'] ?? 'discount')
              .toString()
              .trim();
      _subCategory = sub == 'daily_deal' ? 'daily_deal' : 'discount';
      if (_subCategory == 'daily_deal') {
        _durationDays = 1;
      } else {
        final rawDays = existing['offer_duration_days'] ??
            existing['offerDurationDays'] ??
            existing['prep_minutes'] ??
            existing['prepMinutes'];
        final parsedDays = int.tryParse(rawDays?.toString() ?? '');
        if (parsedDays != null && _durationOptions.contains(parsedDays)) {
          _durationDays = parsedDays;
        }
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
      final durationDays =
          _subCategory == 'daily_deal' ? 1 : _durationDays;
      final payload = <String, dynamic>{
        if (widget.existing?['id'] != null) 'id': widget.existing!['id'],
        'name_ar': name,
        'name_en': name,
        'description_ar': description,
        'description_en': description,
        'price': price,
        'sub_category': _subCategory,
        'offer_duration_days': durationDays,
        'contact_phone': contact,
        if (publisherName.isNotEmpty) 'publisher_name': publisherName,
        ...imageFields,
      };

      if (widget.existing != null) {
        await SupabaseService.updateCustomerOffer(payload);
      } else {
        await SupabaseService.saveCustomerOffer(payload);
      }

      if (!mounted) return;
      final daysLabel =
          durationDays == 1 ? 'يوم واحد' : '$durationDays أيام';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم الإرسال — يظهر بعد موافقة الإدارة لمدة $daysLabel.',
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
          isEdit ? 'تعديل العرض' : 'انشر منتجك',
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
                'للخصم اختر مدة الظهور بالأيام. العرض اليومي يوم واحد فقط. يبدأ العدّ بعد موافقة الإدارة ثم يُحذف تلقائياً.',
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
              'نوع العرض',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _TypeChip(
                    label: 'خصم',
                    selected: _subCategory == 'discount',
                    onTap: () => setState(() => _subCategory = 'discount'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TypeChip(
                    label: 'عرض يومي',
                    selected: _subCategory == 'daily_deal',
                    onTap: () => setState(() {
                      _subCategory = 'daily_deal';
                      _durationDays = 1;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'مدة الظهور',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              value: _subCategory == 'daily_deal' ? 1 : _durationDays,
              items: (_subCategory == 'daily_deal'
                      ? const [1]
                      : _durationOptions)
                  .map(
                    (days) => DropdownMenuItem<int>(
                      value: days,
                      child: Text(
                        days == 1 ? 'يوم واحد' : '$days أيام',
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _subCategory == 'daily_deal'
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() => _durationDays = value);
                    },
              validator: (value) {
                if (value == null || value < 1) return 'حدد مدة الظهور';
                return null;
              },
              decoration: _decoration(
                _subCategory == 'daily_deal'
                    ? 'العرض اليومي يوم واحد فقط'
                    : 'كم يوم يبقى العرض؟',
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              style: const TextStyle(fontFamily: 'Cairo'),
              decoration: _decoration('عنوان العرض'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'أدخل عنوان العرض' : null,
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
                            'أضف صورة للعرض',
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

class _TypeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.primary,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : AppColors.primary,
          ),
        ),
      ),
    );
  }
}
