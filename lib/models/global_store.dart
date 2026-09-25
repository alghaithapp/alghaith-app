/// متجر ضمن قسم «التسوق من الخارج».
/// البيع يتم بالتواصل المباشر فقط؛ لا يوجد سلة أو طلب داخل التطبيق.
class GlobalStore {
  final String id;
  final String ownerPhone;
  final String storeName;
  final String? storeNameEn;
  final String? description;
  final String? descriptionEn;
  final String? address;
  final String? whatsapp;
  final String? phone;
  final String? coverImageUrl;
  final String? logoImageUrl;
  final double? latitude;
  final double? longitude;
  final bool isOpen;
  final bool isFrozen;
  final bool isVerified;
  final String phoneVerificationStatus;
  final String? phoneVerifiedAt;
  final int productCount;

  const GlobalStore({
    required this.id,
    required this.ownerPhone,
    required this.storeName,
    this.storeNameEn,
    this.description,
    this.descriptionEn,
    this.address,
    this.whatsapp,
    this.phone,
    this.coverImageUrl,
    this.logoImageUrl,
    this.latitude,
    this.longitude,
    this.isOpen = true,
    this.isFrozen = false,
    this.isVerified = false,
    this.phoneVerificationStatus = 'pending',
    this.phoneVerifiedAt,
    this.productCount = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'ownerPhone': ownerPhone,
        'storeName': storeName,
        'storeNameEn': storeNameEn,
        'description': description,
        'descriptionEn': descriptionEn,
        'address': address,
        'whatsapp': whatsapp,
        'phone': phone,
        'coverImageUrl': coverImageUrl,
        'logoImageUrl': logoImageUrl,
        'latitude': latitude,
        'longitude': longitude,
        'isOpen': isOpen,
        'isFrozen': isFrozen,
        'isVerified': isVerified,
        'phoneVerificationStatus': phoneVerificationStatus,
        'phoneVerifiedAt': phoneVerifiedAt,
        'productCount': productCount,
      };

  factory GlobalStore.fromMap(Map<String, dynamic> map) {
    String? text(String primary, [String? fallback]) {
      final value = map[primary] ?? map[fallback ?? primary];
      final normalized = value?.toString().trim();
      return normalized == null || normalized.isEmpty ? null : normalized;
    }

    bool boolean(dynamic value, {bool fallback = false}) {
      if (value is bool) return value;
      return value?.toString().trim().toLowerCase() == 'true' ? true : fallback;
    }

    return GlobalStore(
      id: text('id', 'store_id') ?? '',
      ownerPhone: text('ownerPhone', 'owner_phone') ?? '',
      storeName: text('storeName', 'store_name') ?? 'متجر',
      storeNameEn: text('storeNameEn', 'store_name_en'),
      description: text('description'),
      descriptionEn: text('descriptionEn', 'description_en'),
      address: text('address'),
      whatsapp: text('whatsapp'),
      phone: text('phone'),
      coverImageUrl: text('coverImageUrl', 'cover_image_url'),
      logoImageUrl: text('logoImageUrl', 'logo_image_url'),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      isOpen: boolean(map['isOpen'] ?? map['is_open'], fallback: true),
      isFrozen: boolean(map['isFrozen'] ?? map['is_frozen']),
      isVerified: boolean(map['isVerified'] ?? map['is_verified']),
      phoneVerificationStatus:
          text('phoneVerificationStatus', 'phone_verification_status') ??
              'pending',
      phoneVerifiedAt: text('phoneVerifiedAt', 'phone_verified_at'),
      productCount:
          ((map['productCount'] ?? map['product_count']) as num?)?.toInt() ?? 0,
    );
  }
}
