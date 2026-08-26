import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/app_models.dart';
import '../../../providers/app_provider.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';
import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/network/api_exception.dart';
import '../../../services/app_config_service.dart';
import '../../../services/cloudflare_service.dart';
import '../../../services/image_storage_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../../utils/pizza_size.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/product_video_player.dart';
import 'merchant_store_sections_screen.dart';
import '../widgets/merchant_publish_blocked_dialog.dart';

class ProductFormScreen extends StatefulWidget {
  final bool isRestaurant;
  final String? serviceId;
  final ListItem? item;
  final String? initialSubCategoryId;

  const ProductFormScreen({
    super.key,
    required this.isRestaurant,
    this.serviceId,
    this.item,
    this.initialSubCategoryId,
  });

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _descController = TextEditingController();
  final _stockController = TextEditingController();
  final _carYearController = TextEditingController();
  final _carColorController = TextEditingController();
  final _carLocationController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String? _imageBase64;
  String? _imageLabel;
  String? _videoUrl;
  bool _videoUploading = false;
  final List<String> _extraImages = [];
  static const _maxExtraImages = 3;
  bool _isAvailable = true;
  String? _selectedServiceId;
  String? _selectedSubCategoryId;
  String? _selectedSectionId;
  String? _pizzaSize;
  String _selectedPaymentMethod = 'نقداً';
  bool _isPublishing = false;
  /// مدة العرض بالأيام (لعروض category=offers).
  int _offerDurationDays = 7;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _nameController.text = item?.nameAr ?? '';
    _priceController.text = item?.price.toString() ?? '';
    _descController.text = item?.descriptionAr ?? '';
    _stockController.text = item?.stockQuantity?.toString() ?? '';
    _carYearController.text = item?.carYear?.toString() ?? '';
    _carColorController.text = item?.carColor ?? '';
    _carLocationController.text = item?.address ?? '';
    _imageBase64 = _resolveProductImageRef(item);
    _imageLabel = item == null ? null : 'selected';
    _videoUrl = item?.videoUrl?.trim().isNotEmpty == true ? item!.videoUrl!.trim() : null;
    if (item != null) {
      _extraImages.addAll(
        item.galleryImagesBase64
            .map((entry) => entry.trim())
            .where((entry) => entry.isNotEmpty),
      );
    }
    _isAvailable = item?.isAvailable ?? true;
    _selectedServiceId = widget.serviceId;
    _initSubCategoriesFromItem(item?.subCategory ?? widget.initialSubCategoryId);
    _selectedSectionId = item?.sectionId;
    _selectedPaymentMethod = item?.paymentMethod ?? 'نقداً';
    if (item?.availableUntil != null) {
      final remaining = item!.availableUntil!.difference(DateTime.now()).inDays;
      _offerDurationDays = remaining.clamp(1, 30);
    } else if ((_selectedSubCategoryId ?? '') == 'daily_deal') {
      _offerDurationDays = 1;
    }
    _nameController.addListener(_onNameChanged);
  }

  void _onNameChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.removeListener(_onNameChanged);
    _nameController.dispose();
    _priceController.dispose();
    _descController.dispose();
    _stockController.dispose();
    _carYearController.dispose();
    _carColorController.dispose();
    _carLocationController.dispose();
    super.dispose();
  }

  void _initSubCategoriesFromItem(String? subCategory) {
    final sub = subCategory?.trim();
    if (sub == null || sub.isEmpty) return;
    if (PizzaSize.isPizzaSizeId(sub)) {
      _pizzaSize = sub;
      return;
    }
    // فئات اللوازم القديمة تُعامل كقسم واحد: لوازم مكتبية ومدرسية.
    if (MarketplaceCatalog.isSchoolSuppliesSubCategory(sub)) {
      _selectedSubCategoryId = 'school';
      return;
    }
    // التاجر ينشر بيع فقط — أي إعلان شراء قديم يُحوَّل لبيع عند التعديل.
    if (sub == 'car_buy') {
      _selectedSubCategoryId = 'car_sell';
      return;
    }
    _selectedSubCategoryId = sub;
  }

  String? _resolvedSubCategoryForSave() {
    return _selectedSubCategoryId;
  }

  bool _isPizzaMeal(MerchantService merchant, String serviceId) {
    if (serviceId != 'restaurant') return false;
    final sectionName = merchant.merchantProductSectionName(_selectedSectionId);
    return PizzaSize.looksLikePizza(
      name: _nameController.text,
      sectionName: sectionName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final availableServiceIds = merchant.merchantServiceIds.isNotEmpty
        ? merchant.merchantServiceIds
        : const ['restaurant'];
    final serviceId = availableServiceIds.contains(_selectedServiceId ??
            widget.serviceId ??
            merchant.merchantActiveServiceId)
        ? (_selectedServiceId ??
            widget.serviceId ??
            merchant.merchantActiveServiceId)
        : availableServiceIds.first;
    final showServicePicker = merchant.merchantHasMultipleServices;
    final labels = merchantServiceLabels(serviceId);
    final isBazaarChannel = serviceId == 'bazar_ghaith';
    final showShoppingSubCategoryPicker =
        serviceId == 'product' || isBazaarChannel;
    final showCarsSubCategoryPicker = serviceId == 'cars_request';
    final showCarsSellFixed = serviceId == 'cars';
    final showOffersSubCategoryPicker = serviceId == 'offers';
    final showRestaurantSectionPicker = serviceId == 'restaurant';
    final showSubCategoryPicker = showShoppingSubCategoryPicker ||
        showCarsSubCategoryPicker ||
        showOffersSubCategoryPicker;
    final showStoreSectionPicker =
        showShoppingSubCategoryPicker || showRestaurantSectionPicker;
    final shoppingSubCategories = showShoppingSubCategoryPicker
        ? DummyData.shoppingSubCategories
        : const <ServiceCategory>[];
    final carsSubCategories = showCarsSubCategoryPicker
        ? MarketplaceCatalog.carsRequestPublishSubCategories
            .map(
              (sub) => ServiceCategory(
                id: sub.id,
                titleAr: sub.titleAr,
                titleEn: sub.titleEn,
                image: sub.image,
              ),
            )
            .toList()
        : const <ServiceCategory>[];
    final offersSubCategories = showOffersSubCategoryPicker
        ? MarketplaceCatalog.offersPublishSubCategories
            .map(
              (sub) => ServiceCategory(
                id: sub.id,
                titleAr: sub.titleAr,
                titleEn: sub.titleEn,
                image: sub.image,
              ),
            )
            .toList()
        : const <ServiceCategory>[];
    final subCategoryOptions = showShoppingSubCategoryPicker
        ? shoppingSubCategories
        : showCarsSubCategoryPicker
            ? carsSubCategories
            : offersSubCategories;
    final storeSections = showStoreSectionPicker
        ? merchant.merchantProductSections
        : const [];
    final storeSectionLabel = showRestaurantSectionPicker
        ? 'قسم داخل مطعمك'
        : 'قسم داخل متجرك';
    final isEdit = widget.item != null;
    final isCarService = MarketplaceCatalog.isCarsMerchantService(serviceId);
    final isCarShowroom = serviceId == 'cars';
    final carSubCategoryId =
        (_selectedSubCategoryId ?? widget.item?.subCategory)?.trim();
    final isCarSaleOrBuy = isCarShowroom ||
        MarketplaceCatalog.isCarSaleOrBuySubCategory(carSubCategoryId);
    final title = isEdit
        ? labels.editItemAr
        : labels.addItemAr;

    return PopScope(
      canPop: !_isPublishing,
      child: CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      navigationBar: CupertinoNavigationBar(
        backgroundColor: Colors.white.withValues(alpha: 0.92),
        border: const Border(bottom: BorderSide(color: Color(0x11000000))),
        middle: Text(
          title,
          style:
              const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Cairo'),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isPublishing) ...[
            const LinearProgressIndicator(minHeight: 3),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CupertinoActivityIndicator(radius: 9),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isEdit ? 'جارٍ حفظ التعديل...' : 'جارٍ النشر...',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF555555),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Expanded(
            child: AbsorbPointer(
              absorbing: _isPublishing,
              child: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              24 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showServicePicker) ...[
                      Text(
                        'اختر الخدمة المستهدفة',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Cairo',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: serviceId,
                        items: availableServiceIds.map((id) {
                          final category = DummyData.categories.firstWhere(
                            (element) => element.id == id,
                            orElse: () => DummyData.categories.first,
                          );
                          return DropdownMenuItem<String>(
                            value: id,
                            child: Text(
                              category.titleAr,
                              style: const TextStyle(fontFamily: 'Cairo'),
                            ),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _selectedServiceId = value);
                        },
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFF7F8FC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (showCarsSellFixed) ...[
                      const Text(
                        'نوع الإعلان',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Cairo',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F8FC),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'بيع سيارة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (showSubCategoryPicker) ...[
                      Text(
                        showShoppingSubCategoryPicker
                            ? 'اختر قسم التسوق'
                            : showOffersSubCategoryPicker
                                ? 'نوع العرض'
                                : 'اختر نوع طلب السيارة',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Cairo',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: subCategoryOptions.any((element) =>
                                element.id == _selectedSubCategoryId)
                            ? _selectedSubCategoryId
                            : null,
                        items: subCategoryOptions.map((subCategory) {
                          return DropdownMenuItem<String>(
                            value: subCategory.id,
                            child: Text(
                              subCategory.titleAr,
                              style: const TextStyle(fontFamily: 'Cairo'),
                            ),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            _selectedSubCategoryId = value;
                            if (value == 'daily_deal') {
                              _offerDurationDays = 1;
                            } else if (showOffersSubCategoryPicker &&
                                _offerDurationDays < 1) {
                              _offerDurationDays = 7;
                            }
                          });
                        },
                        validator: (value) {
                          if (showSubCategoryPicker &&
                              (value == null || value.isEmpty)) {
                            if (showShoppingSubCategoryPicker) {
                              return 'اختر قسمًا فرعيًا للمنتج';
                            }
                            if (showOffersSubCategoryPicker) {
                              return 'اختر نوع العرض: خصم أو عرض يومي';
                            }
                            return 'اختر نوع طلب السيارة (4 راكب، حمل، باص، …)';
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFF7F8FC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (showOffersSubCategoryPicker) ...[
                      const Text(
                        'مدة العرض',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Cairo',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: _selectedSubCategoryId == 'daily_deal'
                            ? 1
                            : _offerDurationDays,
                        items: (_selectedSubCategoryId == 'daily_deal'
                                ? const [1]
                                : const [1, 3, 7, 14, 30])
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
                        onChanged: _selectedSubCategoryId == 'daily_deal'
                            ? null
                            : (value) {
                                if (value == null) return;
                                setState(() => _offerDurationDays = value);
                              },
                        validator: (value) {
                          if (value == null || value < 1) {
                            return 'حدد مدة العرض';
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFF7F8FC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          helperText:
                              'ينتهي العرض تلقائياً بعد هذه المدة ويختفي من التطبيق',
                          helperStyle: const TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (showStoreSectionPicker) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              storeSectionLabel,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'Cairo',
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const MerchantStoreSectionsScreen(),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                            child: const Text(
                              'إدارة الأقسام',
                              style: TextStyle(fontFamily: 'Cairo'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (storeSections.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3E0),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            showRestaurantSectionPicker
                                ? 'أنشئ قسماً واحداً على الأقل (بيتزا، شاورما، غربي…) ثم اختره للصنف.'
                                : 'أنشئ قسماً واحداً على الأقل (مكسرات، حلويات…) ثم اختره للمنتج.',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        )
                      else
                        DropdownButtonFormField<String>(
                          value: storeSections
                                  .any((s) => s.id == _selectedSectionId)
                              ? _selectedSectionId
                              : null,
                          items: storeSections
                              .map(
                                (section) => DropdownMenuItem<String>(
                                  value: section.id,
                                  child: Text(
                                    section.nameAr,
                                    style:
                                        const TextStyle(fontFamily: 'Cairo'),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            setState(() => _selectedSectionId = value);
                          },
                          validator: (value) {
                            // التعديل: لا تمنع الحفظ إن كان القسم محذوفاً/يتيماً —
                            // الخادم يسمح بتحديث الاسم/السعر ويمسح section_id اليتيم.
                            if (!isEdit &&
                                storeSections.isNotEmpty &&
                                (value == null || value.isEmpty)) {
                              return 'اختر قسم المتجر للمنتج';
                            }
                            return null;
                          },
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFFF7F8FC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      isEdit
                          ? (isCarService
                              ? 'صورة السيارة'
                              : 'صورة ${labels.itemSingularAr}')
                          : (isCarService
                              ? 'أضف صورة للسيارة'
                              : 'أضف صورة لـ ${labels.itemSingularAr}'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Cairo',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'اضغط الزر أدناه لرفع صورة واضحة. يمكنك لاحقاً إضافة فيديو أيضاً.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildMainImagePicker(serviceId),
                    if (_imageLabel != null && _hasUploadedImage) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'تم اختيار الصورة بنجاح',
                        style: TextStyle(
                          color: Colors.green,
                          fontSize: 12,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ],
                    if (serviceId == 'product' ||
                        serviceId == 'bazar_ghaith' ||
                        serviceId == 'restaurant') ...[
                      const SizedBox(height: 18),
                      _buildVideoSection(),
                    ],
                    if (showShoppingSubCategoryPicker) ...[
                      const SizedBox(height: 16),
                      _buildExtraImagesSection(),
                    ],
                    const SizedBox(height: 16),
                    if (isCarService) ...[
                      _buildField(
                        label: 'نوع السيارة',
                        controller: _nameController,
                        validator: (value) =>
                            value?.isEmpty ?? true ? 'أدخل نوع السيارة' : null,
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        label: 'مكان السيارة',
                        controller: _carLocationController,
                        validator: (value) =>
                            value?.isEmpty ?? true ? 'أدخل مكان السيارة' : null,
                      ),
                      const SizedBox(height: 14),
                      if (isCarSaleOrBuy) ...[
                        Row(
                          children: [
                            Expanded(
                              child: _buildField(
                                label: 'سعر السيارة (بالدولار \$)',
                                controller: _priceController,
                                keyboardType: TextInputType.number,
                                validator: (value) {
                                  final parsed =
                                      int.tryParse(value?.trim() ?? '');
                                  if (parsed == null || parsed <= 0) {
                                    return 'أدخل السعر';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildField(
                                label: 'موديل السيارة (السنة)',
                                controller: _carYearController,
                                keyboardType: TextInputType.number,
                                validator: (value) => value?.isEmpty ?? true
                                    ? 'أدخل الموديل'
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildField(
                          label: 'لون السيارة',
                          controller: _carColorController,
                          validator: (value) =>
                              value?.isEmpty ?? true ? 'أدخل لون السيارة' : null,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'طريقة البيع',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: RadioListTile<String>(
                                title: const Text('نقداً',
                                    style: TextStyle(fontFamily: 'Cairo')),
                                value: 'نقداً',
                                groupValue: _selectedPaymentMethod,
                                onChanged: (val) => setState(
                                    () => _selectedPaymentMethod = val!),
                              ),
                            ),
                            Expanded(
                              child: RadioListTile<String>(
                                title: const Text('أقساط',
                                    style: TextStyle(fontFamily: 'Cairo')),
                                value: 'أقساط',
                                groupValue: _selectedPaymentMethod,
                                onChanged: (val) => setState(
                                    () => _selectedPaymentMethod = val!),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              child: _buildField(
                                label: 'موديل السيارة (السنة)',
                                controller: _carYearController,
                                keyboardType: TextInputType.number,
                                validator: (value) => value?.isEmpty ?? true
                                    ? 'أدخل الموديل'
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildField(
                                label: 'لون السيارة',
                                controller: _carColorController,
                                validator: (value) => value?.isEmpty ?? true
                                    ? 'أدخل لون السيارة'
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                      _buildField(
                        label: 'وصف إضافي',
                        controller: _descController,
                        maxLines: 4,
                        validator: (value) => null,
                      ),
                    ] else ...[
                      _buildField(
                        label: 'اسم ${labels.itemSingularAr}',
                        controller: _nameController,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'هذا الحقل مطلوب';
                          }
                          return null;
                        },
                      ),
                      if (_isPizzaMeal(merchant, serviceId)) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'حجم البيتزا',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (var i = 0; i < PizzaSize.options.length; i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(
                                    () => _pizzaSize = PizzaSize.options[i].id,
                                  ),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _pizzaSize == PizzaSize.options[i].id
                                          ? const Color(0xFFFFF0E6)
                                          : const Color(0xFFF7F8FC),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: _pizzaSize ==
                                                PizzaSize.options[i].id
                                            ? const Color(0xFFF5A01D)
                                            : const Color(0xFFE8E8E8),
                                        width: _pizzaSize ==
                                                PizzaSize.options[i].id
                                            ? 1.6
                                            : 1,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      PizzaSize.options[i].labelAr,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: _pizzaSize ==
                                                PizzaSize.options[i].id
                                            ? const Color(0xFFC45F00)
                                            : const Color(0xFF444444),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (_pizzaSize == null)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                              'اختر حجم البيتزا (صغير / وسط / كبير)',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                color: Color(0xFFC62828),
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 14),
                      _buildField(
                        label: 'السعر',
                        controller: _priceController,
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          final parsed = int.tryParse(value?.trim() ?? '');
                          if (parsed == null) {
                            return 'أدخل سعراً صحيحاً';
                          }
                          if (parsed < 250) {
                            return 'أقل سعر مسموح به هو 250 دينار';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _buildField(
                        label: 'وصف ${labels.itemSingularAr} (اختياري)',
                        controller: _descController,
                        maxLines: 4,
                        validator: (value) => null,
                      ),
                    ],
                    const SizedBox(height: 4),
                    if (serviceId == 'product' || serviceId == 'bazar_ghaith') ...[
                      _buildField(
                        label: 'الكمية المتوفرة حالياً',
                        controller: _stockController,
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          final trimmed = value?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'أدخل الكمية المتوفرة';
                          }
                          final parsed = int.tryParse(trimmed);
                          if (parsed == null || parsed < 0) {
                            return 'أدخل عدداً صحيحاً (0 أو أكثر)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'مثال: إذا وضعت الكمية 1، وبعد بيعها يختفي المنتج عن الزبائن ويظهر عندك أنه انتهت الكمية. عند زيادة الكمية لاحقاً يعود للظهور تلقائياً.',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          color: Colors.grey.shade600,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _isAvailable,
                      onChanged: (value) =>
                          setState(() => _isAvailable = value),
                      title: const Text(
                        'حالة التوفر',
                        style: TextStyle(
                            fontFamily: 'Cairo', fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        _isAvailable
                            ? 'متوفر'
                            : 'غير متوفر',
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: CupertinoButton(
                        color: Colors.orange,
                        borderRadius: BorderRadius.circular(16),
                        onPressed: _isPublishing
                            ? null
                            : () => _saveItem(context, merchant, serviceId),
                        child: _isPublishing
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CupertinoActivityIndicator(
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                          isEdit
                              ? 'حفظ التعديلات'
                              : labels.addItemAr,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Cairo',
                            color: Colors.white,
                          ),
                        ),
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
  ),
        ],
      ),
    ),
    );
  }

  Future<void> _showSuccessDialog(BuildContext context, String message) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'تم بنجاح',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
        ),
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('موافق', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  static String? _resolveProductImageRef(ListItem? item) {
    if (item == null) return null;
    final stored = item.imageBase64?.trim();
    if (stored != null && stored.isNotEmpty) return stored;
    final image = item.image.trim();
    if (image.startsWith('http')) return image;
    return null;
  }

  Future<void> _pickExtraImage() async {
    if (_extraImages.length >= _maxExtraImages) return;
    final picked = await AppHelpers.pickImage(context);
    if (picked == null) return;

    final app = context.read<AppProvider>();
    final url = await app.uploadImage(File(picked.path));
    if (url != null && mounted) {
      setState(() => _extraImages.add(url));
    }
  }

  Widget _buildExtraImagesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'صور إضافية (اختياري)',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            fontFamily: 'Cairo',
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'أضف حتى 3 صور إضافية لعرض تفاصيل المنتج.',
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey,
            fontFamily: 'Cairo',
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _extraImages.length + (_extraImages.length < _maxExtraImages ? 1 : 0),
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index == _extraImages.length) {
                return GestureDetector(
                  onTap: _pickExtraImage,
                  child: Container(
                    width: 92,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7F8FC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE6E8F0)),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined,
                            color: Color(0xFFF5A01D)),
                        SizedBox(height: 4),
                        Text(
                          'إضافة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final image = _extraImages[index];
              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: AppImage(
                      imageData: image,
                      width: 92,
                      height: 92,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 4,
                    left: 4,
                    child: GestureDetector(
                      onTap: () => setState(() => _extraImages.removeAt(index)),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close, color: Colors.white, size: 14),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _pickImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null) return;

    final app = context.read<AppProvider>();
    final url = await app.uploadImage(File(picked.path));

    if (url != null) {
      setState(() {
        _imageBase64 = url;
        _imageLabel = picked.name;
      });
    }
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

  bool get _hasUploadedImage =>
      ImageStorageService.isMerchantUploadedImage(_imageBase64);

  Widget _buildMainImagePicker(String serviceId) {
    final hasImage = _hasUploadedImage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 220,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F8FC),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: hasImage
                  ? const Color(0xFFE6E8F0)
                  : const Color(0xFFB8C0D4),
              width: hasImage ? 1 : 1.6,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: hasImage
                ? AppImage(imageData: _imageBase64, fit: BoxFit.cover)
                : Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 46,
                          color: Colors.grey.shade500,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'لا توجد صورة بعد',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'ارفع صورة المنتج من الزر بالأسفل',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _pickImage,
            icon: Icon(hasImage ? Icons.swap_horiz : Icons.upload),
            label: Text(
              hasImage ? 'تغيير الصورة' : 'رفع صورة المنتج',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF145B66),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVideoSection() {
    final hasVideo = (_videoUrl ?? '').trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'فيديو المنتج (اختياري)',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            fontFamily: 'Cairo',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'يمكنك رفع صورة وفيديو معاً. الفيديو يظهر للزبائن في صفحة المنتج.',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            color: Colors.grey.shade600,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        if (hasVideo) ...[
          ProductVideoPlayer(url: _videoUrl!),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _videoUploading ? null : _pickVideo,
                icon: _videoUploading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(hasVideo ? Icons.swap_horiz : Icons.videocam),
                label: Text(
                  _videoUploading
                      ? 'جاري الرفع…'
                      : (hasVideo ? 'تغيير الفيديو' : 'رفع فيديو'),
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF5A01D),
                  foregroundColor: Colors.black87,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (hasVideo) ...[
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: _videoUploading
                    ? null
                    : () => setState(() => _videoUrl = null),
                child: const Text(
                  'حذف',
                  style: TextStyle(fontFamily: 'Cairo'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  static String _fallbackImageForService(String serviceId) {
    return switch (serviceId) {
      'restaurant' => 'assets/images/cat_restaurant.png',
      'cars' => 'assets/images/cat_cars.png',
      'cars_request' => 'assets/images/car_request.png',
      'real_estate' => 'assets/images/re_house.png',
      _ => 'assets/images/cat_shopping.png',
    };
  }

  Widget _buildField({
    required String label,
    required TextEditingController controller,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: Colors.grey,
            fontFamily: 'Cairo',
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          validator: validator,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF7F8FC),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _saveItem(
    BuildContext context,
    MerchantService merchant,
    String serviceId,
  ) async {
    if (_isPublishing) return;
    if (serviceId == 'offers' || serviceId == 'used') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            serviceId == 'used'
                ? 'نشر المستعمل متاح من قسم المنتجات المستعملة بحساب الزبون فقط.'
                : 'نشر العروض متاح من قسم العروض والخصومات بحساب الزبون فقط.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أكمل الحقول المطلوبة في النموذج ثم اضغط النشر مرة أخرى.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    final blockers = merchant.publishBlockersForService(serviceId);
    if (blockers.isNotEmpty) {
      await showMerchantPublishBlockedDialog(
        context,
        blockers: blockers,
        serviceId: serviceId,
      );
      return;
    }

    final isPizza = _isPizzaMeal(merchant, serviceId);
    if (isPizza && (_pizzaSize == null || _pizzaSize!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اختر حجم البيتزا: صغير أو وسط أو كبير.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final preResolvedSubCategory = isPizza
        ? _pizzaSize
        : (serviceId == 'cars'
            ? 'car_sell'
            : (serviceId == 'product' ||
                    serviceId == 'cars_request' ||
                    serviceId == 'bazar_ghaith' ||
                    serviceId == 'offers')
                ? (_resolvedSubCategoryForSave() ?? widget.item?.subCategory)
                : null);
    if (serviceId == 'offers' &&
        (preResolvedSubCategory == null ||
            preResolvedSubCategory.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اختر نوع العرض: خصم أو عرض يومي.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    if (serviceId == 'cars_request' &&
        (preResolvedSubCategory == null ||
            preResolvedSubCategory.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اختر نوع طلب السيارة قبل النشر.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    setState(() => _isPublishing = true);
    await Future<void>.delayed(Duration.zero);

    final isEdit = widget.item != null;
    final isCarService = MarketplaceCatalog.isCarsMerchantService(serviceId);
    final isCarSaleOrBuy = serviceId == 'cars' ||
        MarketplaceCatalog.isCarSaleOrBuySubCategory(preResolvedSubCategory);
    final labels = merchantServiceLabels(serviceId);
    final price = isCarService && !isCarSaleOrBuy
        ? 0
        : int.parse(_priceController.text.trim());
    final name = _nameController.text.trim();
    final description = _descController.text.trim();
    final tracksStock =
        serviceId == 'product' || serviceId == 'bazar_ghaith';
    final stockQuantity = tracksStock
        ? int.tryParse(_stockController.text.trim())
        : widget.item?.stockQuantity;
    final resolvedAvailable =
        tracksStock && stockQuantity != null && stockQuantity <= 0
            ? false
            : (tracksStock &&
                    stockQuantity != null &&
                    stockQuantity > 0 &&
                    (widget.item?.isOutOfStock == true)
                ? true
                : _isAvailable);
    final resolvedSubCategory = preResolvedSubCategory;
    final offerDurationDays = resolvedSubCategory == 'daily_deal'
        ? 1
        : _offerDurationDays.clamp(1, 30);
    final availableUntil = serviceId == 'offers'
        ? DateTime.now().add(Duration(days: offerDurationDays))
        : widget.item?.availableUntil;
    String? resolvedSectionId;
    if (serviceId == 'product' ||
        serviceId == 'restaurant' ||
        serviceId == 'bazar_ghaith') {
      final selected = _selectedSectionId?.trim();
      if (selected != null &&
          selected.isNotEmpty &&
          merchant.merchantProductSections
              .any((section) => section.id == selected)) {
        resolvedSectionId = selected;
      }
      // وإلا: اتركه null (قسم يتيم/محذوف) بدل إرسال معرف يفشل الحفظ.
    } else {
      resolvedSectionId = widget.item?.sectionId;
    }
    final item = ListItem(
      id: widget.item?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      nameAr: name,
      nameEn: widget.item?.nameEn ?? name,
      descriptionAr: description,
      descriptionEn: widget.item?.descriptionEn ?? description,
      price: price,
      rating: widget.item?.rating ?? 4.8,
      category: MarketplaceCatalog.isCarsMerchantService(serviceId)
          ? 'cars'
          : serviceId,
      subCategory: resolvedSubCategory,
      sectionId: resolvedSectionId,
      categoryLabelAr: (serviceId == 'product' ||
                  serviceId == 'restaurant' ||
                  serviceId == 'bazar_ghaith') &&
              _selectedSectionId != null &&
              _selectedSectionId!.isNotEmpty
          ? (merchant.merchantProductSectionName(_selectedSectionId) ??
              labels.productsTitleAr)
          : labels.productsTitleAr,
      categoryLabelEn: labels.productsTitleEn,
      image: (_imageBase64 != null && _imageBase64!.startsWith('http'))
          ? _imageBase64!
          : widget.item?.image ?? _fallbackImageForService(serviceId),
      imageBase64: _imageBase64,
      galleryImagesBase64: List<String>.from(_extraImages),
      videoUrl: _videoUrl,
      prepMinutes: widget.item?.prepMinutes,
      stockQuantity: stockQuantity,
      isAvailable: resolvedAvailable,
      avgPriceLabelAr: isCarSaleOrBuy
          ? 'سعر البيع'
          : (isCarService ? 'تواصل' : 'السعر'),
      avgPriceLabelEn: isCarSaleOrBuy
          ? 'Selling Price'
          : (isCarService ? 'Contact' : 'Price'),
      actionLabelAr: labels.actionLabelAr,
      actionLabelEn: labels.actionLabelEn,
      address: isCarService ? _carLocationController.text.trim() : null,
      carYear: isCarService ? int.tryParse(_carYearController.text.trim()) : null,
      carColor: isCarService ? _carColorController.text.trim() : null,
      paymentMethod: isCarSaleOrBuy ? _selectedPaymentMethod : null,
      availableUntil: availableUntil,
    );

    try {
      if (isEdit) {
        await merchant.updateProduct(item);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم حفظ تعديلات المنتج بنجاح.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
      } else {
        await merchant.addProduct(item);
      }
      if (!context.mounted) return;

      if (!isEdit) {
        final success = serviceId == 'used'
            ? 'تم استلام طلب النشر. سيظهر الإعلان للزبائن بعد مراجعة الإدارة والموافقة عليه.'
            : 'تم نشر المنتج. سيظهر للزبائن بعد المراجعة إن لزم.';
        await _showSuccessDialog(context, success);
      } else {
        Navigator.pop(context);
      }
    } catch (error) {
      if (!context.mounted) return;
      final apiError = error is ApiException ? error : null;
      final raw = error.toString();
      final code = (apiError?.code ?? '').trim();
      late final String message;
      if (raw.contains('Missing authorization token') ||
          raw.contains('Invalid authorization token') ||
          raw.contains('401') ||
          apiError?.statusCode == 401) {
        message = 'انتهت جلسة الدخول. سجل الخروج ثم ادخل مرة أخرى.';
      } else if (code == 'SECTION_SETUP_REQUIRED' ||
          raw.contains('SECTION_SETUP_REQUIRED')) {
        message = 'أنشئ قسماً داخل المتجر/المطعم أولاً من «إدارة الأقسام».';
      } else if (code == 'SECTION_REQUIRED' ||
          raw.contains('SECTION_REQUIRED') ||
          raw.contains('يجب اختيار قسم')) {
        message = 'اختر قسماً للمنتج قبل الحفظ.';
      } else if (code == 'SECTION_NOT_FOUND' ||
          raw.contains('SECTION_NOT_FOUND') ||
          raw.contains('القسم المحدد غير موجود') ||
          raw.contains('القسم المختار غير موجود')) {
        message = 'القسم المختار غير موجود. أعد اختيار القسم من إدارة الأقسام.';
      } else if (code == 'BAZAAR_APPROVAL_REQUIRED' ||
          raw.contains('BAZAAR_APPROVAL_REQUIRED') ||
          raw.contains('بازار ومطاعم الغيث')) {
        message = 'يلزم موافقة الإدارة قبل النشر في بازار ومطاعم الغيث.';
      } else if (raw.contains('SUB_CATEGORY_REQUIRED')) {
        message = 'اختر قسماً من أقسام التسوق قبل الحفظ.';
      } else if (raw.contains('يرجى تحديد موقع المتجر على الخريطة') ||
          raw.contains('يرجى إدخال العنوان النصي')) {
        message = merchant.merchantAddress.trim().isEmpty
            ? 'أدخل العنوان النصي وحدد الموقع على الخريطة أولاً، ثم أعد نشر المنتج.'
            : 'حدد موقع المتجر على الخريطة أولاً، ثم أعد نشر المنتج.';
      } else if (apiError?.statusCode == null &&
          (raw.contains('Network error') ||
              raw.contains(AppConfigService.instance.networkErrorMessage))) {
        message = 'فشل الاتصال بالإنترنت أو بالخادم. حاول مرة أخرى.';
      } else if ((apiError?.message ?? '').trim().isNotEmpty) {
        // أظهر رسالة الخادم الحقيقية بدل اتهام الإنترنت خطأً.
        message = apiError!.message.trim();
      } else if (error is StateError && error.message.trim().isNotEmpty) {
        message = error.message.trim();
      } else {
        message = 'تعذر حفظ المنتج حالياً. حاول مرة أخرى.';
      }
      final isSessionOrNetwork = raw.contains('Missing authorization token') ||
          raw.contains('Invalid authorization token') ||
          raw.contains('401') ||
          apiError?.statusCode == 401 ||
          (apiError?.statusCode == null &&
              (raw.contains('Network error') ||
                  raw.contains(AppConfigService.instance.networkErrorMessage)));
      if (isSessionOrNetwork) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message, style: const TextStyle(fontFamily: 'Cairo')),
          ),
        );
      } else {
        await showMerchantPublishBlockedDialog(
          context,
          blockers: message
              .split('\n')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .toList(),
          serviceId: serviceId,
        );
      }
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }
}
