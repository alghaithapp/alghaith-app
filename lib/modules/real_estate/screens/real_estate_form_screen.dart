import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../modules/marketplace/providers/customer_provider_context.dart';
import '../../../services/cloudflare_service.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/product_video_player.dart';
import '../../../widgets/service_navigation_buttons.dart';

class RealEstateFormScreen extends StatefulWidget {
  final String mode;
  final ListItem? item;
  final String? initialSubCategoryId;

  const RealEstateFormScreen({
    super.key,
    required this.mode,
    this.item,
    this.initialSubCategoryId,
  });

  @override
  State<RealEstateFormScreen> createState() => _RealEstateFormScreenState();
}

class _RealEstateFormScreenState extends State<RealEstateFormScreen> {
  static const int _maxGalleryImages = 2;
  static const Color _soft = Color(0xFFF7F8FC);
  static const Color _muted = Color(0xFF6B7C80);
  static const Color _line = Color(0xFFE4EAEC);

  final _formKey = GlobalKey<FormState>();
  final _neighborhoodController = TextEditingController();
  final _facadeController = TextEditingController();
  final _floorsController = TextEditingController();
  final _areaController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();

  final List<String?> _galleryImages =
      List<String?>.filled(_maxGalleryImages, null);
  String? _selectedSubCategoryId;
  String? _imageValidationError;
  String? _videoUrl;
  bool _videoUploading = false;
  bool _isPublishing = false;
  late String _listingMode;

  @override
  void initState() {
    super.initState();
    _listingMode = widget.mode == 'rent' ? 'rent' : 'sell';
    final item = widget.item;
    _neighborhoodController.text =
        item?.neighborhood?.trim().isNotEmpty == true
            ? item!.neighborhood!.trim()
            : (item?.address?.trim() ?? '');
    _facadeController.text = item?.facade ?? '';
    _floorsController.text = item?.floorCount?.toString() ?? '';
    _areaController.text = item?.areaSquareMeter?.toString() ?? '';
    _priceController.text = item?.price.toString() ?? '';
    _descriptionController.text = item?.descriptionAr.trim() ?? '';
    _selectedSubCategoryId =
        item?.subCategory ?? widget.initialSubCategoryId ?? 'house';
    _videoUrl = item?.videoUrl?.trim().isNotEmpty == true
        ? item!.videoUrl!.trim()
        : null;

    final existingGallery = <String>[
      if (item?.galleryImagesBase64.isNotEmpty == true)
        ...item!.galleryImagesBase64,
      if ((item?.galleryImagesBase64.isEmpty ?? true) &&
          item?.imageBase64?.trim().isNotEmpty == true)
        item!.imageBase64!.trim(),
    ];
    for (var i = 0; i < _maxGalleryImages && i < existingGallery.length; i++) {
      _galleryImages[i] = existingGallery[i];
    }
  }

