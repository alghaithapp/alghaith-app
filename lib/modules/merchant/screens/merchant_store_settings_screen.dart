import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/food_venue_types.dart';
import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/app_provider.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../services/image_storage_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/location_picker_screen.dart';
import '../widgets/merchant_image_upload_slot.dart';
import '../widgets/merchant_working_hours_picker.dart';
import '../widgets/doctor_clinic_fields.dart';
import '../widgets/doctor_working_hours_picker.dart';

class MerchantStoreSettingsScreen extends StatefulWidget {
  const MerchantStoreSettingsScreen({super.key});

  @override
  State<MerchantStoreSettingsScreen> createState() =>
      _MerchantStoreSettingsScreenState();
}

class _MerchantStoreSettingsScreenState
    extends State<MerchantStoreSettingsScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _phoneController;
  late final TextEditingController _whatsappController;
  late final TextEditingController _addressController;
  late final TextEditingController _clinicPhoneController;
  String _openTime = '';
  String _closeTime = '';
  late final TextEditingController _deliveryAreasController;
  late final TextEditingController _deliveryFeeController;
  bool _isOpen = true;
  bool _showPhoneToCustomers = true;
  bool _showWhatsAppToCustomers = true;
  bool _contactVisibilityInitialized = false;
  String? _coverImageBase64;
  String? _logoImageBase64;
  String? _profileImageBase64;
  final List<String> _workSampleImagesBase64 = [];
  String? _selectedProfessionalCategoryId;
  String? _selectedRestaurantCategory;
  String? _selectedRestaurantCuisine;
  double? _storeLatitude;
  double? _storeLongitude;
  bool _isSaving = false;
  final List<String> _selectedDoctorSpecialties = [];
  final List<String> _selectedWorkingDays = [];
  DoctorShiftHours _doctorShifts = DoctorShiftHours.defaults;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _descController = TextEditingController();
    _phoneController = TextEditingController();
    _whatsappController = TextEditingController();
    _addressController = TextEditingController();
    _clinicPhoneController = TextEditingController();
    _deliveryAreasController = TextEditingController();
    _deliveryFeeController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _populateFromProvider());
  }

  void _populateFromProvider() {
    final merchant = context.merchantProvider;
    _nameController.text = merchant.merchantStoreName;
    _descController.text = merchant.merchantDescription;
    _phoneController.text = merchant.merchantPhone;
    _whatsappController.text =
        (merchant.merchantStore?['whatsapp'] as String?)?.trim() ?? '';
    _addressController.text = merchant.merchantAddress;
    _openTime = merchant.merchantOpenTime;
    _closeTime = merchant.merchantCloseTime;
    _deliveryAreasController.text = merchant.merchantDeliveryAreas;
    _deliveryFeeController.text = merchant.merchantDeliveryFee.toString();
    _isOpen = merchant.isMerchantStoreOpen;
    if (!_contactVisibilityInitialized) {
      _showPhoneToCustomers = merchant.merchantShowPhoneToCustomers;
      _showWhatsAppToCustomers = merchant.merchantShowWhatsAppToCustomers;
      _contactVisibilityInitialized = true;
    }
    _coverImageBase64 ??=
        ImageStorageService.merchantUploadedImageRef(merchant.merchantCoverImage);
    _logoImageBase64 ??=
        ImageStorageService.merchantUploadedImageRef(merchant.merchantLogoImage);
    _profileImageBase64 ??=
        ImageStorageService.merchantUploadedImageRef(
          merchant.merchantProfileImageBase64,
        );
    _selectedProfessionalCategoryId ??= merchant.merchantProfessionalCategoryId;
    final parsedVenue = FoodVenueTypes.parseStoredVenue(
      restaurantCategory:
          merchant.merchantStore?['restaurantCategory']?.toString(),
      serviceSubCategory:
          merchant.merchantStore?['serviceSubCategory']?.toString(),
    );
    _selectedRestaurantCategory ??=
        parsedVenue.venue.isEmpty ? null : parsedVenue.venue;
    _selectedRestaurantCuisine ??=
        parsedVenue.cuisine.isEmpty ? null : parsedVenue.cuisine;
    _storeLatitude ??= merchant.merchantLatitude;
    _storeLongitude ??= merchant.merchantLongitude;
    if (_selectedDoctorSpecialties.isEmpty) {
      _selectedDoctorSpecialties.addAll(
        MerchantProfileFields.specialties(merchant.merchantStore),
      );
    }
    if (_selectedWorkingDays.isEmpty) {
      _selectedWorkingDays.addAll(
        MerchantProfileFields.workingDayIds(merchant.merchantStore),
      );
    }
    _doctorShifts = DoctorShiftHours.fromMap(merchant.merchantStore);
    if (_clinicPhoneController.text.isEmpty) {
      final store = merchant.merchantStore;
      final info = store?['professionalInfo'] ?? store?['professional_info'];
      final infoMap = info is Map ? Map<String, dynamic>.from(info) : null;
      _clinicPhoneController.text = (store?['clinicPhone'] ??
                  store?['clinic_phone'] ??
                  infoMap?['clinicPhone'] ??
                  infoMap?['clinic_phone'] ??
                  '')
              .toString()
              .trim();
    }
    if (_workSampleImagesBase64.isEmpty) {
      _workSampleImagesBase64.addAll(
        merchant.merchantWorkSampleImagesBase64.where(
          ImageStorageService.isMerchantUploadedImage,
        ),
      );
    }
  }

  String _resolveWhatsAppNumber() {
    final whatsapp = _whatsappController.text.trim();
    if (whatsapp.isNotEmpty) return whatsapp;
    return _phoneController.text.trim();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _phoneController.dispose();
    _whatsappController.dispose();
    _addressController.dispose();
    _clinicPhoneController.dispose();
    _deliveryAreasController.dispose();
    _deliveryFeeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final labels = merchant.merchantActiveLabels;
    final serviceIds = merchant.merchantServiceIds;
    final availableToAdd = MarketplaceCatalog.merchantAvailableCategories
        .where((category) => !serviceIds.contains(category.id))
        .toList();
    final isProfessional = merchant.merchantActiveServiceId == 'professionals';
    final store = merchant.merchantStore;
    final subCategory = (store?['serviceSubCategory'] ??
            store?['service_sub_category'] ??
            '')
        .toString()
        .trim();
    final isDoctor = merchant.merchantActiveServiceId == 'beauty' &&
        subCategory == 'أطباء وعيادات';
    final isPharmacy = merchant.merchantActiveServiceId == 'beauty' &&
        subCategory == 'صيدلية';

    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F6),
      appBar: AppBar(
        title: Text(
          labels.storeSettingsTitleAr,
          style:
              const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'إدارة الخدمات',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'يمكنك إضافة خدمة جديدة، تشغيلها أو إيقافها، أو حذفها (مع بقاء خدمة واحدة على الأقل).',
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                    height: 1.5,
                    fontFamily: 'Cairo',
                  ),
                ),
                const SizedBox(height: 12),
                Column(
                  children: serviceIds.map((serviceId) {
                    final service = DummyData.categories.firstWhere(
                      (category) => category.id == serviceId,
                      orElse: () => DummyData.categories.first,
                    );
                    final selected =
                        serviceId == merchant.merchantActiveServiceId;
                    final enabled = merchant.isMerchantServiceEnabled(serviceId);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F8FC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected
                              ? AppColors.accent.withValues(alpha: 0.45)
                              : const Color(0xFFE6E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () =>
                                  merchant.setMerchantActiveService(serviceId),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      service.titleAr,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? AppColors.accent
                                            : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      selected
                                          ? 'الخدمة النشطة للإدارة الآن'
                                          : 'اضغط للتبديل إلى هذه الخدمة',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 11,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Column(
                            children: [
                              Text(
                                enabled ? 'مفعّلة' : 'موقوفة',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: enabled ? Colors.green : Colors.red,
                                ),
                              ),
                              Switch.adaptive(
                                value: enabled,
                                activeColor: AppColors.accent,
                                onChanged: (value) async {
                                  await merchant.setMerchantServiceEnabled(
                                    serviceId,
                                    value,
                                  );
                                },
                              ),
                            ],
                          ),
                          if (serviceIds.length > 1)
                            IconButton(
                              tooltip: 'حذف الخدمة',
                              onPressed: () => _confirmRemoveService(
                                context,
                                merchant,
                                serviceId,
                                service.titleAr,
                              ),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: Colors.redAccent,
                              ),
                            ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                if (availableToAdd.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'إضافة خدمة جديدة:',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: availableToAdd.map((category) {
                      return ActionChip(
                        backgroundColor: AppColors.accent.withValues(alpha: 0.08),
                        side: BorderSide(
                          color: AppColors.accent.withValues(alpha: 0.35),
                        ),
                        avatar: const Icon(
                          Icons.add_circle_outline_rounded,
                          size: 18,
                          color: AppColors.accent,
                        ),
                        label: Text(
                          category.titleAr,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                        onPressed: () async {
                          await merchant.addMerchantService(category.id);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تمت إضافة خدمة ${category.titleAr} إلى حسابك.',
                              ),
                            ),
                          );
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          MerchantImagePreviewBanner(
            title: labels.coverLabelAr,
            imageRef: _coverImageBase64,
          ),
          const SizedBox(height: 12),
          MerchantImagePreviewBanner(
            title: labels.logoLabelAr,
            imageRef: _logoImageBase64,
          ),
          const SizedBox(height: 12),
          MerchantImageUploadSlot(
            title: labels.coverLabelAr,
            subtitle: 'اختر صورة الغلاف الرئيسية للمطعم أو المتجر',
            imageRef: _coverImageBase64,
            icon: Icons.storefront_rounded,
            style: MerchantImageUploadStyle.row,
            onTap: _pickCoverImage,
          ),
          const SizedBox(height: 12),
          MerchantImageUploadSlot(
            title: labels.logoLabelAr,
            subtitle: 'اختر الشعار الظاهر في الواجهة',
            imageRef: _logoImageBase64,
            icon: Icons.badge_rounded,
            style: MerchantImageUploadStyle.row,
            onTap: _pickLogoImage,
          ),
          if (merchant.merchantActiveServiceId == 'restaurant') ...[
            const SizedBox(height: 16),
            const _SectionTitle(title: 'نوع المنشأة'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: FoodVenueTypes.merchantVenueOptions.map((option) {
                  final selected = _selectedRestaurantCategory == option;
                  return SizedBox(
                    width: 108,
                    child: _CategoryChoiceButton(
                      label: option,
                      selected: selected,
                      onTap: () => setState(() {
                        _selectedRestaurantCategory = option;
                        if (option != FoodVenueTypes.restaurants) {
                          _selectedRestaurantCuisine = null;
                        }
                      }),
                    ),
                  );
                }).toList(),
              ),
            ),
            if (_selectedRestaurantCategory == FoodVenueTypes.restaurants) ...[
              const SizedBox(height: 12),
              const _SectionTitle(title: 'تخصص المطبخ'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _CategoryChoiceButton(
                        label: FoodVenueTypes.grills,
                        selected: _selectedRestaurantCuisine ==
                            FoodVenueTypes.grills,
                        onTap: () => setState(
                          () => _selectedRestaurantCuisine =
                              FoodVenueTypes.grills,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _CategoryChoiceButton(
                        label: FoodVenueTypes.fastFood,
                        selected: _selectedRestaurantCuisine ==
                            FoodVenueTypes.fastFood,
                        onTap: () => setState(
                          () => _selectedRestaurantCuisine =
                              FoodVenueTypes.fastFood,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 16),
          const _SectionTitle(title: 'معلومات أساسية'),
          const SizedBox(height: 10),
          _Field(
              label: labels.storeNameLabelAr,
              controller: _nameController),
          _Field(
              label:
                  labels.descriptionLabelAr,
              controller: _descController,
              maxLines: 3),
          _Field(
            label: isDoctor
                ? 'رقم هاتف الطبيب'
                : isPharmacy
                    ? 'رقم التواصل'
                    : 'رقم الهاتف',
            controller: _phoneController,
            hintText: isDoctor
                ? 'رقم تواصل الطبيب'
                : isPharmacy
                    ? 'رقم تواصل الصيدلية'
                    : 'يجب أن يكون رقم واتساب فعّال',
            keyboardType: TextInputType.phone,
          ),
          if (isDoctor)
            _Field(
              label: 'رقم هاتف العيادة',
              controller: _clinicPhoneController,
              keyboardType: TextInputType.phone,
            ),
          _Field(
            label: 'رقم واتساب',
            controller: _whatsappController,
            hintText: 'اختياري — اتركه فارغاً لاستخدام نفس رقم الهاتف',
            keyboardType: TextInputType.phone,
          ),
          if (isDoctor) ...[
            const SizedBox(height: 12),
            DoctorClinicFields(
              specialties: _selectedDoctorSpecialties,
              workingDays: _selectedWorkingDays,
              shifts: _doctorShifts,
              onSpecialtiesChanged: (value) => setState(() {
                _selectedDoctorSpecialties
                  ..clear()
                  ..addAll(value);
              }),
              onWorkingDaysChanged: (value) => setState(() {
                _selectedWorkingDays
                  ..clear()
                  ..addAll(value);
              }),
              onShiftsChanged: (value) =>
                  setState(() => _doctorShifts = value),
            ),
          ],
          const SizedBox(height: 12),
          const _SectionTitle(title: 'العنوان والموقع'),
          const SizedBox(height: 6),
          const Text(
            'اكتب العنوان نصاً وحدّد الموقع على الخريطة — الاثنان مطلوبان ويظهران للزبائن.',
            style: TextStyle(
              color: Colors.grey,
              fontSize: 12,
              height: 1.5,
              fontFamily: 'Cairo',
            ),
          ),
          const SizedBox(height: 10),
          _Field(
            label: 'العنوان النصي (مطلوب)',
            controller: _addressController,
            maxLines: 2,
            hintText: 'مثال: بغداد، الكرادة، شارع ...',
          ),
          _buildStoreLocationCard(),
          const SizedBox(height: 6),
          _SectionTitle(
            title: isProfessional
                ? 'صور وصاحب المهنة'
                : 'الصور والهوية',
          ),
          const SizedBox(height: 10),
          if (isProfessional) ...[
            MerchantImageUploadSlot(
              title: 'الصورة الشخصية',
              subtitle: 'تظهر هذه الصورة في حساب التاجر وملف صاحب المهنة',
              imageRef: _profileImageBase64,
              icon: Icons.person_rounded,
              style: MerchantImageUploadStyle.row,
              onTap: _pickProfileImage,
            ),
            const SizedBox(height: 12),
            _SampleImagesRow(
              title: 'صور نماذج الأعمال',
              subtitle: 'اختياري، ويمكنك إضافة أكثر من صورة',
              imagesBase64: _workSampleImagesBase64,
              onAddTap: _pickWorkSamples,
              onRemoveTap: (index) {
                setState(() => _workSampleImagesBase64.removeAt(index));
              },
            ),
          ],
          if (isProfessional) ...[
            const SizedBox(height: 12),
            _SectionTitle(
              title: 'تخصص المهنة',
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: DummyData.professionalsSubCategories.any((category) =>
                      category.id == _selectedProfessionalCategoryId)
                  ? _selectedProfessionalCategoryId
                  : null,
              items: DummyData.professionalsSubCategories.map((profession) {
                return DropdownMenuItem<String>(
                  value: profession.id,
                  child: Text(
                    profession.titleAr,
                    style: const TextStyle(fontFamily: 'Cairo'),
                  ),
                );
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedProfessionalCategoryId = value);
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
          ],
          const SizedBox(height: 12),
          if (!isDoctor)
            MerchantWorkingHoursPicker(
              openTime: _openTime,
              closeTime: _closeTime,
              onOpenTimeChanged: (value) => setState(() => _openTime = value),
              onCloseTimeChanged: (value) => setState(() => _closeTime = value),
            ),
          const SizedBox(height: 12),
          _Field(
              label: labels.deliveryAreasLabelAr,
              controller: _deliveryAreasController,
              maxLines: 2),
          SwitchListTile(
            value: _isOpen,
            onChanged: (value) => setState(() => _isOpen = value),
            title: Text(
              'حالة ${labels.storeLabelAr}',
              style: const TextStyle(
                  fontFamily: 'Cairo', fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              _isOpen ? 'مفتوح' : 'مغلق',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _isSaving ? null : () async {
              if (_addressController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('يرجى إدخال العنوان النصي'),
                  ),
                );
                return;
              }
              if (_storeLatitude == null || _storeLongitude == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('حدد موقع المتجر على الخريطة أولاً'),
                  ),
                );
                return;
              }
              if (!isDoctor &&
                  (_openTime.trim().isEmpty || _closeTime.trim().isEmpty)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('يرجى تحديد وقت الافتتاح ووقت الإغلاق'),
                  ),
                );
                return;
              }
              if (isDoctor) {
                if (_selectedDoctorSpecialties.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('يرجى اختيار تخصص طبي واحد على الأقل'),
                    ),
                  );
                  return;
                }
                if (_selectedWorkingDays.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('يرجى اختيار أيام دوام العيادة'),
                    ),
                  );
                  return;
                }
                if (!_doctorShifts.morningEnabled &&
                    !_doctorShifts.eveningEnabled) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('فعّل فترة صباحية أو مسائية على الأقل'),
                    ),
                  );
                  return;
                }
                if (_clinicPhoneController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('يرجى إدخال رقم هاتف العيادة'),
                    ),
                  );
                  return;
                }
              }
              final contactVisibility = <String, dynamic>{
                'showPhoneToCustomers': isProfessional,
                'showWhatsAppToCustomers': isProfessional,
                'show_phone_to_customers': isProfessional,
                'show_whatsapp_to_customers': isProfessional,
              };
              final professionalInfoPayload = isProfessional
                  ? {
                      'name': _nameController.text.trim(),
                      'address': _addressController.text.trim(),
                      'latitude': _storeLatitude,
                      'longitude': _storeLongitude,
                      'phone': _phoneController.text.trim(),
                      'whatsapp': _resolveWhatsAppNumber(),
                      'openTime': _openTime,
                      'closeTime': _closeTime,
                      'profileImageBase64': _profileImageBase64,
                      'workSampleImagesBase64':
                          List<String>.from(_workSampleImagesBase64),
                      'professionId': _selectedProfessionalCategoryId,
                      'professionNameAr': _selectedProfessionalCategoryId == null
                          ? null
                          : DummyData.professionalsSubCategories
                              .firstWhere(
                                (item) => item.id == _selectedProfessionalCategoryId,
                              )
                              .titleAr,
                      'professionNameEn': _selectedProfessionalCategoryId == null
                          ? null
                          : DummyData.professionalsSubCategories
                              .firstWhere(
                                (item) => item.id == _selectedProfessionalCategoryId,
                              )
                              .titleEn,
                      'contact_visibility': contactVisibility,
                      'contactVisibility': contactVisibility,
                    }
                  : isDoctor
                      ? {
                          'specialty': _selectedDoctorSpecialties.first,
                          'specialties':
                              List<String>.from(_selectedDoctorSpecialties),
                          'workingDays': List<String>.from(_selectedWorkingDays),
                          'doctorPhone': _phoneController.text.trim(),
                          'clinicPhone': _clinicPhoneController.text.trim(),
                          'phone': _phoneController.text.trim(),
                          'whatsapp': _resolveWhatsAppNumber(),
                          'address': _addressController.text.trim(),
                          'latitude': _storeLatitude,
                          'longitude': _storeLongitude,
                          ..._doctorShifts.toPayload(),
                          'contact_visibility': contactVisibility,
                          'contactVisibility': contactVisibility,
                        }
                      : isPharmacy
                          ? {
                              'phone': _phoneController.text.trim(),
                              'whatsapp': _resolveWhatsAppNumber(),
                              'address': _addressController.text.trim(),
                              'latitude': _storeLatitude,
                              'longitude': _storeLongitude,
                              'openTime': _openTime,
                              'closeTime': _closeTime,
                              'contact_visibility': contactVisibility,
                              'contactVisibility': contactVisibility,
                            }
                          : {
                          'contact_visibility': contactVisibility,
                          'contactVisibility': contactVisibility,
                        };
              setState(() => _isSaving = true);
              try {
                await merchant.updateMerchantStore({
                'name': _nameController.text.trim(),
                'description': _descController.text.trim(),
                'phone': _phoneController.text.trim(),
                'whatsapp': _resolveWhatsAppNumber(),
                'showPhoneToCustomers': isProfessional,
                'showWhatsAppToCustomers': isProfessional,
                'show_phone_to_customers': isProfessional,
                'show_whatsapp_to_customers': isProfessional,
                'address': _addressController.text.trim(),
                'latitude': _storeLatitude,
                'longitude': _storeLongitude,
                'openTime': isDoctor ? _doctorShifts.openTime : _openTime,
                'closeTime': isDoctor ? _doctorShifts.closeTime : _closeTime,
                if (isDoctor) ...{
                  'specialty': _selectedDoctorSpecialties.first,
                  'specialties': List<String>.from(_selectedDoctorSpecialties),
                  'workingDays': List<String>.from(_selectedWorkingDays),
                  'doctorPhone': _phoneController.text.trim(),
                  'doctor_phone': _phoneController.text.trim(),
                  'clinicPhone': _clinicPhoneController.text.trim(),
                  'clinic_phone': _clinicPhoneController.text.trim(),
                  ..._doctorShifts.toPayload(),
                },
                'deliveryAreas': _deliveryAreasController.text.trim(),
                'deliveryFee':
                    int.tryParse(_deliveryFeeController.text.trim()) ??
                        merchant.merchantDeliveryFee,
                'isOpen': _isOpen,
                'coverImageBase64': _coverImageBase64,
                'logoImageBase64': _logoImageBase64,
                'restaurantCategory': _selectedRestaurantCategory,
                'serviceSubCategory':
                    _selectedRestaurantCategory == FoodVenueTypes.restaurants
                        ? _selectedRestaurantCuisine
                        : merchant.merchantStore?['serviceSubCategory'],
                'profileImageBase64': merchant.merchantActiveServiceId ==
                        'restaurant'
                    ? _logoImageBase64
                    : _profileImageBase64,
                'workSampleImagesBase64':
                    merchant.merchantActiveServiceId == 'restaurant'
                        ? const []
                        : List<String>.from(_workSampleImagesBase64),
                'professionalCategoryId': _selectedProfessionalCategoryId,
                'professionalInfo': professionalInfoPayload,
                });
                if (!context.mounted) return;
                setState(() => _isSaving = false);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم حفظ التغييرات بنجاح'),
                  ),
                );
                Navigator.of(context).pop(true);
              } catch (error) {
                if (!context.mounted) return;
                setState(() => _isSaving = false);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تعذر حفظ التغييرات: ${error.toString().replaceFirst('Exception: ', '')}',
                      style: const TextStyle(fontFamily: 'Cairo'),
                    ),
                  ),
                );
              }
            },
            child: _isSaving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'حفظ التغييرات',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRemoveService(
    BuildContext context,
    MerchantService merchant,
    String serviceId,
    String serviceTitleAr,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'حذف الخدمة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        content: Text(
          'هل تريد حذف «$serviceTitleAr» من حسابك؟\nلن تظهر للزبائن في هذا القسم، لكن بياناتك السابقة تبقى محفوظة.',
          style: const TextStyle(fontFamily: 'Cairo', height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(fontFamily: 'Cairo', color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await merchant.removeMerchantService(serviceId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حذف خدمة $serviceTitleAr')),
      );
    } catch (error) {
      if (!context.mounted) return;
      final message = error.toString().contains('SERVICE_REMOVE_LAST')
          ? 'يجب أن تبقى خدمة واحدة على الأقل في حسابك.'
          : 'تعذر حذف الخدمة. حاول مرة أخرى.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<void> _pickStoreLocation() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      CupertinoPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'تحديد موقع المتجر',
          initialLatitude: _storeLatitude,
          initialLongitude: _storeLongitude,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _storeLatitude = picked.latitude;
      _storeLongitude = picked.longitude;
    });
  }

  Widget _buildStoreLocationCard() {
    final hasLocation = _storeLatitude != null && _storeLongitude != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'موقع على الخريطة (مطلوب)',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasLocation
                ? 'تم تحديد الموقع — ${MerchantProfileFields.locationSummary(address: '', latitude: _storeLatitude, longitude: _storeLongitude)}'
                : 'حدّد موقعك على الخريطة بجانب العنوان النصي أعلاه.',
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: Colors.black87,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _pickStoreLocation,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.location_on_rounded),
            label: Text(
              hasLocation ? 'تعديل الموقع' : 'تحديد الموقع',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickProfileImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null) return;
    
    final url = await context.read<AppProvider>().uploadImage(File(picked.path));
    if (url != null) {
      setState(() {
        _profileImageBase64 = url;
      });
    }
  }

  Future<void> _pickCoverImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null) return;
    
    final url = await context.read<AppProvider>().uploadImage(File(picked.path));
    if (url != null) {
      setState(() {
        _coverImageBase64 = url;
      });
    }
  }

  Future<void> _pickLogoImage() async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null) return;
    
    final url = await context.read<AppProvider>().uploadImage(File(picked.path));
    if (url != null) {
      setState(() {
        _logoImageBase64 = url;
      });
    }
  }

  Future<void> _pickWorkSamples() async {
    final picked = await AppHelpers.pickMultiImage(context);
    if (picked.isEmpty) return;
    
    final provider = context.read<AppProvider>();
    final urls = <String>[];
    
    for (final image in picked) {
      final url = await provider.uploadImage(File(image.path));
      if (url != null) urls.add(url);
    }
    
    if (urls.isNotEmpty) {
      setState(() {
        _workSampleImagesBase64.addAll(urls);
      });
    }
  }
}

