import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/location_picker_screen.dart';

/// نموذج نشر/تعديل صيدلية من حساب الزبون.
class CustomerPharmacyFormScreen extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const CustomerPharmacyFormScreen({super.key, this.existing});

  @override
  State<CustomerPharmacyFormScreen> createState() =>
      _CustomerPharmacyFormScreenState();
}

class _CustomerPharmacyFormScreenState extends State<CustomerPharmacyFormScreen> {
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

  String? _coverImageUrl;
  String? _logoImageUrl;
  double? _latitude;
  double? _longitude;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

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
      _latitude = double.tryParse(existing['latitude']?.toString() ?? '');
      _longitude = double.tryParse(existing['longitude']?.toString() ?? '');
      final cover = (existing['cover_image_url']?.toString() ??
              existing['coverImageUrl']?.toString() ??
              '')
          .trim();
      if (cover.isNotEmpty) _coverImageUrl = cover;
      final logo = (existing['logo_image_url']?.toString() ??
              existing['logoImageUrl']?.toString() ??
              existing['profile_image_base64']?.toString() ??
              '')
          .trim();
      if (logo.isNotEmpty) _logoImageUrl = logo;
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

  Future<void> _pickLogoImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    final provider = context.read<AppProvider>();
    final url = await provider.uploadImage(File(picked.path));
    if (url != null && mounted) setState(() => _logoImageUrl = url);
  }

  Future<void> _pickLocation() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'موقع الصيدلية',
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
    if (_coverImageUrl == null || _coverImageUrl!.trim().isEmpty) {
      _showError('أضف صورة واجهة الصيدلية.');
      return;
    }
    if (_logoImageUrl == null || _logoImageUrl!.trim().isEmpty) {
      _showError('أضف شعار الصيدلية.');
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
        'whatsapp': PhoneUtils.normalize(_whatsappController.text.trim()),
        'clinicPhone': PhoneUtils.normalize(_whatsappController.text.trim()),
        'address': _addressController.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'openTime': _openTimeController.text.trim(),
        'closeTime': _closeTimeController.text.trim(),
        'coverImageBase64': _coverImageUrl,
        'logoImageBase64': _logoImageUrl,
      };
      await SupabaseService.saveCustomerPharmacy(payload);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إرسال صيدليتك. ستظهر في قسم الصيدليات بعد موافقة الإدارة.',
            style: TextStyle(fontFamily: 'Cairo'),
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

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontFamily: 'Cairo', color: _muted, fontSize: 13),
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
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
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
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: AppColors.scaffold,
                foregroundColor: const Color(0xFF0F172A),
                title: Text(
                  _isEdit ? 'تعديل صيدليتك' : 'سجّل صيدليتك',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    const Text(
                      'أدخل بيانات الصيدلية وسيتم مراجعتها من الإدارة قبل الظهور للزبائن.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        height: 1.6,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'صورة الواجهة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ImagePickerBox(
                      imageUrl: _coverImageUrl,
                      label: 'أضف صورة الواجهة',
                      onTap: _pickCoverImage,
                      height: 160,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'الشعار',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ImagePickerBox(
                      imageUrl: _logoImageUrl,
                      label: 'أضف الشعار',
                      onTap: _pickLogoImage,
                      height: 110,
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _nameController,
                      style: const TextStyle(fontFamily: 'Cairo'),
                      decoration: _decoration('اسم الصيدلية'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _descController,
                      maxLines: 3,
                      style: const TextStyle(fontFamily: 'Cairo'),
                      decoration: _decoration('وصف مختصر (اختياري)'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _whatsappController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(fontFamily: 'Cairo'),
                      decoration: _decoration('واتساب / هاتف التواصل'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _addressController,
                      style: const TextStyle(fontFamily: 'Cairo'),
                      decoration: _decoration('العنوان'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _openTimeController,
                            style: const TextStyle(fontFamily: 'Cairo'),
                            decoration: _decoration('يفتح'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _closeTimeController,
                            style: const TextStyle(fontFamily: 'Cairo'),
                            decoration: _decoration('يغلق'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: _soft,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: _pickLocation,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _latitude != null
                                  ? AppColors.primary.withValues(alpha: 0.35)
                                  : _line,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                color: _latitude != null
                                    ? AppColors.primary
                                    : _muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _latitude != null
                                      ? 'تم تحديد الموقع'
                                      : 'تحديد الموقع على الخريطة',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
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
                                _isEdit ? 'حفظ التعديلات' : 'إرسال للمراجعة',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                ),
                              ),
                      ),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImagePickerBox extends StatelessWidget {
  final String? imageUrl;
  final String label;
  final VoidCallback onTap;
  final double height;

  const _ImagePickerBox({
    required this.imageUrl,
    required this.label,
    required this.onTap,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF7F9FA),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4EAEC)),
          ),
          clipBehavior: Clip.antiAlias,
          child: imageUrl != null && imageUrl!.trim().isNotEmpty
              ? AppImage(imageData: imageUrl, fit: BoxFit.cover)
              : Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add_a_photo_outlined,
                          color: Color(0xFF6B7C80)),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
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
