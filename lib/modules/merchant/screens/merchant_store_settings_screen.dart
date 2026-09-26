import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/food_venue_types.dart';
import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../providers/app_provider.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/app_config_service.dart';
import '../../../services/supabase_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/iraq_admin_area_picker.dart';
import '../../../core/data/iraq_admin_areas.dart';
import '../../../widgets/location_picker_screen.dart';
import '../widgets/merchant_image_upload_slot.dart';
import '../widgets/merchant_working_hours_picker.dart';
import '../widgets/doctor_clinic_fields.dart';
import '../widgets/doctor_working_hours_picker.dart';
import 'merchant_setup_screen.dart';
import 'merchant_shell.dart';
import '../../../widgets/exit_confirm_scope.dart';

class MerchantStoreSettingsScreen extends StatefulWidget {
  const MerchantStoreSettingsScreen({
    super.key,
    this.requireCompletion = false,
    this.embeddedInShell = false,
  });

  /// عند true: لا يُسمح بمغادرة الصفحة حتى اكتمال البيانات الإلزامية.
  final bool requireCompletion;

  /// داخل CustomerStoreShell — بدون زر رجوع مكرر.
  final bool embeddedInShell;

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
  late final TextEditingController _ratePerKmController;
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
  String? _selectedServiceSubCategory;
  double? _storeLatitude;
  double? _storeLongitude;
  String? _selectedGovernorateId;
  String? _selectedDistrictId;
  String? _selectedLocalityId;
  bool _isSaving = false;
  bool _isSwitchingService = false;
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
    _ratePerKmController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _populateFromProvider());
  }

  void _populateFromProvider() {
    final merchant = context.merchantProvider;
    _reloadFormFromActiveService(merchant);
    _syncSavedSnapshot(merchant);
  }

  void _reloadFormFromActiveService(MerchantService merchant) {
    _nameController.text = merchant.merchantStoreName;
    _descController.text = merchant.merchantDescription;
    _phoneController.text = PhoneUtils.toLocalDisplay(merchant.merchantPhone);
    _whatsappController.text = PhoneUtils.toLocalDisplay(
      (merchant.merchantStore?['whatsapp'] as String?)?.trim() ?? '',
    );
    _addressController.text = merchant.merchantAddress;
    final store = merchant.merchantStore;
    var areaIds = IraqAdminAreaPicker.idsFromNames(
      governorate: store?['governorate']?.toString(),
      district: store?['district']?.toString(),
      locality: store?['locality']?.toString(),
    );
    if (areaIds.governorateId == null || areaIds.localityId == null) {
      final inferred = IraqAdminAreas.inferSelectableFromText(
        store?['area']?.toString(),
      );
      if (inferred != null) {
        areaIds = IraqAdminAreaPicker.idsFromNames(
          governorate: inferred.governorate,
          district: inferred.district,
          locality: inferred.locality,
        );
      }
    }
    _selectedGovernorateId = areaIds.governorateId;
    _selectedDistrictId = areaIds.districtId;
    _selectedLocalityId = areaIds.localityId;
    _openTime = merchant.merchantOpenTime;
    _closeTime = merchant.merchantCloseTime;
    _deliveryAreasController.text = merchant.merchantDeliveryAreas;
    _deliveryFeeController.text = merchant.merchantDeliveryFee.toString();
    _ratePerKmController.text =
        (merchant.merchantRatePerKm ??
                AppConfigService.instance.deliveryFeeDefaultRatePerKmIqd)
            .toString();
    _isOpen = merchant.isMerchantStoreOpen;
    if (!_contactVisibilityInitialized) {
      _showPhoneToCustomers = merchant.merchantShowPhoneToCustomers;
      _showWhatsAppToCustomers = merchant.merchantShowWhatsAppToCustomers;
      _contactVisibilityInitialized = true;
    }
    _coverImageBase64 =
        ImageStorageService.merchantUploadedImageRef(merchant.merchantCoverImage);
    _logoImageBase64 =
        ImageStorageService.merchantUploadedImageRef(merchant.merchantLogoImage);
    _profileImageBase64 =
        ImageStorageService.merchantUploadedImageRef(
          merchant.merchantProfileImageBase64,
        );
    _selectedProfessionalCategoryId = merchant.merchantProfessionalCategoryId;
    final parsedVenue = FoodVenueTypes.parseStoredVenue(
      restaurantCategory:
          merchant.merchantStore?['restaurantCategory']?.toString() ??
              merchant.merchantStore?['restaurant_category']?.toString(),
      serviceSubCategory:
          merchant.merchantStore?['serviceSubCategory']?.toString() ??
              merchant.merchantStore?['service_sub_category']?.toString() ??
              merchant.merchantStore?['restaurantCuisine']?.toString() ??
              merchant.merchantStore?['restaurant_cuisine']?.toString(),
    );
    _selectedRestaurantCategory =
        parsedVenue.venue.isEmpty ? null : parsedVenue.venue;
    _selectedRestaurantCuisine =
        parsedVenue.cuisine.isEmpty ? null : parsedVenue.cuisine;
    _selectedServiceSubCategory =
        merchant.merchantStore?['serviceSubCategory']?.toString() ??
            merchant.merchantStore?['service_sub_category']?.toString();
    _storeLatitude = merchant.merchantLatitude;
    _storeLongitude = merchant.merchantLongitude;
    _selectedDoctorSpecialties
      ..clear()
      ..addAll(MerchantProfileFields.specialties(merchant.merchantStore));
    _selectedWorkingDays
      ..clear()
      ..addAll(MerchantProfileFields.workingDayIds(merchant.merchantStore));
    _doctorShifts = DoctorShiftHours.fromMap(merchant.merchantStore);
    final info = store?['professionalInfo'] ?? store?['professional_info'];
    final infoMap = info is Map ? Map<String, dynamic>.from(info) : null;
    _clinicPhoneController.text = PhoneUtils.toLocalDisplay(
      (store?['clinicPhone'] ??
                  store?['clinic_phone'] ??
                  infoMap?['clinicPhone'] ??
                  infoMap?['clinic_phone'] ??
                  '')
              .toString()
              .trim(),
    );
    _workSampleImagesBase64
      ..clear()
      ..addAll(
        merchant.merchantWorkSampleImagesBase64.where(
          ImageStorageService.isMerchantUploadedImage,
        ),
      );
  }

  String _resolveWhatsAppNumber() {
    final whatsapp = _whatsappController.text.trim();
    if (whatsapp.isNotEmpty) return whatsapp;
    return _phoneController.text.trim();
  }

  String? _savedFormSnapshot;

  void _syncSavedSnapshot(MerchantService merchant) {
    _savedFormSnapshot = _captureFormSnapshot(merchant);
  }

  String _captureFormSnapshot(MerchantService merchant) {
    return jsonEncode({
      'activeService': merchant.merchantActiveServiceId,
      'name': _nameController.text.trim(),
      'desc': _descController.text.trim(),
      'phone': _phoneController.text.trim(),
      'whatsapp': _whatsappController.text.trim(),
      'address': _addressController.text.trim(),
      'governorate': _selectedGovernorateId ?? '',
      'district': _selectedDistrictId ?? '',
      'locality': _selectedLocalityId ?? '',
      'openTime': _openTime.trim(),
      'closeTime': _closeTime.trim(),
      'deliveryAreas': _deliveryAreasController.text.trim(),
      'deliveryFee': _deliveryFeeController.text.trim(),
      'isOpen': _isOpen,
      'lat': _storeLatitude,
      'lng': _storeLongitude,
      'cover': _coverImageBase64 ?? '',
      'logo': _logoImageBase64 ?? '',
      'profile': _profileImageBase64 ?? '',
      'restaurantCategory': _selectedRestaurantCategory ?? '',
      'restaurantCuisine': _selectedRestaurantCuisine ?? '',
      'serviceSubCategory': _selectedServiceSubCategory ?? '',
      'professionalCategoryId': _selectedProfessionalCategoryId ?? '',
      'doctorSpecialties': _selectedDoctorSpecialties,
      'workingDays': _selectedWorkingDays,
      'clinicPhone': _clinicPhoneController.text.trim(),
      'workSamples': _workSampleImagesBase64,
      'doctorShifts': _doctorShifts.toPayload(),
    });
  }

  bool _hasUnsavedChanges(MerchantService merchant) {
    if (_savedFormSnapshot == null) return false;
    return _captureFormSnapshot(merchant) != _savedFormSnapshot;
  }

  Future<String?> _promptUnsavedChanges() async {
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'حفظ التغييرات؟',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'لديك تغييرات لم تُحفظ. هل تريد حفظها قبل المغادرة؟',
          style: TextStyle(fontFamily: 'Cairo', height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('لا', style: TextStyle(fontFamily: 'Cairo')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('حفظ', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  Future<bool> _handleLeaveRequest(MerchantService merchant) async {
    if (!_hasUnsavedChanges(merchant)) return true;
    final choice = await _promptUnsavedChanges();
    if (choice == null) return false;
    if (choice == 'discard') return true;
    if (choice == 'save') {
      return _saveStoreSettings(merchant, popOnSuccess: false);
    }
    return false;
  }

  bool _showsCourierRatePerKm(MerchantService merchant) {
    final id = normalizeMerchantServiceId(merchant.merchantActiveServiceId);
    return id == 'restaurant' || id == 'product';
  }

  Future<bool> _saveStoreSettings(
    MerchantService merchant, {
    bool popOnSuccess = true,
  }) async {
    final store = merchant.merchantStore;
    final subCategory = (_selectedServiceSubCategory ??
            store?['serviceSubCategory'] ??
            store?['service_sub_category'] ??
            '')
        .toString()
        .trim();
    final isProfessional = merchant.merchantActiveServiceId == 'professionals';
    final isDoctor = merchant.merchantActiveServiceId == 'beauty' &&
        subCategory == 'أطباء وعيادات';
    final isPharmacy = merchant.merchantActiveServiceId == 'beauty' &&
        subCategory == 'صيدلية';
    final isBeauty = merchant.merchantActiveServiceId == 'beauty';
    final hideFee = merchantServiceHidesDeliveryFee(
      merchant.merchantActiveServiceId,
      subCategory,
    );

    if (_showsCourierRatePerKm(merchant)) {
      final minRate = AppConfigService.instance.deliveryFeeMinPerKmIqd;
      final maxRate = AppConfigService.instance.deliveryFeeMaxPerKmIqd;
      final rate = int.tryParse(_ratePerKmController.text.trim());
      if (rate == null || rate < minRate || rate > maxRate) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'أجرة الكيلومتر يجب أن تكون بين $minRate و $maxRate د.ع',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return false;
      }
    }

    if (isBeauty &&
        (_selectedServiceSubCategory == null ||
            _selectedServiceSubCategory!.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يرجى اختيار تخصص النشاط (أطباء وعيادات، صيدلية، أو صالون)',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return false;
    }
    if (merchant.merchantActiveServiceId == 'restaurant') {
      if (_selectedRestaurantCategory == null ||
          !FoodVenueTypes.merchantVenueOptions
              .contains(_selectedRestaurantCategory)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'يرجى اختيار نوع المنشأة (مطاعم، كافيهات، أو مخابز ومعجنات)',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return false;
      }
      if (_selectedRestaurantCategory == FoodVenueTypes.restaurants &&
          (_selectedRestaurantCuisine == null ||
              !FoodVenueTypes.restaurantCuisineOptions
                  .contains(_selectedRestaurantCuisine))) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'يرجى اختيار تخصص المطبخ (مشويات أو وجبات سريعة)',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return false;
      }
    }
    if (_addressController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال العنوان النصي')),
      );
      return false;
    }
    final selectedArea = IraqAdminAreaPicker.resolve(
      governorateId: _selectedGovernorateId,
      districtId: _selectedDistrictId,
      localityId: _selectedLocalityId,
    );
    if (selectedArea == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'اختر منطقة متاحة: الصويرة أو المزرعة أو التنمية',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return false;
    }
    if (_storeLatitude == null || _storeLongitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حدد موقع المتجر على الخريطة أولاً')),
      );
      return false;
    }
    if (!isDoctor &&
        (_openTime.trim().isEmpty || _closeTime.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى تحديد وقت الافتتاح ووقت الإغلاق'),
        ),
      );
      return false;
    }
    if (isDoctor) {
      if (_selectedDoctorSpecialties.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى اختيار تخصص طبي واحد على الأقل'),
          ),
        );
        return false;
      }
      if (_selectedWorkingDays.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى اختيار أيام دوام العيادة'),
          ),
        );
        return false;
      }
      if (!_doctorShifts.morningEnabled && !_doctorShifts.eveningEnabled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('فعّل فترة صباحية أو مسائية على الأقل'),
          ),
        );
        return false;
      }
      if (_clinicPhoneController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى إدخال رقم هاتف العيادة')),
        );
        return false;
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
                'specialties': List<String>.from(_selectedDoctorSpecialties),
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
        'governorate': IraqAdminAreaPicker.resolve(
              governorateId: _selectedGovernorateId,
              districtId: _selectedDistrictId,
              localityId: _selectedLocalityId,
            )?.governorateNameAr ??
            '',
        'district': IraqAdminAreaPicker.resolve(
              governorateId: _selectedGovernorateId,
              districtId: _selectedDistrictId,
              localityId: _selectedLocalityId,
            )?.districtNameAr ??
            '',
        'locality': IraqAdminAreaPicker.resolve(
              governorateId: _selectedGovernorateId,
              districtId: _selectedDistrictId,
              localityId: _selectedLocalityId,
            )?.localityNameAr ??
            '',
        'area': IraqAdminAreaPicker.resolve(
              governorateId: _selectedGovernorateId,
              districtId: _selectedDistrictId,
              localityId: _selectedLocalityId,
            )?.areaLabel ??
            '',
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
        'deliveryFee': hideFee
            ? 0
            : int.tryParse(_deliveryFeeController.text.trim()) ??
                merchant.merchantDeliveryFee,
        'ratePerKm': _showsCourierRatePerKm(merchant)
            ? (int.tryParse(_ratePerKmController.text.trim()) ??
                merchant.merchantRatePerKm ??
                AppConfigService.instance.deliveryFeeDefaultRatePerKmIqd)
            : merchant.merchantRatePerKm,
        'rate_per_km': _showsCourierRatePerKm(merchant)
            ? (int.tryParse(_ratePerKmController.text.trim()) ??
                merchant.merchantRatePerKm ??
                AppConfigService.instance.deliveryFeeDefaultRatePerKmIqd)
            : merchant.merchantRatePerKm,
        'isOpen': _isOpen,
        'coverImageBase64': _coverImageBase64,
        'logoImageBase64': _logoImageBase64,
        'restaurantCategory': _selectedRestaurantCategory,
        'restaurant_category': _selectedRestaurantCategory,
        if (_selectedRestaurantCategory == FoodVenueTypes.restaurants) ...{
          'restaurantCuisine': _selectedRestaurantCuisine,
          'restaurant_cuisine': _selectedRestaurantCuisine,
          'serviceSubCategory': _selectedRestaurantCuisine,
          'service_sub_category': _selectedRestaurantCuisine,
        } else ...{
          'restaurantCuisine': null,
          'restaurant_cuisine': null,
          'serviceSubCategory': isBeauty
              ? _selectedServiceSubCategory
              : merchant.merchantStore?['serviceSubCategory'],
          'service_sub_category': isBeauty
              ? _selectedServiceSubCategory
              : merchant.merchantStore?['service_sub_category'],
        },
        'profileImageBase64': _profileImageBase64,
        'workSampleImagesBase64':
            merchant.merchantActiveServiceId == 'restaurant'
                ? const []
                : List<String>.from(_workSampleImagesBase64),
        if (isProfessional) ...{
          'professionalCategoryId': _selectedProfessionalCategoryId,
          'professionalInfo': professionalInfoPayload,
        } else if (isDoctor || isPharmacy) ...{
          'professionalInfo': professionalInfoPayload,
        },
      });
      if (!mounted) return false;
      _reloadFormFromActiveService(merchant);
      _syncSavedSnapshot(merchant);
      setState(() => _isSaving = false);
      if (popOnSuccess) {
        if (widget.requireCompletion) {
          final remaining = merchant.merchantProfileCompletionBlockers;
          if (remaining.isEmpty) {
            if (!mounted) return true;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute<void>(
                builder: (_) => const ExitConfirmScope(
                  child: MerchantShell(),
                ),
              ),
              (_) => false,
            );
            return true;
          }
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          await _showMissingFieldsDialog(remaining);
          if (!mounted) return true;
          setState(() {});
          return true;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ التغييرات بنجاح')),
        );
        Navigator.of(context).pop(true);
      }
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذر حفظ التغييرات: ${error.toString().replaceFirst('Exception: ', '')}',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return false;
    }
  }

  Future<void> _showMissingFieldsDialog(List<String> remaining) async {
    if (!mounted || remaining.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          remaining.length == 1
              ? 'ينقصك عنصر واحد'
              : 'ينقصك ${remaining.length} عناصر',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w900,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'أكمل البيانات التالية ثم اضغط حفظ مرة أخرى:',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              ...remaining.asMap().entries.map((entry) {
                final index = entry.key + 1;
                final text = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$index)',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFE65100),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          text,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'حسناً — سأكمل الآن',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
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
    _ratePerKmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final serviceIds = merchant.merchantServiceIds;
    final availableToAdd = MarketplaceCatalog.merchantAvailableCategories
        .where((category) => !serviceIds.contains(category.id))
        .toList();
    final isProfessional = merchant.merchantActiveServiceId == 'professionals';
    final store = merchant.merchantStore;
    final subCategory = (_selectedServiceSubCategory ??
            store?['serviceSubCategory'] ??
            store?['service_sub_category'] ??
            '')
        .toString()
        .trim();
    final labels = merchantServiceLabelsForStore(
      merchant.merchantActiveServiceId,
      subCategory,
    );
    final isDoctor = merchant.merchantActiveServiceId == 'beauty' &&
        subCategory == 'أطباء وعيادات';
    final isPharmacy = merchant.merchantActiveServiceId == 'beauty' &&
        subCategory == 'صيدلية';
    final isBeauty = merchant.merchantActiveServiceId == 'beauty';
    const beautySubCategories = [
      'صالون رجالي',
      'صالون نسائي',
      'أطباء وعيادات',
    ];

    final completionBlockers = widget.requireCompletion
        ? merchant.merchantProfileCompletionBlockers
        : const <String>[];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (!context.mounted) return;
        if (widget.requireCompletion) {
          final remaining = merchant.merchantProfileCompletionBlockers;
          if (remaining.isNotEmpty) {
            await _showMissingFieldsDialog(remaining);
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'أكمل البيانات الناقصة في حسابك للمتابعة.',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
            ),
          );
          return;
        }
        if (await _handleLeaveRequest(merchant)) {
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.scaffold,
          body: Column(
            children: [
              _SettingsHeader(
                title: widget.requireCompletion
                    ? 'إكمال بيانات الحساب'
                    : labels.storeSettingsTitleAr,
                showBack:
                    !widget.requireCompletion && !widget.embeddedInShell,
                onBack: _isSaving
                    ? null
                    : () async {
                        if (await _handleLeaveRequest(merchant)) {
                          if (context.mounted) Navigator.of(context).pop();
                        }
                      },
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                  children: [
          if (completionBlockers.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'بيانات ناقصة — يرجى إكمالها:',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: Color(0xFFE65100),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...completionBlockers.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '• ',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              color: Color(0xFFE65100),
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13.5,
                                height: 1.45,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF5D4037),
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
            const SizedBox(height: 12),
          ],
          _SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إدارة الخدمات',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'يمكنك إضافة خدمة جديدة، تشغيلها أو إيقافها، أو حذفها (مع بقاء خدمة واحدة على الأقل).',
                  style: TextStyle(
                    color: Color(0xFF6B7C80),
                    fontSize: 12,
                    height: 1.5,
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w600,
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
                        color: const Color(0xFFF7F9FA),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected
                              ? AppColors.primary.withValues(alpha: 0.45)
                              : const Color(0xFFE4EAEC),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _isSwitchingService || _isSaving
                                  ? null
                                  : () async {
                                      if (!await _handleLeaveRequest(
                                          merchant)) {
                                        return;
                                      }
                                      setState(() => _isSwitchingService = true);
                                      try {
                                        await merchant
                                            .setMerchantActiveService(serviceId);
                                        if (!mounted) return;
                                        setState(() {
                                          _reloadFormFromActiveService(
                                              merchant);
                                          _syncSavedSnapshot(merchant);
                                        });
                                      } finally {
                                        if (mounted) {
                                          setState(
                                              () => _isSwitchingService = false);
                                        }
                                      }
                                    },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            service.titleAr,
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontWeight: FontWeight.w800,
                                              color: selected
                                                  ? AppColors.accent
                                                  : Theme.of(context)
                                                              .brightness ==
                                                          Brightness.dark
                                                      ? Colors.white
                                                      : Colors.black87,
                                            ),
                                          ),
                                        ),
                                        if (_isSwitchingService)
                                          const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                      ],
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
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : const Color(0xFF1A1A1A),
                          ),
                        ),
                        onPressed: () async {
                          if (!await _handleLeaveRequest(merchant)) return;
                          if (!context.mounted) return;
                          final completed = await Navigator.of(context).push<bool>(
                            CupertinoPageRoute(
                              builder: (_) => MerchantSetupScreen(
                                initialServiceId: category.id,
                                addServiceMode: true,
                              ),
                            ),
                          );
                          if (!context.mounted) return;
                          if (completed == true) {
                            setState(() {
                              _reloadFormFromActiveService(merchant);
                              _syncSavedSnapshot(merchant);
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'تم إعداد خدمة ${category.titleAr} بنجاح.',
                                ),
                              ),
                            );
                          }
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
            onRemove: _removeCoverImage,
          ),
          const SizedBox(height: 12),
          MerchantImagePreviewBanner(
            title: labels.logoLabelAr,
            imageRef: _logoImageBase64,
            onRemove: _removeLogoImage,
          ),
          const SizedBox(height: 12),
          MerchantImageUploadSlot(
            title: labels.coverLabelAr,
            subtitle: 'اختر ${labels.coverLabelAr}',
            imageRef: _coverImageBase64,
            icon: Icons.storefront_rounded,
            style: MerchantImageUploadStyle.row,
            onTap: _pickCoverImage,
            onRemove: _removeCoverImage,
          ),
          const SizedBox(height: 12),
          MerchantImageUploadSlot(
            title: labels.logoLabelAr,
            subtitle: 'اختر ${labels.logoLabelAr}',
            imageRef: _logoImageBase64,
            icon: Icons.badge_rounded,
            style: MerchantImageUploadStyle.row,
            onTap: _pickLogoImage,
            onRemove: _removeLogoImage,
          ),
          if (merchant.merchantActiveServiceId == 'restaurant') ...[
            const SizedBox(height: 16),
            const _SectionTitle(title: 'نوع المنشأة'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE4EAEC)),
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
          if (isBeauty) ...[
            const SizedBox(height: 16),
            const _SectionTitle(title: 'تخصص النشاط'),
            const SizedBox(height: 6),
            const Text(
              'اختر أطباء وعيادات أو صيدلية أو صالون ليظهر حسابك في القسم الصحيح للزبائن.',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
                height: 1.5,
                fontFamily: 'Cairo',
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: beautySubCategories.map((sub) {
                  final selected = _selectedServiceSubCategory == sub;
                  return _CategoryChoiceButton(
                    label: sub,
                    selected: selected,
                    onTap: () => setState(() {
                      _selectedServiceSubCategory = sub;
                      if (sub != 'أطباء وعيادات') {
                        _selectedDoctorSpecialties.clear();
                        _selectedWorkingDays.clear();
                      }
                    }),
                  );
                }).toList(),
              ),
            ),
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
            'اختر المنطقة ثم اكتب العنوان وحدّد الموقع على الخريطة.',
            style: TextStyle(
              color: Colors.grey,
              fontSize: 12,
              height: 1.5,
              fontFamily: 'Cairo',
            ),
          ),
          const SizedBox(height: 10),
          IraqAdminAreaPicker(
            governorateId: _selectedGovernorateId,
            districtId: _selectedDistrictId,
            localityId: _selectedLocalityId,
            onGovernorateChanged: (value) {
              setState(() {
                _selectedGovernorateId = value;
                _selectedDistrictId = null;
                _selectedLocalityId = null;
              });
            },
            onDistrictChanged: (value) {
              setState(() {
                _selectedDistrictId = value;
                _selectedLocalityId = null;
              });
            },
            onLocalityChanged: (value) {
              setState(() => _selectedLocalityId = value);
            },
          ),
          _Field(
            label: 'العنوان النصي (مطلوب)',
            controller: _addressController,
            maxLines: 2,
            hintText: 'مثال: حي السراي — قرب الجامع',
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
              onRemove: _removeProfileImage,
            ),
            const SizedBox(height: 12),
            _SampleImagesRow(
              title: 'صور نماذج الأعمال',
              subtitle: 'اختياري، ويمكنك إضافة أكثر من صورة',
              imagesBase64: _workSampleImagesBase64,
              onAddTap: _pickWorkSamples,
              onRemoveTap: _removeWorkSampleImage,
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
          if (_showsCourierRatePerKm(merchant)) ...[
            const SizedBox(height: 12),
            _Field(
              label:
                  'أجرة الكيلومتر (د.ع) — من ${AppConfigService.instance.deliveryFeeMinPerKmIqd} إلى ${AppConfigService.instance.deliveryFeeMaxPerKmIqd}',
              controller: _ratePerKmController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 6),
            Text(
              'الحد الأدنى للتوصيل: ${AppConfigService.instance.deliveryFeeMinIqd} د.ع. لا ينطبق على طلبات بازار ومطاعم الغيث.',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: Color(0xFF667085),
                height: 1.4,
              ),
            ),
          ],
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
          if (widget.embeddedInShell &&
              (merchant.merchantActiveServiceId == 'restaurant' ||
                  merchant.merchantActiveServiceId == 'product')) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _isSaving
                  ? null
                  : () => _confirmDeleteCustomerStore(merchant),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Color(0xFFFFCDD2)),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(
                merchant.merchantActiveServiceId == 'restaurant'
                    ? 'حذف مطعمي نهائياً'
                    : 'حذف متجري نهائياً',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
                  ],
                ),
              ),
              _SettingsFooterCta(
                saving: _isSaving,
                bottomInset: MediaQuery.viewPaddingOf(context).bottom,
                onPressed: () => _saveStoreSettings(merchant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteCustomerStore(MerchantService merchant) async {
    final isRestaurant = merchant.merchantActiveServiceId == 'restaurant';
    final title = isRestaurant ? 'حذف المطعم' : 'حذف المتجر';
    final body = isRestaurant
        ? 'هل تريد حذف مطعمك/كوفيك نهائياً مع المنيو؟\nلن يظهر للزبائن بعد الحذف.'
        : 'هل تريد حذف متجرك نهائياً مع كل منتجاته؟\nلن يظهر للزبائن بعد الحذف.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        content: Text(
          body,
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
            child: const Text(
              'حذف',
              style: TextStyle(fontFamily: 'Cairo', color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);
    try {
      if (isRestaurant) {
        await SupabaseService.deleteCustomerRestaurant();
      } else {
        await SupabaseService.deleteCustomerShoppingStore();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isRestaurant ? 'تم حذف المطعم.' : 'تم حذف المتجر.',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      Navigator.of(context, rootNavigator: true).pop();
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
      if (mounted) setState(() => _isSaving = false);
    }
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

  /// يحذف صورة مرفوعة ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  void _removeProfileImage() => setState(() => _profileImageBase64 = null);

  void _removeCoverImage() => setState(() => _coverImageBase64 = null);

  void _removeLogoImage() => setState(() => _logoImageBase64 = null);

  void _removeWorkSampleImage(int index) {
    if (index < 0 || index >= _workSampleImagesBase64.length) return;
    setState(() => _workSampleImagesBase64.removeAt(index));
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
            color: selected
                ? Colors.white
                : Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : Colors.black87,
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
        fontSize: 14.5,
        color: AppColors.textPrimary,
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
                    left: 6,
                    child: ImageRemoveButton(
                      onRemove: () => onRemoveTap(index),
                      padding: 5,
                      iconSize: 15,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFF6B7C80),
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: keyboardType,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF9AA8AB),
              ),
              filled: true,
              fillColor: const Color(0xFFF7F9FA),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: Color(0xFFE4EAEC), width: 1.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: Color(0xFFE4EAEC), width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final Widget child;

  const _SettingsCard({required this.child});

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

class _SettingsHeader extends StatelessWidget {
  final String title;
  final bool showBack;
  final VoidCallback? onBack;

  const _SettingsHeader({
    required this.title,
    required this.showBack,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryLight, AppColors.primaryDark],
        ),
      ),
      child: Row(
        children: [
          if (showBack) ...[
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
          ],
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsFooterCta extends StatelessWidget {
  final bool saving;
  final double bottomInset;
  final VoidCallback onPressed;

  const _SettingsFooterCta({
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
            gradient: const LinearGradient(
              colors: [AppColors.accentDark, AppColors.accent],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.38),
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
                : const Text(
                    'حفظ التغييرات',
                    style: TextStyle(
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