  @override
  void dispose() {
    _neighborhoodController.dispose();
    _facadeController.dispose();
    _floorsController.dispose();
    _areaController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  List<String> get _uploadedGalleryImages => _galleryImages
      .whereType<String>()
      .map((entry) => entry.trim())
      .where((entry) => entry.isNotEmpty)
      .toList();

  bool get _isRent => _listingMode == 'rent';
  bool get _isEdit => widget.item != null;

  String get _formTitle {
    if (_isEdit) return 'تعديل إعلان العقار';
    return _isRent ? 'إعلان عقار للإيجار' : 'إعلان عقار للبيع';
  }

  String get _hintText => _isRent
      ? 'أدخل تفاصيل الإيجار بدقة — يظهر الإعلان بعد موافقة الإدارة.'
      : 'املأ البيانات بدقة — يظهر الإعلان بعد موافقة الإدارة.';

  String get _priceLabel => _isRent ? 'بدل الإيجار (د.ع)' : 'السعر (د.ع)';

  String get _ctaLabel {
    if (_isEdit) return 'حفظ التعديل';
    return _isRent ? 'نشر إعلان الإيجار' : 'نشر العقار';
  }

  @override
  Widget build(BuildContext context) {
    final subCategories = DummyData.realEstateSubCategories;
    final selectedSubCategory = subCategories.firstWhere(
      (element) => element.id == _selectedSubCategoryId,
      orElse: () => subCategories.first,
    );

    return PopScope(
      canPop: !_isPublishing,
      child: CupertinoPageScaffold(
        backgroundColor: AppColors.scaffold,
        navigationBar: ServiceNavigationBar(title: _formTitle),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isPublishing) const LinearProgressIndicator(minHeight: 3),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                    children: [
                      if (!_isEdit) ...[
                        _ModeSwitch(
                          isRent: _isRent,
                          onChanged: (rent) {
                            setState(() {
                              _listingMode = rent ? 'rent' : 'sell';
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      _HintBanner(text: _hintText),
                      const SizedBox(height: 12),
                      _SectionCard(
                        title: 'نوع العقار',
                        badge: 'إلزامي',
                        child: GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: subCategories.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 2.15,
                          ),
                          itemBuilder: (context, index) {
                            final sub = subCategories[index];
                            final selected = sub.id == _selectedSubCategoryId;
                            return _TypeChip(
                              label: sub.titleAr,
                              selected: selected,
                              onTap: () => setState(
                                () => _selectedSubCategoryId = sub.id,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      _SectionCard(
                        title: 'تفاصيل العقار',
                        badge: 'إلزامي',
                        child: Column(
                          children: [
                            _buildField(
                              label: 'الحي / المنطقة',
                              controller: _neighborhoodController,
                              hint: 'مثال: الصويرة — حي الزهراء',
                              validator: (value) =>
                                  (value == null || value.trim().isEmpty)
                                      ? 'أدخل الحي'
                                      : null,
                            ),
                            _buildField(
                              label: 'الواجهة',
                              controller: _facadeController,
                              hint: 'مثال: جنوبية / على شارع 20م',
                              validator: (value) =>
                                  (value == null || value.trim().isEmpty)
                                      ? 'أدخل الواجهة'
                                      : null,
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildField(
                                    label: 'عدد النزال',
                                    controller: _floorsController,
                                    hint: '2',
                                    keyboardType: TextInputType.number,
                                    validator: (value) {
                                      final n =
                                          int.tryParse(value?.trim() ?? '');
                                      if (n == null || n < 0) {
                                        return 'أدخل عدداً صحيحاً';
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _buildField(
                                    label: 'المساحة (م²)',
                                    controller: _areaController,
                                    hint: '200',
                                    keyboardType: TextInputType.number,
                                    validator: (value) {
                                      final n =
                                          int.tryParse(value?.trim() ?? '');
                                      if (n == null || n <= 0) {
                                        return 'أدخل المساحة';
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                              ],
                            ),
                            _buildField(
                              label: _priceLabel,
                              controller: _priceController,
                              hint: 'مثال: 85000000',
                              keyboardType: TextInputType.number,
                              validator: (value) {
                                final n = int.tryParse(value?.trim() ?? '');
                                if (n == null || n < 0) {
                                  return 'أدخل سعراً صحيحاً';
                                }
                                return null;
                              },
                            ),
                            _buildField(
                              label: 'تفاصيل العقار',
                              controller: _descriptionController,
                              hint: 'اكتب وصفاً كاملاً للعقار: عدد الغرف، الحمامات، الحالة، الملاحق...',
                              maxLines: 4,
                              validator: (value) =>
                                  (value == null || value.trim().isEmpty)
                                      ? 'أدخل تفاصيل العقار'
                                      : value.trim().length < 10
                                          ? 'التفاصيل قصيرة جداً — اكتب وصفاً أوضح'
                                          : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _SectionCard(
                        title: 'الصور',
                        badge: 'صورة رئيسية إلزامية',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_imageValidationError != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  _imageValidationError!,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    color: AppColors.error,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 6,
                                  child: _buildImageSlot(
                                    index: 0,
                                    title: 'الصورة الرئيسية',
                                    subtitle: 'إلزامية',
                                    tall: true,
                                    requiredTag: true,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 5,
                                  child: _buildImageSlot(
                                    index: 1,
                                    title: 'صورة إضافية',
                                    subtitle: 'اختيارية',
                                    tall: false,
                                    requiredTag: false,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _SectionCard(
                        title: 'فيديو',
                        badge: 'اختياري',
                        badgeOptional: true,
                        child: Column(
                          children: [
                            if (_videoUrl != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: SizedBox(
                                  height: 180,
                                  width: double.infinity,
                                  child: ProductVideoPlayer(url: _videoUrl!),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            _VideoSlot(
                              hasVideo: _videoUrl != null,
                              uploading: _videoUploading,
                              onTap: _videoUploading ? null : _pickVideo,
                              onRemove: _videoUrl == null || _videoUploading
                                  ? null
                                  : () => setState(() => _videoUrl = null),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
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
                            onPressed: _isPublishing
                                ? null
                                : () =>
                                    _saveItem(context, selectedSubCategory),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _isPublishing
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _ctaLabel,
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
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickImage(int index) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _galleryImages[index] = base64Encode(bytes);
      _imageValidationError = null;
    });
  }

  /// يحذف صورة من معرض الصور ليتمكن المستخدم من اختيار صورة أخرى.
  void _removeImageAt(int index) {
    if (index < 0 || index >= _galleryImages.length) return;
    setState(() {
      _galleryImages[index] = null;
      _imageValidationError = null;
    });
  }

  Future<void> _pickVideo() async {
    final picked = await AppHelpers.pickVideo(context);
    if (picked == null) return;

    setState(() => _videoUploading = true);
    try {
      final file = File(picked.path);
      final size = await file.length();
      if (size > 40 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'حجم الفيديو كبير جداً. اختر مقطعاً أصغر من 40 ميغابايت.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
      final url = await CloudflareService.uploadFile(file, bucket: 'uploads');
      if (!mounted) return;
      if (url == null || url.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر رفع الفيديو. حاول مرة أخرى.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
      setState(() => _videoUrl = url.trim());
    } finally {
      if (mounted) setState(() => _videoUploading = false);
    }
  }

  Future<void> _saveItem(
    BuildContext context,
    ServiceCategory selectedSubCategory,
  ) async {
    if (_isPublishing) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final gallery = _uploadedGalleryImages;
    if (_galleryImages[0] == null || _galleryImages[0]!.trim().isEmpty) {
      setState(() {
        _imageValidationError = 'يجب رفع الصورة الرئيسية للعقار';
      });
      return;
    }

    final neighborhood = _neighborhoodController.text.trim();
    final facade = _facadeController.text.trim();
    final floors = int.parse(_floorsController.text.trim());
    final area = int.parse(_areaController.text.trim());
    final price = int.parse(_priceController.text.trim());
    final title = '${selectedSubCategory.titleAr} — $neighborhood';
    // وصف حر من الناشر + ملخص آلي بالحقول المهيكلة.
    final description = [
      _descriptionController.text.trim(),
      '',
      'الحي: $neighborhood',
      'الواجهة: $facade',
      'النزال: $floors',
      'المساحة الكلية: $area م²',
      'نوع العقار: ${selectedSubCategory.titleAr}',
    ].join('\n');

    final sessionPhone = (context.authProvider.authPhone ?? '').trim();
    final profilePhone = context.customerProvider.customerPhone.trim();
    final contactPhone =
        sessionPhone.isNotEmpty ? sessionPhone : profilePhone;
    final publisherName = context.customerProvider.customerName.trim();

    final payload = <String, dynamic>{
      if (widget.item?.id != null) 'id': widget.item!.id,
      'name_ar': title,
      'name_en': title,
      'description_ar': description,
      'description_en': description,
      'price': price,
      'category': 'real_estate',
      'sub_category': _selectedSubCategoryId,
      'listing_mode': _isRent ? 'rent' : 'sell',
      'neighborhood': neighborhood,
      'facade': facade,
      'floor_count': floors,
      'area_square_meter': area,
      'gallery_images_base64': gallery,
      'image_base64': gallery.first,
      if (_videoUrl != null) 'video_url': _videoUrl,
      'contact_phone': contactPhone,
      'publisher_name': publisherName,
    };

    setState(() => _isPublishing = true);
    try {
      if (widget.item != null) {
        await SupabaseService.updateCustomerRealEstateListing(payload);
      } else {
        await SupabaseService.saveCustomerRealEstateListing(payload);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.item != null
                ? 'تم حفظ التعديل — بانتظار موافقة الإدارة إن تغيّر المحتوى.'
                : 'تم إرسال الإعلان — يظهر بعد موافقة الإدارة.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر نشر العقار. حاول مرة أخرى.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  Widget _buildImageSlot({
    required int index,
    required String title,
    required String subtitle,
    required bool tall,
    required bool requiredTag,
  }) {
    final imageRef = _galleryImages[index];
    final hasImage = ImageStorageService.isMerchantUploadedImage(imageRef);

    return Stack(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _pickImage(index),
            borderRadius: BorderRadius.circular(16),
            child: Ink(
              height: tall ? 180 : 148,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hasImage
                      ? AppColors.accent.withValues(alpha: 0.35)
                      : AppColors.primary.withValues(alpha: 0.28),
                  width: 1.5,
                ),
                gradient: hasImage
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF7AD63A),
                          AppColors.primary,
                          AppColors.primaryDark,
                        ],
                      )
                    : LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.primary.withValues(alpha: 0.03),
                          AppColors.accent.withValues(alpha: 0.04),
                        ],
                      ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasImage)
                      AppImage(imageData: imageRef, fit: BoxFit.cover),
                    if (hasImage)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.05),
                              Colors.black.withValues(alpha: 0.45),
                            ],
                          ),
                        ),
                      ),
                    if (hasImage)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: ImageRemoveButton(
                          onRemove: () => _removeImageAt(index),
                          padding: 5,
                          iconSize: 15,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: hasImage
                                  ? Colors.white.withValues(alpha: 0.18)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: hasImage
                                  ? null
                                  : [
                                      BoxShadow(
                                        color: AppColors.primary
                                            .withValues(alpha: 0.12),
                                        blurRadius: 12,
                                      ),
                                    ],
                            ),
                            child: Icon(
                              hasImage
                                  ? Icons.check_rounded
                                  : Icons.add_rounded,
                              color: hasImage
                                  ? Colors.white
                                  : AppColors.primary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: hasImage ? Colors.white : AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            hasImage ? 'اضغط للتغيير' : subtitle,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                              color: hasImage
                                  ? Colors.white.withValues(alpha: 0.8)
                                  : _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          requiredTag ? 'رئيسية' : 'اختيارية',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (hasImage)
          Positioned(
            top: 8,
            left: 8,
            child: Material(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _galleryImages[index] = null),
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildField({
    required String label,
    required TextEditingController controller,
    required String? Function(String?) validator,
    String? hint,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: label,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: _muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
              children: const [
                TextSpan(
                  text: ' *',
                  style: TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          TextFormField(
            controller: controller,
            keyboardType: keyboardType,
            validator: validator,
            maxLines: maxLines,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(
                fontFamily: 'Cairo',
                color: Color(0xFF9AA7AB),
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
              filled: true,
              fillColor: _soft,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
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
          ),
        ],
      ),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  final bool isRent;
  final ValueChanged<bool> onChanged;

  const _ModeSwitch({required this.isRent, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              label: 'بيع عقار',
              selected: !isRent,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _ModeTab(
              label: 'إيجار عقار',
              selected: isRent,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: selected
                ? const LinearGradient(
                    colors: [AppColors.accentDark, AppColors.accent],
                  )
                : null,
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: selected ? const Color(0xFF1A1200) : _RealEstateFormScreenState._muted,
            ),
          ),
        ),
      ),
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
          fontSize: 13,
          height: 1.55,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.08)
                : _RealEstateFormScreenState._soft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.primary : _RealEstateFormScreenState._line,
              width: selected ? 1.8 : 1.5,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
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

class _VideoSlot extends StatelessWidget {
  final bool hasVideo;
  final bool uploading;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  const _VideoSlot({
    required this.hasVideo,
    required this.uploading,
    this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Ink(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.45),
                  width: 1.5,
                ),
                color: AppColors.accent.withValues(alpha: 0.08),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(
                        colors: [AppColors.accentDark, AppColors.accent],
                      ),
                    ),
                    child: uploading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF1A1200),
                            ),
                          )
                        : Icon(
                            hasVideo
                                ? Icons.swap_horiz_rounded
                                : Icons.play_arrow_rounded,
                            color: const Color(0xFF1A1200),
                            size: 26,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          uploading
                              ? 'جاري الرفع…'
                              : hasVideo
                                  ? 'تغيير الفيديو'
                                  : 'رفع فيديو للعقار',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'حتى 40 ميغابايت — اختياري',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: _RealEstateFormScreenState._muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (onRemove != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onRemove,
              child: const Text(
                'حذف الفيديو',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  color: AppColors.error,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