class _CategoryChoiceButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChoiceButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : const Color(0xFFF7F8FC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.accent : Colors.grey.shade200,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
            fontFamily: 'Cairo',
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w900,
        fontSize: 17,
      ),
    );
  }
}

class _SampleImagesRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<String> imagesBase64;
  final VoidCallback onAddTap;
  final void Function(int index) onRemoveTap;

  const _SampleImagesRow({
    required this.title,
    required this.subtitle,
    required this.imagesBase64,
    required this.onAddTap,
    required this.onRemoveTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(title: title),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            fontFamily: 'Cairo',
            color: Colors.grey,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 110,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: imagesBase64.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index == imagesBase64.length) {
                return GestureDetector(
                  onTap: onAddTap,
                  child: Container(
                    width: 110,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_rounded,
                            color: AppColors.accent, size: 30),
                        SizedBox(height: 6),
                        Text(
                          'إضافة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final image = imagesBase64[index];
              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: AppImage(
                      imageData: image,
                      width: 110,
                      height: 110,
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
                      onTap: () => onRemoveTap(index),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 14),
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
}

class _Field extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final int maxLines;
  final TextInputType keyboardType;
  final String? hintText;

  const _Field({
    required this.label,
    required this.controller,
    this.maxLines = 1,
    this.keyboardType = TextInputType.text,
    this.hintText,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          hintText: hintText,
          hintStyle: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            color: Color(0xFF9CA3AF),
          ),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
