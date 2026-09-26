import 'dart:io';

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

/// نشر/تعديل إعلان بيع سيارة من حساب الزبون — Wizard من 4 خطوات.
class CustomerCarFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const CustomerCarFormScreen({super.key, this.existing});

  @override
  State<CustomerCarFormScreen> createState() => _CustomerCarFormScreenState();
}

class _CustomerCarFormScreenState extends State<CustomerCarFormScreen> {
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);
  static const Color _soft = Color(0xFFF7F9FA);
  static const int _totalSteps = 4;

  final _nameController = TextEditingController();
  final _locationController = TextEditingController();
  final _descController = TextEditingController();
  final _priceController = TextEditingController();
  final _yearController = TextEditingController();
  final _colorController = TextEditingController();
  final _phoneController = TextEditingController();

  String? _imageUrl;
  String _paymentMethod = 'نقداً';
  bool _saving = false;
  int _step = 0;

  bool get _isEdit => widget.existing != null;

  static const _stepMeta = [
    (
      title: 'صورة السيارة',
      hint: 'الخطوة 1 من 4 — أضف صورة واضحة للإعلان',
      next: 'التالي',
    ),
    (
      title: 'بيانات السيارة',
      hint: 'الخطوة 2 من 4 — النوع والمكان والوصف',
      next: 'التالي',
    ),
    (
      title: 'السعر والتفاصيل',
      hint: 'الخطوة 3 من 4 — السعر والسنة واللون وطريقة البيع',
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
          existing['name_ar']?.toString() ?? existing['nameAr']?.toString() ?? '';
      _locationController.text = existing['address']?.toString() ?? '';
      _descController.text =
          existing['description_plain']?.toString() ??
          _stripMeta(existing['description_ar']?.toString() ??
              existing['descriptionAr']?.toString() ??
              '');
      final price = existing['price'];
      _priceController.text = price == null ? '' : price.toString();
      _yearController.text =
          existing['car_year']?.toString() ?? existing['carYear']?.toString() ?? '';
      _colorController.text =
          existing['car_color']?.toString() ?? existing['carColor']?.toString() ?? '';
      final pay =
          (existing['payment_method'] ?? existing['paymentMethod'] ?? 'نقداً')
              .toString()
              .trim();
      _paymentMethod = pay.isEmpty ? 'نقداً' : pay;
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
      final authPhone = sessionPhone.isNotEmpty ? sessionPhone : profilePhone;
      if (_phoneController.text.trim().isEmpty && authPhone.isNotEmpty) {
        setState(() {
          _phoneController.text = PhoneUtils.toLocalDisplay(authPhone);
        });
      }
    });
  }

  String _stripMeta(String raw) {
    final lines = <String>[];
    for (final line in raw.split('\n')) {
      final t = line.trim();
      if (t.startsWith('السنة:') ||
          t.startsWith('اللون:') ||
          t.startsWith('طريقة البيع:')) {
        continue;
      }
      lines.add(line);
    }
    return lines.join('\n').trim();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    _descController.dispose();
    _priceController.dispose();
    _yearController.dispose();
    _colorController.dispose();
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

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg, style: const TextStyle(fontFamily: 'Cairo'))),
    );
  }

  bool _validateStep(int step) {
    switch (step) {
      case 0:
        if (_imageUrl == null || _imageUrl!.trim().isEmpty) {
          _showSnack('صورة السيارة مطلوبة');
          return false;
        }
        return true;
      case 1:
        if (_nameController.text.trim().isEmpty) {
          _showSnack('نوع السيارة مطلوب');
          return false;
        }
        if (_locationController.text.trim().isEmpty) {
          _showSnack('مكان السيارة مطلوب');
          return false;
        }
        return true;
      case 2:
        final price = int.tryParse(_priceController.text.trim());
        if (price == null || price <= 0) {
          _showSnack('أدخل سعر السيارة بالدولار');
          return false;
        }
        if (_yearController.text.trim().isEmpty) {
          _showSnack('أدخل موديل السيارة (السنة)');
          return false;
        }
        if (_colorController.text.trim().isEmpty) {
          _showSnack('أدخل لون السيارة');
          return false;
        }
        if (!PhoneUtils.isValidIraqiMobile(_phoneController.text.trim())) {
          _showSnack('رقم هاتف عراقي صحيح مطلوب (07XXXXXXXXX)');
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

  /// يحذف الصورة المرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeImage() => setState(() => _imageUrl = null);

  Future<void> _submit() async {
    if (!_validateStep(0) || !_validateStep(1) || !_validateStep(2)) return;
    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        if (_isEdit) 'id': widget.existing!['id'],
        'name_ar': _nameController.text.trim(),
        'name_en': _nameController.text.trim(),
        'description_ar': _descController.text.trim(),
        'price': int.parse(_priceController.text.trim()),
        'address': _locationController.text.trim(),
        'car_year': _yearController.text.trim(),
        'car_color': _colorController.text.trim(),
        'payment_method': _paymentMethod,
        'contact_phone': PhoneUtils.normalize(_phoneController.text.trim()),
        'image': _imageUrl,
        'image_url': _imageUrl,
      };
      if (_isEdit) {
        await SupabaseService.updateCustomerCarListing(payload);
      } else {
        await SupabaseService.saveCustomerCarListing(payload);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEdit
                ? 'تم حفظ التعديلات. ستظهر بعد موافقة الإدارة إن لزم.'
                : 'تم إرسال إعلان السيارة. سيظهر بعد موافقة الإدارة.',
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

  @override
  Widget build(BuildContext context) {
    final meta = _stepMeta[_step];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _saving ? null : _goBack,
                      icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEdit ? 'تعديل إعلان سيارة' : meta.title,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            meta.hint,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: List.generate(_totalSteps, (i) {
                    final active = i <= _step;
                    return Expanded(
                      child: Container(
                        height: 4,
                        margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                        decoration: BoxDecoration(
                          color: active ? AppColors.primary : _line,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: _buildStepBody(),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  12 + MediaQuery.paddingOf(context).bottom,
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _goNext,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            meta.next,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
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

  Widget _buildStepBody() {
    switch (_step) {
      case 0:
        return _imageStep();
      case 1:
        return _basicsStep();
      case 2:
        return _pricingStep();
      default:
        return _reviewStep();
    }
  }

  Widget _imageStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: _pickImage,
          child: Container(
            height: 220,
            decoration: BoxDecoration(
              color: _soft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _line),
            ),
            clipBehavior: Clip.antiAlias,
            child: _imageUrl == null || _imageUrl!.isEmpty
                ? const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_a_photo_outlined, size: 42, color: _muted),
                      SizedBox(height: 10),
                      Text(
                        'اضغط لإضافة صورة السيارة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                          color: _muted,
                        ),
                      ),
                    ],
                  )
                : Stack(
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
                        child: ImageRemoveButton(onRemove: _removeImage),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _pickImage,
          icon: const Icon(Icons.photo_library_outlined),
          label: Text(
            _imageUrl == null ? 'اختيار صورة' : 'تغيير الصورة',
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _basicsStep() {
    return Column(
      children: [
        _field('نوع السيارة', _nameController, hint: 'مثال: تويوتا كورولا'),
        const SizedBox(height: 12),
        _field('مكان السيارة', _locationController, hint: 'المدينة / المنطقة'),
        const SizedBox(height: 12),
        _field(
          'وصف إضافي (اختياري)',
          _descController,
          hint: 'الحالة، المسافة المقطوعة، الملاحظات…',
          maxLines: 4,
        ),
      ],
    );
  }

  Widget _pricingStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(
          'السعر (بالدولار \$)',
          _priceController,
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _field(
                'الموديل (السنة)',
                _yearController,
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: _field('اللون', _colorController)),
          ],
        ),
        const SizedBox(height: 12),
        const Align(
          alignment: Alignment.centerRight,
          child: Text(
            'طريقة البيع',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _payChip('نقداً')),
            const SizedBox(width: 8),
            Expanded(child: _payChip('أقساط')),
          ],
        ),
        const SizedBox(height: 12),
        _field(
          'رقم التواصل',
          _phoneController,
          keyboardType: TextInputType.phone,
          hint: '07XXXXXXXXX',
        ),
      ],
    );
  }

  Widget _payChip(String value) {
    final selected = _paymentMethod == value;
    return ChoiceChip(
      selected: selected,
      label: Text(
        value,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w800,
          color: selected ? Colors.white : const Color(0xFF1A1A1A),
        ),
      ),
      selectedColor: AppColors.primary,
      backgroundColor: _soft,
      onSelected: (_) => setState(() => _paymentMethod = value),
    );
  }

  Widget _reviewStep() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _soft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_imageUrl != null && _imageUrl!.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: AppImage(imageData: _imageUrl!, fit: BoxFit.cover),
              ),
            ),
          const SizedBox(height: 12),
          _reviewLine('النوع', _nameController.text.trim()),
          _reviewLine('المكان', _locationController.text.trim()),
          _reviewLine('السعر', '${_priceController.text.trim()} \$'),
          _reviewLine('السنة', _yearController.text.trim()),
          _reviewLine('اللون', _colorController.text.trim()),
          _reviewLine('طريقة البيع', _paymentMethod),
          _reviewLine('التواصل', _phoneController.text.trim()),
          if (_descController.text.trim().isNotEmpty)
            _reviewLine('الوصف', _descController.text.trim()),
          const SizedBox(height: 8),
          const Text(
            'سيُراجع الإعلان من الإدارة قبل ظهوره في «شراء سيارة».',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: _muted),
          ),
        ],
      ),
    );
  }

  Widget _reviewLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: _muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontFamily: 'Cairo', color: _muted),
            filled: true,
            fillColor: _soft,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
            ),
          ),
        ),
      ],
    );
  }
}
