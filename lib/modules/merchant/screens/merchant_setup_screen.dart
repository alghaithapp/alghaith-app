import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/food_venue_types.dart';
import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../providers/app_provider.dart';
import '../providers/merchant_provider_context.dart';
import '../../../services/image_storage_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/app_logo.dart';
import '../../../widgets/iraq_admin_area_picker.dart';
import '../../../widgets/location_picker_screen.dart';
import '../widgets/merchant_image_upload_slot.dart';
import '../widgets/merchant_working_hours_picker.dart';
import '../widgets/doctor_clinic_fields.dart';
import '../widgets/doctor_working_hours_picker.dart';

class MerchantSetupScreen extends StatefulWidget {
  final String? initialServiceId;
  final bool addServiceMode;

  const MerchantSetupScreen({
    super.key,
    this.initialServiceId,
    this.addServiceMode = false,
  });

  @override
  State<MerchantSetupScreen> createState() => _MerchantSetupScreenState();
}

class _MerchantSetupScreenState extends State<MerchantSetupScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _whatsappController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _doctorNameController = TextEditingController();
  final TextEditingController _clinicPhoneController = TextEditingController();
  String _openTime = '';
  String _closeTime = '';
  final TextEditingController _deliveryFeeController = TextEditingController();
  final TextEditingController _ratePerKmController = TextEditingController();
  /// public | private — فقط لخدمات التوصيل (مطعم/متجر).
  String _courierMode = 'public';

  bool _isSaving = false;
  int _uploadingImageCount = 0;
  final List<String> _selectedServiceIds = [];
  String? _coverImageBase64;
  String? _logoImageBase64;
  String? _profileImageBase64;
  final List<String> _workSampleImagesBase64 = [];
  String? _selectedProfessionalCategoryId;
  String? _selectedCarServiceSpecialty;
  String? _selectedRestaurantCategory;
  String? _selectedRestaurantCuisine;
  String? _selectedServiceSubCategory;
  final List<String> _selectedDoctorSpecialties = [];
  final List<String> _selectedWorkingDays = [];
  DoctorShiftHours _doctorShifts = DoctorShiftHours.defaults;
  double? _storeLatitude;
  double? _storeLongitude;
  String? _selectedGovernorateId;
  String? _selectedDistrictId;
  String? _selectedLocalityId;

  String get _primaryServiceId =>
      _selectedServiceIds.isEmpty ? 'product' : _selectedServiceIds.first;

  String _resolveWhatsAppNumber() {
    final whatsapp = _whatsappController.text.trim();
    if (whatsapp.isNotEmpty) return whatsapp;
    return _phoneController.text.trim();
  }

  bool get _isUploadingImages => _uploadingImageCount > 0;

  String? _resolvedProfessionalProfileImage() {
    return ImageStorageService.merchantUploadedImageRef(_profileImageBase64);
  }

  Future<String?> _uploadSetupImage(File file) async {
    final merchant = context.merchantProvider;
    final ownerId = merchant.merchantPhone.trim().isNotEmpty
        ? merchant.merchantPhone.trim()
        : _phoneController.text.trim();
    return ImageStorageService.uploadImageFile(
      file,
      ownerType: 'user',
      ownerId: ownerId.isNotEmpty ? ownerId : null,
      role: 'gallery',
    );
  }

  Future<void> _pickSetupImage({
    required void Function(String url) onUploaded,
    required String errorMessage,
  }) async {
    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;
    setState(() => _uploadingImageCount += 1);
    try {
      final url = await _uploadSetupImage(File(picked.path));
      if (!mounted) return;
      if (url == null ||
          url.trim().isEmpty ||
          !ImageStorageService.isMerchantUploadedImage(url)) {
        _showMessage(errorMessage);
        return;
      }
      setState(() => onUploaded(url.trim()));
    } finally {
      if (mounted) {
        setState(() => _uploadingImageCount -= 1);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _phoneController.dispose();
    _whatsappController.dispose();
    _addressController.dispose();
    _doctorNameController.dispose();
    _clinicPhoneController.dispose();
    _deliveryFeeController.dispose();
    _ratePerKmController.dispose();
    super.dispose();
  }

  bool get _isProfessionalSetup =>
      _selectedServiceIds.contains('professionals');

  bool get _awaitingProfessionPick =>
      _isProfessionalSetup &&
      (_selectedProfessionalCategoryId == null ||
          _selectedProfessionalCategoryId!.isEmpty);

  /// بعد اختيار «الصحة والجمال» نطلب التخصص أولاً قبل أي حقل باسم متجر.
  bool get _awaitingBeautySubCategoryPick =>
      _isBeautySetup &&
      (_selectedServiceSubCategory == null ||
          _selectedServiceSubCategory!.trim().isEmpty);

  bool get _awaitingCarServiceSpecialty =>
      _isProfessionalSetup &&
      _selectedProfessionalCategoryId == 'car_services' &&
      (_selectedCarServiceSpecialty == null ||
          _selectedCarServiceSpecialty!.isEmpty);

  bool get _isRestaurantSetup => _primaryServiceId == 'restaurant';

  /// خدمات الجمال تُعرض كملف خدمة (صورة + هاتف + واتساب + ساعات) لا كمتجر منتجات
  bool get _isBeautySetup => _primaryServiceId == 'beauty';

  bool get _isDoctorSetup =>
      _isBeautySetup && _selectedServiceSubCategory == 'أطباء وعيادات';

  bool get _isPharmacySetup =>
      _isBeautySetup && _selectedServiceSubCategory == 'صيدلية';

  bool get _isCarsSetup => _primaryServiceId == 'cars';

  static const String _carsShowroomSubCategory = 'بيع سيارات';

  static const List<String> _realEstateSubCategories = ['بيع', 'إيجار'];

  bool get _hasServiceSubCategories =>
      const {'beauty', 'cars_request', 'real_estate', 'tourism'}
          .contains(_primaryServiceId);

  List<String> get _serviceSubCategories {
    switch (_primaryServiceId) {
      case 'beauty':
        return ['صالون رجالي', 'صالون نسائي', 'أطباء وعيادات', 'صيدلية'];
      case 'cars':
        return [_carsShowroomSubCategory];
      case 'cars_request':
        return ['4 راكب', '11 راكب', 'حمل', 'باص'];
      case 'real_estate':
        return _realEstateSubCategories;
      case 'tourism':
        return ['رحلات', 'فنادق', 'تأشيرات'];
      default:
        return [];
    }
  }

  String get _serviceSubCategoryLabel {
    switch (_primaryServiceId) {
      case 'beauty': return 'تخصص النشاط';
      case 'cars': return 'نوع نشاط المعرض';
      case 'cars_request': return 'نوع خدمة الطلب';
      case 'real_estate': return 'نوع نشاط المكتب';
      case 'tourism': return 'نوع الخدمة السياحية';
      default: return 'التخصص';
    }
  }

  String _locationTitleFor(String serviceId) {
    switch (serviceId) {
      case 'bazar_ghaith':
        return 'لوكيشن متجرك في بازار الغيث';
      case 'restaurant':
        return 'لوكيشن المطعم على الخريطة';
      case 'product':
        return 'لوكيشن المتجر على الخريطة';
      case 'offers':
      case 'professionals':
      case 'tourism':
        return 'موقعك الحالي على الخريطة';
      case 'beauty':
        return _isDoctorSetup
            ? 'لوكيشن العيادة على الخريطة'
            : _isPharmacySetup
                ? 'لوكيشن الصيدلية على الخريطة'
                : merchantIsSalonSubCategory(_selectedServiceSubCategory)
                    ? 'لوكيشن الصالون على الخريطة'
                    : 'تحديد موقعك على الخريطة';
      default:
        return 'تحديد موقعك على الخريطة';
    }
  }

  bool get _showsStoreBrandingImages =>
      _selectedServiceIds.contains('restaurant') ||
      _selectedServiceIds.contains('product');

  String get _brandingServiceId {
    if (_selectedServiceIds.contains('restaurant')) return 'restaurant';
    if (_selectedServiceIds.contains('product')) return 'product';
    return _primaryServiceId;
  }

  void _bootstrapAddServiceMode() {
    final rawId = widget.initialServiceId?.trim() ?? '';
    if (rawId.isEmpty) return;
    if (rawId == 'pharmacy') {
      _selectedServiceIds
        ..clear()
        ..add('beauty');
      _selectedServiceSubCategory = 'صيدلية';
      return;
    }
    _selectedServiceIds
      ..clear()
      ..add(rawId);
    if (rawId == 'beauty') {
      _selectedServiceSubCategory = null;
      _selectedDoctorSpecialties.clear();
      _selectedWorkingDays.clear();
    } else if (rawId == 'cars') {
      _selectedServiceSubCategory = _carsShowroomSubCategory;
    } else if (rawId == 'professionals') {
      _selectedProfessionalCategoryId = null;
      _selectedCarServiceSpecialty = null;
    } else {
      _selectedServiceSubCategory = null;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.addServiceMode) {
      _bootstrapAddServiceMode();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.addServiceMode) {
        _syncSetupSnapshot();
        return;
      }
      final merchant = context.merchantProvider;
      if (_nameController.text.isEmpty)
        _nameController.text = merchant.merchantStoreName;
      if (_descController.text.isEmpty)
        _descController.text = merchant.merchantDescription;
      if (_phoneController.text.isEmpty) {
        _phoneController.text =
            PhoneUtils.toLocalDisplay(merchant.merchantPhone);
      }
      if (_whatsappController.text.isEmpty) {
        _whatsappController.text = PhoneUtils.toLocalDisplay(
          (merchant.merchantStore?['whatsapp'] as String?)?.trim() ?? '',
        );
      }
      if (_addressController.text.isEmpty) {
        _addressController.text = merchant.merchantAddress;
      }
      if (_openTime.isEmpty) {
        setState(() => _openTime = merchant.merchantOpenTime);
      }
      if (_closeTime.isEmpty) {
        setState(() => _closeTime = merchant.merchantCloseTime);
      }
      if (_deliveryFeeController.text.isEmpty &&
          merchant.merchantDeliveryFee > 0) {
        _deliveryFeeController.text = merchant.merchantDeliveryFee.toString();
      }
      if (_ratePerKmController.text.isEmpty) {
        _ratePerKmController.text =
            (merchant.merchantRatePerKm ?? 700).toString();
      }
      _courierMode = merchant.merchantCourierMode;
      _coverImageBase64 ??=
          ImageStorageService.merchantUploadedImageRef(merchant.merchantCoverImage);
      _logoImageBase64 ??=
          ImageStorageService.merchantUploadedImageRef(merchant.merchantLogoImage);
      _profileImageBase64 ??=
          ImageStorageService.merchantUploadedImageRef(
            merchant.merchantProfileImageBase64,
          );
      if (_profileImageBase64 == null) {
        final store = merchant.merchantStore;
        final info = store?['professionalInfo'] ?? store?['professional_info'];
        if (info is Map) {
          _profileImageBase64 = ImageStorageService.merchantUploadedImageRef(
            info['profileImageBase64'] ??
                info['profile_image_base64'] ??
                info['profileImageUrl'] ??
                info['profile_image_url'],
          );
        }
      }
      // استعادة الأقسام من حساب مُسجَّل مسبقاً أو من إعداد موجود
      if (_selectedServiceIds.isEmpty) {
        final existingServices = merchant.merchantServiceIds;
        if (existingServices.isNotEmpty) {
          _selectedServiceIds.addAll(existingServices);
        } else if (merchant.hasCompletedMerchantProfile) {
          final category = merchant.merchantStore?['category']?.toString();
          if (category != null && category.isNotEmpty) {
            _selectedServiceIds.add(category);
          }
        }
      }
      _selectedProfessionalCategoryId ??=
          merchant.merchantProfessionalCategoryId;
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
      _selectedServiceSubCategory ??=
          merchant.merchantStore?['serviceSubCategory']?.toString() ??
              merchant.merchantStore?['service_sub_category']?.toString();
      if (_isCarsSetup) {
        _selectedServiceSubCategory = _carsShowroomSubCategory;
      } else if (_primaryServiceId == 'real_estate' &&
          !_realEstateSubCategories.contains(_selectedServiceSubCategory)) {
        _selectedServiceSubCategory = null;
      }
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
        _clinicPhoneController.text = PhoneUtils.toLocalDisplay(
          (store?['clinicPhone'] ??
                      store?['clinic_phone'] ??
                      infoMap?['clinicPhone'] ??
                      infoMap?['clinic_phone'] ??
                      '')
                  .toString()
                  .trim(),
        );
      }
      if (_phoneController.text.isEmpty) {
        final store = merchant.merchantStore;
        final info = store?['professionalInfo'] ?? store?['professional_info'];
        final infoMap = info is Map ? Map<String, dynamic>.from(info) : null;
        final doctorPhone = (store?['doctorPhone'] ??
                store?['doctor_phone'] ??
                infoMap?['doctorPhone'] ??
                infoMap?['doctor_phone'] ??
                '')
            .toString()
            .trim();
        if (doctorPhone.isNotEmpty) {
          _phoneController.text = PhoneUtils.toLocalDisplay(doctorPhone);
        }
      }
      _storeLatitude ??= merchant.merchantLatitude;
      _storeLongitude ??= merchant.merchantLongitude;
      if (_workSampleImagesBase64.isEmpty) {
        _workSampleImagesBase64.addAll(
          merchant.merchantWorkSampleImagesBase64.where(
            ImageStorageService.isMerchantUploadedImage,
          ),
        );
      }
      setState(() {});
      _syncSetupSnapshot();
    });
  }

  String? get _selectedProfessionalCategoryNameAr {
    final id = _selectedProfessionalCategoryId;
    if (id == null || id.isEmpty) return null;
    final category = DummyData.professionalsSubCategories.firstWhere(
      (item) => item.id == id,
      orElse: () => DummyData.professionalsSubCategories.first,
    );
    return category.titleAr;
  }

  String? get _selectedCarServiceSpecialtyNameAr {
    final id = _selectedCarServiceSpecialty;
    if (id == null || id.isEmpty) return null;
    final specialty = DummyData.carServiceSpecialties.firstWhere(
      (item) => item.id == id,
      orElse: () => DummyData.carServiceSpecialties.first,
    );
    return specialty.titleAr;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    showCupertinoDialog(
      context: context,
      builder: (_) => CupertinoAlertDialog(
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo')),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _buildMerchantStorePayload({
    required String name,
    required bool hideFee,
    String? professionalProfileImage,
  }) {
    final selectedArea = IraqAdminAreaPicker.resolve(
      governorateId: _selectedGovernorateId,
      districtId: _selectedDistrictId,
      localityId: _selectedLocalityId,
    );
    return {
      'name': name,
      'description': _descController.text.trim(),
      'category': _primaryServiceId,
      'serviceIds': List<String>.from(_selectedServiceIds),
      'activeServiceId': _primaryServiceId,
      'image': '',
      'coverImageBase64': _coverImageBase64,
      'logoImageBase64': _logoImageBase64,
      'restaurantCategory': _selectedRestaurantCategory,
      'restaurantCuisine': _selectedRestaurantCategory ==
              FoodVenueTypes.restaurants
          ? _selectedRestaurantCuisine
          : null,
      'restaurant_cuisine': _selectedRestaurantCategory ==
              FoodVenueTypes.restaurants
          ? _selectedRestaurantCuisine
          : null,
      'serviceSubCategory': _selectedRestaurantCategory ==
              FoodVenueTypes.restaurants
          ? _selectedRestaurantCuisine
          : (_isCarsSetup
              ? _carsShowroomSubCategory
              : _selectedServiceSubCategory),
      if (_isDoctorSetup) ...{
        'specialty': _selectedDoctorSpecialties.first,
        'specialties': List<String>.from(_selectedDoctorSpecialties),
        'workingDays': List<String>.from(_selectedWorkingDays),
        'doctorPhone': _phoneController.text.trim(),
        'doctor_phone': _phoneController.text.trim(),
        'clinicPhone': _clinicPhoneController.text.trim(),
        'clinic_phone': _clinicPhoneController.text.trim(),
        ..._doctorShifts.toPayload(),
      },
      'profileImageBase64': _isRestaurantSetup
          ? _logoImageBase64
          : (_isProfessionalSetup
              ? professionalProfileImage
              : _profileImageBase64),
      'phone': _phoneController.text.trim(),
      'whatsapp': _resolveWhatsAppNumber(),
      'address': _addressController.text.trim(),
      'governorate': selectedArea?.governorateNameAr ?? '',
      'district': selectedArea?.districtNameAr ?? '',
      'locality': selectedArea?.localityNameAr ?? '',
      'area': selectedArea?.areaLabel ?? '',
      'latitude': _storeLatitude,
      'longitude': _storeLongitude,
      'openTime':
          _isDoctorSetup ? _doctorShifts.openTime : _openTime.trim(),
      'closeTime':
          _isDoctorSetup ? _doctorShifts.closeTime : _closeTime.trim(),
      'deliveryFee': hideFee
          ? 0
          : int.tryParse(_deliveryFeeController.text.trim()) ?? 0,
      'ratePerKm': int.tryParse(_ratePerKmController.text.trim()),
      'rate_per_km': int.tryParse(_ratePerKmController.text.trim()),
      'courierMode': _courierMode,
      'courier_mode': _courierMode,
      'isOpen': true,
      'rating': 0,
      if (!_isRestaurantSetup)
        'workSampleImagesBase64':
            List<String>.from(_workSampleImagesBase64),
      'professionalInfo': _isProfessionalSetup
          ? {
              'name': _nameController.text.trim(),
              'address': _addressController.text.trim(),
              'latitude': _storeLatitude,
              'longitude': _storeLongitude,
              'phone': _phoneController.text.trim(),
              'whatsapp': _resolveWhatsAppNumber(),
              'openTime': _openTime.trim(),
              'closeTime': _closeTime.trim(),
              'profileImageBase64': professionalProfileImage,
              'workSampleImagesBase64':
                  List<String>.from(_workSampleImagesBase64),
              'professionId': _selectedProfessionalCategoryId,
              'professionNameAr': _selectedProfessionalCategoryNameAr,
              'professionNameEn': _selectedProfessionalCategoryId == null
                  ? null
                  : DummyData.professionalsSubCategories
                      .firstWhere(
                        (item) =>
                            item.id == _selectedProfessionalCategoryId,
                      )
                      .titleEn,
              if (_selectedCarServiceSpecialty != null) ...{
                'carServiceSpecialtyId': _selectedCarServiceSpecialty,
                'carServiceSpecialtyAr': _selectedCarServiceSpecialtyNameAr,
                'carServiceSpecialtyEn': _selectedCarServiceSpecialty == null
                    ? null
                    : DummyData.carServiceSpecialties
                        .firstWhere(
                          (item) => item.id == _selectedCarServiceSpecialty,
                        )
                        .titleEn,
              },
            }
          : _isDoctorSetup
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
                }
              : _isPharmacySetup
                  ? {
                      'phone': _phoneController.text.trim(),
                      'whatsapp': _resolveWhatsAppNumber(),
                      'address': _addressController.text.trim(),
                      'latitude': _storeLatitude,
                      'longitude': _storeLongitude,
                      'openTime': _openTime.trim(),
                      'closeTime': _closeTime.trim(),
                      'profileImageBase64': _logoImageBase64,
                      'clinicImageBase64': _coverImageBase64,
                    }
                  : null,
      'professionalCategoryId': _selectedProfessionalCategoryId,
    };
  }

  String? _savedSetupSnapshot;

  bool get _isOnMainSetupForm =>
      _selectedServiceIds.isNotEmpty &&
      !_awaitingBeautySubCategoryPick &&
      !_awaitingProfessionPick &&
      !_awaitingCarServiceSpecialty;

  void _syncSetupSnapshot() {
    _savedSetupSnapshot = _captureSetupSnapshot();
  }

  void _markSetupFormBaseline() {
    if (!widget.addServiceMode) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncSetupSnapshot();
    });
  }

  String _captureSetupSnapshot() {
    return jsonEncode({
      'name': _nameController.text.trim(),
      'desc': _descController.text.trim(),
      'phone': _phoneController.text.trim(),
      'whatsapp': _whatsappController.text.trim(),
      'address': _addressController.text.trim(),
      'openTime': _openTime.trim(),
      'closeTime': _closeTime.trim(),
      'deliveryFee': _deliveryFeeController.text.trim(),
      'lat': _storeLatitude,
      'lng': _storeLongitude,
      'cover': _coverImageBase64 ?? '',
      'logo': _logoImageBase64 ?? '',
      'profile': _profileImageBase64 ?? '',
      'workSamples': _workSampleImagesBase64,
      'serviceIds': _selectedServiceIds,
      'restaurantCategory': _selectedRestaurantCategory ?? '',
      'restaurantCuisine': _selectedRestaurantCuisine ?? '',
      'serviceSubCategory': _isCarsSetup
          ? _carsShowroomSubCategory
          : (_selectedServiceSubCategory ?? ''),
      'professionalCategoryId': _selectedProfessionalCategoryId ?? '',
      'carServiceSpecialty': _selectedCarServiceSpecialty ?? '',
      'doctorSpecialties': _selectedDoctorSpecialties,
      'workingDays': _selectedWorkingDays,
      'clinicPhone': _clinicPhoneController.text.trim(),
      'doctorShifts': _doctorShifts.toPayload(),
    });
  }

  bool _hasUnsavedSetupChanges() {
    if (_savedSetupSnapshot == null) return false;
    return _captureSetupSnapshot() != _savedSetupSnapshot;
  }

  Future<String?> _promptUnsavedSetupChanges() async {
    return showCupertinoDialog<String>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text(
          'حفظ التغييرات؟',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'لديك تغييرات لم تُحفظ. هل تريد حفظها قبل المغادرة؟',
          style: TextStyle(fontFamily: 'Cairo', height: 1.5),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('لا', style: TextStyle(fontFamily: 'Cairo')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('حفظ', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  Future<bool> _submitSetupForm(
    AppProvider appProvider, {
    required bool hideFee,
    required MerchantServiceLabels brandLabels,
    required MerchantServiceLabels labels,
    bool popOnSuccess = true,
  }) async {
    if (_isSaving || _isUploadingImages) return false;
    setState(() => _isSaving = true);

    bool failWith(String msg) {
      setState(() => _isSaving = false);
      _showMessage(msg);
      return false;
    }

    final name = _nameController.text.trim();
    if (name.isEmpty) {
      return failWith('يرجى إدخال الاسم أولاً');
    }

    if (_showsStoreBrandingImages) {
      if (!ImageStorageService.isMerchantUploadedImage(_coverImageBase64) ||
          !ImageStorageService.isMerchantUploadedImage(_logoImageBase64)) {
        return failWith(
          'يرجى رفع ${brandLabels.coverLabelAr} و${brandLabels.logoLabelAr}',
        );
      }
    }
    if (_isRestaurantSetup) {
      if (_selectedRestaurantCategory == null ||
          !FoodVenueTypes.merchantVenueOptions
              .contains(_selectedRestaurantCategory)) {
        return failWith(
          'يرجى اختيار نوع المنشأة (مطاعم، كوفيات، أو مرطبات)',
        );
      }
      if (_selectedRestaurantCategory == FoodVenueTypes.restaurants &&
          (_selectedRestaurantCuisine == null ||
              !FoodVenueTypes.restaurantCuisineOptions
                  .contains(_selectedRestaurantCuisine))) {
        return failWith(
          'يرجى اختيار تخصص المطبخ (مشويات أو وجبات سريعة)',
        );
      }
    }
    if (_hasServiceSubCategories &&
        (_selectedServiceSubCategory == null ||
            _selectedServiceSubCategory!.isEmpty)) {
      return failWith('يرجى اختيار $_serviceSubCategoryLabel');
    }
    if (_isDoctorSetup) {
      if (_selectedDoctorSpecialties.isEmpty) {
        return failWith('يرجى اختيار تخصص طبي واحد على الأقل');
      }
      if (_selectedWorkingDays.isEmpty) {
        return failWith('يرجى اختيار أيام دوام العيادة');
      }
      if (!_doctorShifts.morningEnabled && !_doctorShifts.eveningEnabled) {
        return failWith('فعّل فترة صباحية أو مسائية على الأقل');
      }
      if (_phoneController.text.trim().isEmpty) {
        return failWith('يرجى إدخال رقم هاتف الطبيب');
      }
      if (_clinicPhoneController.text.trim().isEmpty) {
        return failWith('يرجى إدخال رقم هاتف العيادة');
      }
    }
    if (_isPharmacySetup) {
      if (_phoneController.text.trim().isEmpty) {
        return failWith('يرجى إدخال رقم التواصل');
      }
      if (!ImageStorageService.isMerchantUploadedImage(_logoImageBase64) ||
          !ImageStorageService.isMerchantUploadedImage(_coverImageBase64)) {
        return failWith('يرجى رفع شعار الصيدلية وصورة الواجهة');
      }
    }

    final address = _addressController.text.trim();
    if (address.isEmpty) {
      return failWith('يرجى إدخال العنوان النصي');
    }
    final selectedArea = IraqAdminAreaPicker.resolve(
      governorateId: _selectedGovernorateId,
      districtId: _selectedDistrictId,
      localityId: _selectedLocalityId,
    );
    if (selectedArea == null) {
      return failWith('اختر منطقة متاحة: الصويرة أو المزرعة أو التنمية');
    }
    if (_storeLatitude == null || _storeLongitude == null) {
      return failWith('يرجى تحديد الموقع على الخريطة');
    }
    if (_isProfessionalSetup) {
      final phone = _phoneController.text.trim();
      final openTime = _openTime.trim();
      final closeTime = _closeTime.trim();
      final professionId = _selectedProfessionalCategoryId;
      if (professionId == null || professionId.isEmpty) {
        return failWith('يرجى اختيار تخصص المهنة');
      }
      if (professionId == 'car_services' &&
          (_selectedCarServiceSpecialty == null ||
              _selectedCarServiceSpecialty!.isEmpty)) {
        return failWith('يرجى اختيار نوع خدمة السيارة');
      }
      if (phone.isEmpty) {
        return failWith('يرجى إدخال رقم الهاتف');
      }
      if (openTime.isEmpty || closeTime.isEmpty) {
        return failWith('يرجى تحديد وقت الافتتاح ووقت الإغلاق');
      }
      final professionalProfileImage = _resolvedProfessionalProfileImage();
      if (professionalProfileImage == null) {
        return failWith(
          'يرجى رفع صورتك الشخصية والانتظار حتى يكتمل الرفع',
        );
      }
    }
    if (!_isDoctorSetup &&
        (_openTime.trim().isEmpty || _closeTime.trim().isEmpty)) {
      return failWith('يرجى تحديد وقت الافتتاح ووقت الإغلاق');
    }

    try {
      final professionalProfileImage = _resolvedProfessionalProfileImage();
      final payload = _buildMerchantStorePayload(
        name: name,
        hideFee: hideFee,
        professionalProfileImage: professionalProfileImage,
      );
      if (widget.addServiceMode) {
        await context.merchantProvider.completeMerchantServiceProfile(
          _primaryServiceId,
          payload,
        );
        if (!context.mounted) return false;
        _syncSetupSnapshot();
        if (popOnSuccess) {
          Navigator.of(context).pop(true);
        }
        _showMessage('تم حفظ بيانات ${labels.storeLabelAr} بنجاح.');
        return true;
      } else {
        await context.merchantProvider.setMerchantStore(payload);
        await appProvider.activateMerchantRole();
        if (!context.mounted) return false;
        _syncSetupSnapshot();
        _showMessage(
          context.merchantProvider.isMerchantApproved
              ? (_isProfessionalSetup
                  ? 'تم حفظ بياناتك بنجاح.'
                  : 'تم حفظ بيانات المتجر بنجاح.')
              : (_isProfessionalSetup
                  ? 'تم إرسال طلبك. سيظهر ملفك في قسم المهنيين بعد موافقة الإدارة.'
                  : 'تم إرسال طلبك. سيتم تفعيل حسابك بعد موافقة الإدارة.'),
        );
        return true;
      }
    } catch (error) {
      _showMessage('تعذر حفظ البيانات حالياً. حاول مرة أخرى.');
      return false;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleBack(AppProvider appProvider) async {
    if (widget.addServiceMode) {
      if (_awaitingBeautySubCategoryPick ||
          _awaitingProfessionPick ||
          _awaitingCarServiceSpecialty) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(false);
        }
        return;
      }
      if (_isOnMainSetupForm) {
        if (_hasUnsavedSetupChanges()) {
          final choice = await _promptUnsavedSetupChanges();
          if (choice == null) return;
          if (choice == 'save') {
            final hideFee = merchantServiceHidesDeliveryFee(
              _primaryServiceId,
              _selectedServiceSubCategory,
            );
            final labels = merchantServiceLabelsForStore(
              _primaryServiceId,
              _selectedServiceSubCategory,
            );
            final brandLabels = merchantServiceLabels(_brandingServiceId);
            await _submitSetupForm(
              appProvider,
              hideFee: hideFee,
              brandLabels: brandLabels,
              labels: labels,
              popOnSuccess: true,
            );
            return;
          }
        }
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop(false);
        }
        return;
      }
    }
    if (_awaitingCarServiceSpecialty) {
      setState(() => _selectedCarServiceSpecialty = null);
      return;
    }
    if (_awaitingProfessionPick) {
      setState(() {
        _selectedServiceIds.clear();
        _selectedProfessionalCategoryId = null;
        _selectedCarServiceSpecialty = null;
      });
      return;
    }
    if (_awaitingBeautySubCategoryPick) {
      setState(() {
        _selectedServiceIds.clear();
        _selectedServiceSubCategory = null;
        _selectedDoctorSpecialties.clear();
        _selectedWorkingDays.clear();
      });
      return;
    }
    if (_isBeautySetup &&
        _selectedServiceSubCategory != null &&
        _selectedServiceSubCategory!.isNotEmpty) {
      setState(() {
        _selectedServiceSubCategory = null;
        _selectedDoctorSpecialties.clear();
        _selectedWorkingDays.clear();
      });
      return;
    }
    if (_isProfessionalSetup && _selectedProfessionalCategoryId != null) {
      setState(() {
        _selectedProfessionalCategoryId = null;
        _selectedCarServiceSpecialty = null;
      });
      return;
    }
    if (_selectedServiceIds.isNotEmpty) {
      setState(() {
        _selectedServiceIds.clear();
        _selectedProfessionalCategoryId = null;
        _selectedCarServiceSpecialty = null;
        _selectedServiceSubCategory = null;
        _selectedDoctorSpecialties.clear();
        _selectedWorkingDays.clear();
      });
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    appProvider.setUserRole('customer');
  }

  String _navigationTitle(MerchantServiceLabels labels) {
    if (widget.addServiceMode && _selectedServiceIds.isNotEmpty) {
      return 'إعداد ${labels.storeLabelAr}';
    }
    if (_selectedServiceIds.isEmpty) return 'إنشاء حساب تجاري';
    if (_awaitingBeautySubCategoryPick) return 'اختر تخصصك';
    if (_awaitingCarServiceSpecialty) return 'اختر نوع خدمة السيارة';
    if (_awaitingProfessionPick) return 'اختر تخصصك المهني';
    if (_isProfessionalSetup) return 'إعداد ملف المهنة';
    if (_isBeautySetup) return labels.accountTitleAr;
    return labels.accountTitleAr;
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final labels = merchantServiceLabelsForStore(
      _primaryServiceId,
      _selectedServiceSubCategory,
    );
    final brandLabels = merchantServiceLabels(_brandingServiceId);
    final hideFee = merchantServiceHidesDeliveryFee(
      _primaryServiceId,
      _selectedServiceSubCategory,
    );

    return PopScope(
      canPop: !widget.addServiceMode,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (!mounted) return;
        await _handleBack(appProvider);
      },
      child: CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF4F5F9),
      navigationBar: CupertinoNavigationBar(
        backgroundColor: Colors.white.withValues(alpha: 0.92),
        border: const Border(bottom: BorderSide(color: Color(0x11000000))),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          minSize: 0,
          onPressed: _isSaving ? null : () => _handleBack(appProvider),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CupertinoIcons.back,
                color: CupertinoColors.activeBlue,
                size: 20,
              ),
              SizedBox(width: 4),
              Text(
                'رجوع',
                style: TextStyle(
                  color: CupertinoColors.activeBlue,
                  fontFamily: 'Cairo',
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        middle: Text(
          _navigationTitle(labels),
          style:
              const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Cairo'),
        ),
      ),
      child: SafeArea(
        child: _selectedServiceIds.isEmpty && !widget.addServiceMode
            ? _buildInitialActivitySelection()
            : _awaitingBeautySubCategoryPick
                ? _buildBeautySubCategoryPicker()
                : _awaitingProfessionPick
                    ? _buildProfessionPicker()
                    : _awaitingCarServiceSpecialty
                        ? _buildCarServiceSpecialtyPicker()
                        : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF004D4D), Color(0xFF007A7A)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF007A7A).withValues(alpha: 0.18),
                              blurRadius: 24,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Icon(
                                _categoryIcon(_primaryServiceId),
                                color: Colors.white,
                                size: 34,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    labels.dashboardGreetingAr,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'Cairo',
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    labels.dashboardIntroAr,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      height: 1.35,
                                      fontSize: 12,
                                      fontFamily: 'Cairo',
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
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        16,
                        16,
                        28 + MediaQuery.viewPaddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_isCarsSetup) ...[
                            _sectionTitle('نوع نشاط المعرض'),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF7F8FC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFF1565C0)
                                      .withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _carsShowroomSubCategory,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.directions_car_rounded,
                                    color: const Color(0xFF1565C0)
                                        .withValues(alpha: 0.85),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'ينشر المعرض سيارات للبيع فقط.',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                                fontFamily: 'Cairo',
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                          // لغير الصحة والجمال: اختيار التخصص داخل النموذج.
                          // للصحة والجمال: التخصص يُختار في شاشة منفصلة قبل هذه الصفحة.
                          if (_hasServiceSubCategories && !_isBeautySetup) ...[
                            _sectionTitle(_serviceSubCategoryLabel),
                            const SizedBox(height: 6),
                            Text(
                              'حدد نوع نشاطك ليظهر في القسم المناسب للزبائن.',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                                fontFamily: 'Cairo',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _serviceSubCategories
                                  .map(
                                    (sub) => _ChoiceChip(
                                      label: sub,
                                      selected:
                                          _selectedServiceSubCategory == sub,
                                      onTap: () => setState(() {
                                        _selectedServiceSubCategory = sub;
                                      }),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 20),
                          ],
                          if (_isBeautySetup) ...[
                            _sectionTitle('تخصصك في الصحة والجمال'),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF7F8FC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFE91E8C)
                                      .withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _selectedServiceSubCategory ?? '',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  CupertinoButton(
                                    padding: EdgeInsets.zero,
                                    minSize: 0,
                                    onPressed: () => setState(() {
                                      _selectedServiceSubCategory = null;
                                      _selectedDoctorSpecialties.clear();
                                      _selectedWorkingDays.clear();
                                    }),
                                    child: const Text(
                                      'تغيير',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_isDoctorSetup) ...[
                              const SizedBox(height: 16),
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
                            const SizedBox(height: 20),
                          ],
                          _sectionTitle('معلومات ${labels.storeLabelAr}'),
                          const SizedBox(height: 12),
                          _buildField(
                              labels.storeNameLabelAr,
                              _nameController),
                          const SizedBox(height: 14),
                          _buildField(
                              _isDoctorSetup || _isPharmacySetup
                                  ? '${labels.descriptionLabelAr} (اختياري)'
                                  : labels.descriptionLabelAr,
                              _descController,
                              maxLines: 3),
                          const SizedBox(height: 14),
                          _buildField(
                            _isDoctorSetup
                                ? 'رقم هاتف الطبيب *'
                                : _isPharmacySetup
                                    ? 'رقم التواصل *'
                                    : 'رقم الهاتف (يجب أن يكون رقم واتساب)',
                            _phoneController,
                            keyboardType: TextInputType.phone,
                          ),
                          const SizedBox(height: 14),
                          if (_isDoctorSetup) ...[
                            _buildField(
                              'رقم هاتف العيادة *',
                              _clinicPhoneController,
                              keyboardType: TextInputType.phone,
                            ),
                            const SizedBox(height: 14),
                          ],
                          _buildField(
                            'رقم واتساب (اختياري)',
                            _whatsappController,
                            hintText:
                                'اتركه فارغاً لاستخدام نفس رقم الهاتف أعلاه',
                            keyboardType: TextInputType.phone,
                          ),
                          const SizedBox(height: 14),
                          if (_isProfessionalSetup) ...[
                            _sectionTitle('تخصصك المهني'),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF7F8FC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFF007A7A)
                                      .withValues(alpha: 0.2),
                                ),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: AppImage(
                                      imageData: DummyData
                                          .professionalsSubCategories
                                          .firstWhere(
                                            (item) =>
                                                item.id ==
                                                _selectedProfessionalCategoryId,
                                            orElse: () => DummyData
                                                .professionalsSubCategories
                                                .first,
                                          )
                                          .image,
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _selectedProfessionalCategoryNameAr ??
                                          'تخصص غير محدد',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  CupertinoButton(
                                    padding: EdgeInsets.zero,
                                    minSize: 0,
                                    onPressed: () => setState(
                                      () => _selectedProfessionalCategoryId =
                                          null,
                                    ),
                                    child: const Text(
                                      'تغيير',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          _sectionTitle('العنوان والموقع'),
                          const SizedBox(height: 6),
                          const Text(
                            'اختر المنطقة ثم أدخل العنوان وحدّد الموقع على الخريطة.',
                            style: TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                              height: 1.5,
                              fontFamily: 'Cairo',
                            ),
                          ),
                          const SizedBox(height: 12),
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
                          _buildField(
                            'العنوان النصي (مطلوب)',
                            _addressController,
                            maxLines: 2,
                            hintText: 'مثال: حي السراي — قرب الجامع',
                          ),
                          const SizedBox(height: 12),
                          _buildLocationCard(required: true),
                          const SizedBox(height: 20),
                          _sectionTitle(
                            _showsStoreBrandingImages
                                ? 'صورة ${brandLabels.storeLabelAr} وشعاره'
                                : (_isProfessionalSetup
                                    ? 'الصورة الشخصية والأعمال'
                                    : 'الصور والهوية'),
                          ),
                          const SizedBox(height: 12),
                          if (_showsStoreBrandingImages) ...[
                            MerchantImageUploadSlot(
                              title: brandLabels.coverLabelAr,
                              imageRef: _coverImageBase64,
                              icon: Icons.storefront_rounded,
                              onTap: _pickCoverImage,
                            ),
                            const SizedBox(height: 12),
                            MerchantImageUploadSlot(
                              title: brandLabels.logoLabelAr,
                              imageRef: _logoImageBase64,
                              icon: Icons.badge_rounded,
                              onTap: _pickLogoImage,
                            ),
                            if (_isRestaurantSetup) ...[
                              const SizedBox(height: 20),
                              _sectionTitle('نوع المنشأة'),
                              const SizedBox(height: 6),
                              const Text(
                                'حدد نوع نشاطك (مطعم، كوفي، أو مرطبات) ليظهر في القسم والفلتر المناسب للزبائن.',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                  fontFamily: 'Cairo',
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: FoodVenueTypes.merchantVenueOptions
                                    .map(
                                      (option) => SizedBox(
                                        width: 108,
                                        child: _ChoiceChip(
                                          label: option,
                                          selected:
                                              _selectedRestaurantCategory ==
                                                  option,
                                          onTap: () => setState(() {
                                            _selectedRestaurantCategory =
                                                option;
                                            if (option !=
                                                FoodVenueTypes.restaurants) {
                                              _selectedRestaurantCuisine = null;
                                            }
                                          }),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                              if (_selectedRestaurantCategory ==
                                  FoodVenueTypes.restaurants) ...[
                                const SizedBox(height: 16),
                                const Text(
                                  'تخصص المطبخ',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _ChoiceChip(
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
                                      child: _ChoiceChip(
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
                              ],
                            ],
                          ] else if (_isBeautySetup) ...[
                            MerchantImageUploadSlot(
                              title: labels.coverLabelAr,
                              imageRef: _coverImageBase64,
                              icon: Icons.storefront_rounded,
                              onTap: _pickCoverImage,
                            ),
                            const SizedBox(height: 12),
                            MerchantImageUploadSlot(
                              title: labels.logoLabelAr,
                              imageRef: _logoImageBase64,
                              icon: Icons.badge_rounded,
                              onTap: _pickLogoImage,
                            ),
                            if (!_isPharmacySetup) ...[
                              const SizedBox(height: 12),
                              _SampleImagesRow(
                                title: 'صور من داخل المكان',
                                imagesBase64: _workSampleImagesBase64,
                                onAddTap: _pickWorkSamples,
                              ),
                            ],
                          ] else if (_isProfessionalSetup) ...[
                            MerchantImageUploadSlot(
                              title: 'الصورة الشخصية (مطلوبة)',
                              imageRef: _profileImageBase64,
                              icon: Icons.person_rounded,
                              onTap: _pickProfileImage,
                            ),
                            const SizedBox(height: 12),
                            _SampleImagesRow(
                              title: 'صور نماذج الأعمال',
                              imagesBase64: _workSampleImagesBase64,
                              onAddTap: _pickWorkSamples,
                            ),
                          ],
                          if (!_isProfessionalSetup &&
                              !_isBeautySetup &&
                              !widget.addServiceMode) ...[
                              const SizedBox(height: 20),
                              _sectionTitle('الخدمات المشمولة'),
                            const SizedBox(height: 6),
                            Text(
                              'يمكنك اختيار أكثر من خدمة من نفس الحساب، ثم التبديل بينها لاحقًا من داخل حسابك.',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                                height: 1.5,
                                fontFamily: 'Cairo',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: MarketplaceCatalog
                                  .merchantAvailableCategories
                                  .map((cat) {
                                final selected =
                                    _selectedServiceIds.contains(cat.id);
                                return GestureDetector(
                                  onTap: () => setState(() {
                                    if (selected) {
                                      if (_selectedServiceIds.length == 1) {
                                        return;
                                      }
                                      _selectedServiceIds.remove(cat.id);
                                    } else {
                                      _selectedServiceIds.remove(cat.id);
                                      _selectedServiceIds.insert(0, cat.id);
                                    }
                                  }),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? const Color(0xFF007A7A)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: selected
                                            ? const Color(0xFF007A7A)
                                            : Colors.grey.shade300,
                                      ),
                                    ),
                                    child: Text(
                                      cat.titleAr,
                                      style: TextStyle(
                                        color: selected
                                            ? Colors.white
                                            : Colors.black87,
                                        fontWeight: FontWeight.w700,
                                        fontFamily: 'Cairo',
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'اضغط على أي خدمة لتجعلها الخدمة الأساسية أثناء تعبئة البيانات.',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                                height: 1.4,
                                fontFamily: 'Cairo',
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          if (!_isDoctorSetup) ...[
                            _sectionTitle(hideFee
                                ? 'أوقات وإعدادات ${labels.storeLabelAr}'
                                : 'أوقات ورسوم ${labels.storeLabelAr}'),
                            const SizedBox(height: 12),
                            MerchantWorkingHoursPicker(
                              openTime: _openTime,
                              closeTime: _closeTime,
                              onOpenTimeChanged: (value) =>
                                  setState(() => _openTime = value),
                              onCloseTimeChanged: (value) =>
                                  setState(() => _closeTime = value),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (_isRestaurantSetup ||
                              _selectedServiceIds.any((id) =>
                                  normalizeMerchantServiceId(id) ==
                                  'product')) ...[
                            _buildField(
                              'أجرة الكيلومتر (د.ع)',
                              _ratePerKmController,
                              keyboardType: TextInputType.number,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'الأجرة = المسافة × هذا السعر (مع حد أدنى من المنصة). بازار ومطاعم الغيث لها أجرة منفصلة.',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                color: Colors.grey.shade700,
                                height: 1.4,
                              ),
                            ),
                            if (!hideFee) ...[
                              const SizedBox(height: 14),
                              _buildField(
                                'رسوم ${labels.storeLabelAr} (اختياري/قديم)',
                                _deliveryFeeController,
                                keyboardType: TextInputType.number,
                              ),
                            ],
                            const SizedBox(height: 16),
                            const Text(
                              'نوع مناديب التوصيل',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(
                                  value: 'private',
                                  label: Text(
                                    'مندوب خاص',
                                    style: TextStyle(fontFamily: 'Cairo'),
                                  ),
                                  icon: Icon(Icons.storefront_outlined),
                                ),
                                ButtonSegment(
                                  value: 'public',
                                  label: Text(
                                    'مندوب عام',
                                    style: TextStyle(fontFamily: 'Cairo'),
                                  ),
                                  icon: Icon(Icons.delivery_dining_outlined),
                                ),
                              ],
                              selected: {_courierMode},
                              onSelectionChanged: (value) {
                                if (value.isEmpty) return;
                                setState(() => _courierMode = value.first);
                              },
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _courierMode == 'private'
                                  ? 'الطلبات تُعرض فقط لمناديبك المسجّلين تحت متجرك. يمكنك إضافتهم لاحقاً من «إدارة المناديب».'
                                  : 'الطلبات تُعرض لمناديب منصة الغيث (والكباتن المؤهلين) كالمعتاد.',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                color: Colors.grey.shade700,
                                height: 1.4,
                              ),
                            ),
                          ] else if (!hideFee) ...[
                            _buildField(
                              'رسوم ${labels.storeLabelAr}',
                              _deliveryFeeController,
                              keyboardType: TextInputType.number,
                            ),
                          ] else ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFF007A7A)
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                'لا توجد رسوم مباشرة على الزبون. التواصل والتفاهم يتم بين الطرفين فقط.',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  height: 1.4,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 28),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ملاحظات',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'بعد الحفظ سيتم تفعيل الحساب وفتح لوحة التحكم ببياناتك أنت فقط.',
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    height: 1.45,
                                    fontSize: 13,
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: CupertinoButton(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              color: const Color(0xFF007A7A),
                              borderRadius: BorderRadius.circular(18),
                              onPressed: (_isSaving || _isUploadingImages)
                                  ? null
                                  : () => _submitSetupForm(
                                        appProvider,
                                        hideFee: hideFee,
                                        brandLabels: brandLabels,
                                        labels: labels,
                                      ),
                              child: (_isSaving || _isUploadingImages)
                                  ? const CupertinoActivityIndicator(color: Colors.white)
                                  : Text(
                                      widget.addServiceMode
                                          ? 'حفظ بيانات ${labels.storeLabelAr}'
                                          : 'إرسال طلب ${labels.storeLabelAr}',
                                      style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: 'Cairo',
            color: Colors.white,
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

  Future<void> _pickProfileImage() => _pickSetupImage(
        errorMessage: 'تعذّر رفع الصورة الشخصية. تحقق من الاتصال وحاول مرة أخرى.',
        onUploaded: (url) => _profileImageBase64 = url,
      );

  Future<void> _pickCoverImage() => _pickSetupImage(
        errorMessage: 'تعذّر رفع صورة الغلاف. تحقق من الاتصال وحاول مرة أخرى.',
        onUploaded: (url) => _coverImageBase64 = url,
      );

  Future<void> _pickLogoImage() => _pickSetupImage(
        errorMessage: 'تعذّر رفع الشعار. تحقق من الاتصال وحاول مرة أخرى.',
        onUploaded: (url) => _logoImageBase64 = url,
      );

  Future<void> _pickWorkSamples() async {
    final picked = await AppHelpers.pickMultiImage(context);
    if (picked.isEmpty || !mounted) return;

    setState(() => _uploadingImageCount += 1);
    try {
      final images = <String>[];
      for (final image in picked) {
        final url = await _uploadSetupImage(File(image.path));
        if (url != null && ImageStorageService.isMerchantUploadedImage(url)) {
          images.add(url.trim());
        }
      }

      if (!mounted) return;
      if (images.isEmpty) {
        _showMessage(
          'تعذّر رفع صور نماذج الأعمال. تحقق من الاتصال وحاول مرة أخرى.',
        );
        return;
      }

      setState(() {
        _workSampleImagesBase64.addAll(images);
      });
    } finally {
      if (mounted) {
        setState(() => _uploadingImageCount -= 1);
      }
    }
  }

  Future<void> _pickStoreLocation() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      CupertinoPageRoute(
        builder: (_) => LocationPickerScreen(
          title: 'تحديد موقع التاجر',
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

  Widget _buildBeautySubCategoryPicker() {
    final options = [
      (
        id: 'أطباء وعيادات',
        title: 'أطباء وعيادات',
        subtitle: 'عيادة أو طبيب — اسم الطبيب والتخصصات وساعات الدوام',
        icon: Icons.medical_services_rounded,
        color: const Color(0xFF00897B),
        image: 'assets/images/health_doctors.png',
      ),
      (
        id: 'صيدلية',
        title: 'صيدلية',
        subtitle: 'صيدلية — اسم الصيدلية وواجهة وشعار وموقع',
        icon: Icons.local_pharmacy_rounded,
        color: const Color(0xFF00BCD4),
        image: 'assets/images/health_pharmacies.png',
      ),
      (
        id: 'صالون نسائي',
        title: 'صالون نسائي',
        subtitle: 'صالون نسائي — الاسم وصور المكان ووسائل التواصل',
        icon: Icons.spa_rounded,
        color: const Color(0xFFE91E8C),
        image: 'assets/images/health_salon.png',
      ),
      (
        id: 'صالون رجالي',
        title: 'صالون رجالي',
        subtitle: 'صالون رجالي — الاسم وصور المكان ووسائل التواصل',
        icon: Icons.content_cut_rounded,
        color: const Color(0xFF5C6BC0),
        image: 'assets/images/cat_pharmacy.png',
      ),
    ];

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        40 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        const Text(
          'ما تخصصك ضمن الصحة والجمال؟',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'هذا القسم ليس متاجر منتجات. اختر نوع نشاطك أولاً، ثم سنعرض لك الحقول المطلوبة فقط (اسم الصيدلية أو الطبيب أو الصالون).',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            color: Colors.grey.shade600,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        ...options.map((opt) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() {
                  _selectedServiceSubCategory = opt.id;
                  if (opt.id != 'أطباء وعيادات') {
                    _selectedDoctorSpecialties.clear();
                    _selectedWorkingDays.clear();
                  }
                  _applyServiceProfileToForm(
                    'beauty',
                    serviceSubCategory: opt.id,
                  );
                  _markSetupFormBaseline();
                }),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: opt.color.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AppImage(
                          imageData: opt.image,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              opt.title,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              opt.subtitle,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                color: Colors.grey.shade600,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        CupertinoIcons.chevron_left,
                        color: Colors.grey.shade400,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildProfessionPicker() {
    final professions = DummyData.professionalsSubCategories;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'ما هي مهنتك؟',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'اختر التخصص المناسب لك. بعد موافقة الإدارة سيظهر ملفك للزبائن مع إمكانية التواصل عبر واتساب والهاتف.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: Colors.grey,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            24 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final profession = professions[index];
                return GestureDetector(
                  onTap: () => setState(
                    () {
                      _selectedProfessionalCategoryId = profession.id;
                      _selectedCarServiceSpecialty = null;
                      _markSetupFormBaseline();
                    },
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: AppImage(
                        imageData: profession.image,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                );
              },
              childCount: professions.length,
            ),
          ),
        ),
      ],
    );
  }

  /// المستوى الثاني: اختصاصات خدمات السيارات (تظهر بعد اختيار "خدمات سيارات").
  Widget _buildCarServiceSpecialtyPicker() {
    final specialties = DummyData.carServiceSpecialties;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'اختر نوع خدمة السيارة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'اختر تخصصك الدقيق ضمن خدمات السيارات ليظهر للزبائن بوضوح.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: Colors.grey,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            24 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.3,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final specialty = specialties[index];
                return GestureDetector(
                  onTap: () => setState(
                    () {
                      _selectedCarServiceSpecialty = specialty.id;
                      _markSetupFormBaseline();
                    },
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.directions_car_rounded,
                          color: Color(0xFF5C6BC0),
                          size: 32,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          specialty.titleAr,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
              childCount: specialties.length,
            ),
          ),
        ),
      ],
    );
  }

  void _applyServiceProfileToForm(String serviceId, {String? serviceSubCategory}) {
    final merchant = context.merchantProvider;
    final profile = merchant.serviceProfileFor(
      serviceId,
      serviceSubCategory: serviceSubCategory,
    );
    if (profile == null) return;

    _nameController.text = (profile['name'] ?? profile['storeName'] ?? '').toString();
    _descController.text = (profile['description'] ?? '').toString();
    _phoneController.text =
        PhoneUtils.toLocalDisplay((profile['phone'] ?? '').toString());
    _whatsappController.text =
        PhoneUtils.toLocalDisplay((profile['whatsapp'] ?? '').toString());
    _addressController.text = (profile['address'] ?? '').toString();
    final areaIds = IraqAdminAreaPicker.idsFromNames(
      governorate: profile['governorate']?.toString(),
      district: profile['district']?.toString(),
      locality: profile['locality']?.toString(),
    );
    _selectedGovernorateId = areaIds.governorateId;
    _selectedDistrictId = areaIds.districtId;
    _selectedLocalityId = areaIds.localityId;
    _openTime = (profile['openTime'] ?? profile['open_time'] ?? '').toString();
    _closeTime = (profile['closeTime'] ?? profile['close_time'] ?? '').toString();
    if (profile['latitude'] is num) {
      _storeLatitude = (profile['latitude'] as num).toDouble();
    }
    if (profile['longitude'] is num) {
      _storeLongitude = (profile['longitude'] as num).toDouble();
    }
    _coverImageBase64 = ImageStorageService.merchantUploadedImageRef(
      profile['coverImageBase64'] ?? profile['coverImageUrl'],
    );
    _logoImageBase64 = ImageStorageService.merchantUploadedImageRef(
      profile['logoImageBase64'] ?? profile['logoImageUrl'],
    );
    _profileImageBase64 = ImageStorageService.merchantUploadedImageRef(
      profile['profileImageBase64'] ?? profile['profileImageUrl'],
    );
    final samples = profile['workSampleImagesBase64'];
    if (samples is List) {
      _workSampleImagesBase64
        ..clear()
        ..addAll(samples.map((e) => e.toString()).where((e) => e.isNotEmpty));
    }
    _selectedProfessionalCategoryId =
        (profile['professionalCategoryId'] ?? profile['professional_category_id'])?.toString();
    final info = profile['professionalInfo'] ?? profile['professional_info'];
    if (info is Map && _selectedProfessionalCategoryId == null) {
      _selectedProfessionalCategoryId = info['professionId']?.toString();
    }
    _selectedServiceSubCategory =
        (profile['serviceSubCategory'] ?? profile['service_sub_category'])?.toString() ??
            serviceSubCategory;
    _selectedRestaurantCategory = profile['restaurantCategory']?.toString();
  }

  void _selectService(String serviceId) {
    setState(() {
      if (serviceId == 'pharmacy') {
        if (!_selectedServiceIds.contains('beauty')) {
          _selectedServiceIds.add('beauty');
        }
        _selectedServiceSubCategory = 'صيدلية';
        _applyServiceProfileToForm('beauty', serviceSubCategory: 'صيدلية');
        return;
      }
      if (!_selectedServiceIds.contains(serviceId)) {
        _selectedServiceIds.add(serviceId);
      } else {
        _selectedServiceIds
          ..clear()
          ..add(serviceId);
      }
      if (serviceId == 'beauty') {
        // شاشة مستقلة لاختيار أطباء / صيدلية / صالون قبل أي حقول.
        _selectedServiceSubCategory = null;
        _selectedDoctorSpecialties.clear();
        _selectedWorkingDays.clear();
      } else if (serviceId == 'cars') {
        _selectedServiceSubCategory = _carsShowroomSubCategory;
      } else {
        _selectedServiceSubCategory = null;
      }
      if (serviceId == 'professionals') {
        _selectedCarServiceSpecialty = null;
      }
      _applyServiceProfileToForm(serviceId, serviceSubCategory: _selectedServiceSubCategory);
    });
  }

  Widget _buildInitialActivitySelection() {
    // الخيارات الرئيسية الثلاث — بطاقات كبيرة بارزة
    final mainOptions = [
      _BusinessTypeOption(
        id: 'product',
        icon: Icons.shopping_bag_rounded,
        titleAr: 'متجر',
        subtitleAr: 'بيع منتجات ومستلزمات',
        color: const Color(0xFF007A7A),
      ),
      _BusinessTypeOption(
        id: 'restaurant',
        icon: Icons.restaurant_rounded,
        titleAr: 'مطعم',
        subtitleAr: 'قائمة طعام وطلبات توصيل',
        color: const Color(0xFFF5A01D),
      ),
      _BusinessTypeOption(
        id: 'professionals',
        icon: Icons.engineering_rounded,
        titleAr: 'مهني',
        subtitleAr: 'سباك، كهربائي، نجار، صيانة…',
        color: const Color(0xFF5C6BC0),
      ),
    ];

    // الخيارات الأخرى — قائمة مدمجة أصغر
    final otherOptions = [
      _BusinessTypeOption(id: 'beauty', icon: Icons.spa_rounded, titleAr: 'الصحة والجمال', color: const Color(0xFFE91E8C)),
      _BusinessTypeOption(id: 'pharmacy', icon: Icons.medical_services_rounded, titleAr: 'صيدليات', color: const Color(0xFF00BCD4)),
      _BusinessTypeOption(id: 'cars', icon: Icons.directions_car_rounded, titleAr: 'معرض سيارات', color: const Color(0xFF1565C0)),
      _BusinessTypeOption(id: 'cars_request', icon: Icons.airport_shuttle_rounded, titleAr: 'خدمات طلب سيارة', color: const Color(0xFF0277BD)),
      _BusinessTypeOption(id: 'real_estate', icon: Icons.home_work_rounded, titleAr: 'العقارات', color: const Color(0xFF43A047)),
      _BusinessTypeOption(id: 'tourism', icon: Icons.travel_explore_rounded, titleAr: 'السياحة والسفر', color: const Color(0xFF00897B)),
      _BusinessTypeOption(id: 'bazar_ghaith', icon: Icons.auto_awesome_rounded, titleAr: 'بازار الغيث', color: const Color(0xFFF5A01D), requiresApproval: true),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        40 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // رأس الصفحة
          Center(
            child: Column(
              children: [
                const AppLogo(size: 64),
                const SizedBox(height: 16),
                const Text(
                  'ما نوع نشاطك التجاري؟',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'Cairo',
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'اختر نوع نشاطك وسنهيئ لك الإعداد المناسب',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                    fontFamily: 'Cairo',
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // البطاقات الرئيسية الثلاث
          Row(
            children: mainOptions.map((opt) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GestureDetector(
                  onTap: () => _selectService(opt.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: opt.color.withValues(alpha: 0.2)),
                      boxShadow: [
                        BoxShadow(
                          color: opt.color.withValues(alpha: 0.1),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: opt.color.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(opt.icon, color: opt.color, size: 26),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          opt.titleAr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'Cairo',
                            color: opt.color,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          opt.subtitleAr ?? '',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: 10,
                            fontFamily: 'Cairo',
                            color: Colors.grey.shade500,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )).toList(),
          ),

          const SizedBox(height: 28),

          // قسم "خدمات أخرى"
          Text(
            'خدمات أخرى',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              fontFamily: 'Cairo',
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 10),
          ...otherOptions.map((opt) => GestureDetector(
            onTap: () => _selectService(opt.id),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade100),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: opt.color.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(opt.icon, color: opt.color, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          opt.titleAr,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        if (opt.requiresApproval)
                          Text(
                            'يتطلب موافقة الإدارة',
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'Cairo',
                              color: Colors.orange.shade700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(CupertinoIcons.chevron_left, color: Colors.grey.shade300, size: 16),
                ],
              ),
            ),
          )),
        ],
      ),
    );
  }

  // ── دالة وهمية لإرضاء المترجم — تم استبدالها بـ _buildInitialActivitySelection الجديدة ──
  Widget _buildInitialActivitySelectionOld_unused() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: 0,
            itemBuilder: (context, index) {
              final cat = MarketplaceCatalog.categories[index];
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedServiceIds
                      ..clear()
                      ..add(cat.id);
                    if (cat.id == 'professionals') {
                      _selectedProfessionalCategoryId = null;
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: const Color(0xFF007A7A).withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _categoryIcon(cat.id),
                              color: const Color(0xFF007A7A),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              cat.titleAr,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'Cairo',
                              ),
                            ),
                          ),
                          const Icon(
                            CupertinoIcons.chevron_left,
                            color: Colors.grey,
                            size: 18,
                          ),
                        ],
                      ),
                      if (cat.id == 'bazar_ghaith') ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  color: Color(0xFFF5A01D), size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'تنبيه: يلزم حصولك على موافقة الإدارة لتتمكن من النشر في قسم بازار ومطاعم الغيث.',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFF5A01D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  IconData _categoryIcon(String id) {
    switch (id) {
      case 'bazar_ghaith':
        return Icons.auto_awesome_rounded;
      case 'restaurant':
        return Icons.restaurant_rounded;
      case 'product':
        return Icons.shopping_bag_rounded;
      case 'beauty':
        return Icons.spa_rounded;
      case 'pharmacy':
        return Icons.medical_services_rounded;
      case 'used':
        return Icons.recycling_rounded;
      case 'professionals':
        return Icons.engineering_rounded;
      case 'real_estate':
        return Icons.home_work_rounded;
      case 'offers':
        return Icons.local_offer_rounded;
      case 'tourism':
        return Icons.travel_explore_rounded;
      case 'cars':
        return Icons.directions_car_rounded;
      case 'cars_request':
        return Icons.airport_shuttle_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  Widget _buildLocationCard({bool required = false}) {
    final hasLocation = _storeLatitude != null && _storeLongitude != null;
    final baseTitle = _locationTitleFor(_primaryServiceId);
    final title = required ? '$baseTitle (مطلوب)' : baseTitle;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hasLocation
                ? 'تم تحديد الموقع — ${MerchantProfileFields.locationSummary(address: '', latitude: _storeLatitude, longitude: _storeLongitude)}'
                : (required
                    ? 'حدّد موقعك على الخريطة بجانب العنوان النصي أعلاه.'
                    : 'حدّد موقعك على الخريطة (اختياري).'),
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: Colors.black87,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: const Color(0xFFF5A01D),
            borderRadius: BorderRadius.circular(12),
            onPressed: _pickStoreLocation,
            child: Text(
              hasLocation ? 'تعديل الموقع' : 'تحديد الموقع على الخريطة',
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 18,
        fontFamily: 'Cairo',
      ),
    );
  }

  Widget _buildField(
    String label,
    TextEditingController controller, {
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    String? hintText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.grey,
            fontSize: 13,
            fontFamily: 'Cairo',
          ),
        ),
        if (hintText != null && hintText.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            hintText,
            style: TextStyle(
              color: Colors.grey.shade500,
              fontSize: 11,
              fontFamily: 'Cairo',
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 8),
        CupertinoTextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
        ),
      ],
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceChip({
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
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF5A01D) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? const Color(0xFFF5A01D) : Colors.grey.shade300,
            width: 1.5,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: const Color(0xFFF5A01D).withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 4))
                ]
              : null,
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
          ),
        ),
      ),
    );
  }
}

class _SampleImagesRow extends StatelessWidget {
  final String title;
  final List<String> imagesBase64;
  final VoidCallback onAddTap;

  const _SampleImagesRow({
    required this.title,
    required this.imagesBase64,
    required this.onAddTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: 'Cairo',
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
                            color: const Color(0xFFF5A01D), size: 30),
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
              return ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AppImage(
                  imageData: image,
                  width: 110,
                  height: 110,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BusinessTypeOption {
  final String id;
  final IconData icon;
  final String titleAr;
  final String? subtitleAr;
  final Color color;
  final bool requiresApproval;

  const _BusinessTypeOption({
    required this.id,
    required this.icon,
    required this.titleAr,
    this.subtitleAr,
    required this.color,
    this.requiresApproval = false,
  });
}
