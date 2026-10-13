import '../utils/extensions.dart';

class ServiceCategory {
  final String id;
  final String titleAr;
  final String titleEn;
  final String image;

  const ServiceCategory({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.image,
  });
}

class ListItem {
  final String id;
  final String nameAr;
  final String nameEn;
  final String descriptionAr;
  final String descriptionEn;
  final int price;
    final double? rating;

    /// عدد مرات طلب المنتج — يُحدَّث من طلبات العملاء الحقيقية (قسم «الأكثر طلباً»).
    final int timesOrdered;
    final String category;
  final String? originalCategory;
  final String? subCategory;

  /// قسم داخل متجر التاجر (مكسرات، حلويات، …) — ليس قسم التسوق العام.
  final String? sectionId;
  final String categoryLabelAr;
  final String categoryLabelEn;
  final String image;
  final String? imageBase64;
  final List<String> galleryImagesBase64;
  /// رابط فيديو المنتج (اختياري) — يمكن مع الصورة معاً.
  final String? videoUrl;
  bool isFavorite;
  final String avgPriceLabelAr;
  final String avgPriceLabelEn;
  final String actionLabelAr;
  final String actionLabelEn;
  final String? address;
  final String? neighborhood;
  final String? facade;
  final int? bedrooms;
  final int? bathrooms;
  final int? areaSquareMeter;
  final int? floorCount;
  final String? listingMode;
  final int? prepMinutes;
  /// الكمية المتوفرة للمنتجات (تسوق). null = غير محدودة.
  final int? stockQuantity;
  bool isAvailable;
  bool isApproved;
  final String? approvalStatus;
  final String? rejectionMessageAr;
  final int? carYear;
  final String? carColor;
  final String? paymentMethod;
  final String? merchantPhone;
  final String? merchantStoreName;
  final double? merchantLatitude;
  final double? merchantLongitude;
  final String? merchantOpenTime;
  final String? merchantCloseTime;
  final bool? merchantIsOpen;
  final bool? merchantIsFrozen;
  final String? merchantWhatsApp;
  final bool? merchantShowPhoneToCustomers;
  final bool? merchantShowWhatsAppToCustomers;
  /// أجرة التوصيل لكل كم (د.ع) — للمتاجر/المطاعم خارج سلة البازار.
  final int? merchantRatePerKm;
  /// نهاية صلاحية العرض (لعروض category=offers).
  final DateTime? availableUntil;

  ListItem({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.descriptionAr,
    required this.descriptionEn,
      required this.price,
    this.rating,
    this.timesOrdered = 0,
      required this.category,
    this.originalCategory,
    this.subCategory,
    this.sectionId,
    required this.categoryLabelAr,
    required this.categoryLabelEn,
    required this.image,
    this.imageBase64,
    this.galleryImagesBase64 = const [],
    this.videoUrl,
    this.isFavorite = false,
    required this.avgPriceLabelAr,
    required this.avgPriceLabelEn,
    required this.actionLabelAr,
    required this.actionLabelEn,
    this.address,
    this.neighborhood,
    this.facade,
    this.bedrooms,
    this.bathrooms,
    this.areaSquareMeter,
    this.floorCount,
    this.listingMode,
    this.prepMinutes,
    this.stockQuantity,
    this.isAvailable = true,
    this.isApproved = true,
    this.approvalStatus,
    this.rejectionMessageAr,
    this.carYear,
    this.carColor,
    this.paymentMethod,
    this.merchantPhone,
    this.merchantStoreName,
    this.merchantLatitude,
    this.merchantLongitude,
    this.merchantOpenTime,
    this.merchantCloseTime,
    this.merchantIsOpen,
    this.merchantIsFrozen,
    this.merchantWhatsApp,
    this.merchantShowPhoneToCustomers,
    this.merchantShowWhatsAppToCustomers,
    this.merchantRatePerKm,
    this.availableUntil,
  });

  bool get isContentRejected =>
      (approvalStatus?.trim() ?? '') == 'rejected';

  bool get isContentPendingApproval => !isApproved && !isContentRejected;

  String get contentRejectionMessage =>
      rejectionMessageAr?.trim() ?? '';

  bool get isOutOfStock =>
      stockQuantity != null && stockQuantity! <= 0;

  ListItem copyWith({
    String? id,
    String? nameAr,
    String? nameEn,
    String? descriptionAr,
    String? descriptionEn,
      int? price,
    double? rating,
    int? timesOrdered,
      String? category,
    String? originalCategory,
    String? subCategory,
    String? sectionId,
    String? categoryLabelAr,
    String? categoryLabelEn,
    String? image,
    String? imageBase64,
    List<String>? galleryImagesBase64,
    String? videoUrl,
    bool? isFavorite,
    String? avgPriceLabelAr,
    String? avgPriceLabelEn,
    String? actionLabelAr,
    String? actionLabelEn,
    String? address,
    String? neighborhood,
    String? facade,
    int? bedrooms,
    int? bathrooms,
    int? areaSquareMeter,
    int? floorCount,
    String? listingMode,
    int? prepMinutes,
    int? stockQuantity,
    bool? isAvailable,
    bool? isApproved,
    String? approvalStatus,
    String? rejectionMessageAr,
    int? carYear,
    String? carColor,
    String? paymentMethod,
    String? merchantPhone,
    String? merchantStoreName,
    double? merchantLatitude,
    double? merchantLongitude,
    String? merchantOpenTime,
    String? merchantCloseTime,
    bool? merchantIsOpen,
    bool? merchantIsFrozen,
    String? merchantWhatsApp,
    bool? merchantShowPhoneToCustomers,
    bool? merchantShowWhatsAppToCustomers,
    int? merchantRatePerKm,
    DateTime? availableUntil,
  }) {
    return ListItem(
      id: id ?? this.id,
      nameAr: nameAr ?? this.nameAr,
      nameEn: nameEn ?? this.nameEn,
      descriptionAr: descriptionAr ?? this.descriptionAr,
      descriptionEn: descriptionEn ?? this.descriptionEn,
        price: price ?? this.price,
      rating: rating ?? this.rating,
      timesOrdered: timesOrdered ?? this.timesOrdered,
        category: category ?? this.category,
      originalCategory: originalCategory ?? this.originalCategory,
      subCategory: subCategory ?? this.subCategory,
      sectionId: sectionId ?? this.sectionId,
      categoryLabelAr: categoryLabelAr ?? this.categoryLabelAr,
      categoryLabelEn: categoryLabelEn ?? this.categoryLabelEn,
      image: image ?? this.image,
      imageBase64: imageBase64 ?? this.imageBase64,
      galleryImagesBase64: galleryImagesBase64 ?? this.galleryImagesBase64,
      videoUrl: videoUrl ?? this.videoUrl,
      isFavorite: isFavorite ?? this.isFavorite,
      avgPriceLabelAr: avgPriceLabelAr ?? this.avgPriceLabelAr,
      avgPriceLabelEn: avgPriceLabelEn ?? this.avgPriceLabelEn,
      actionLabelAr: actionLabelAr ?? this.actionLabelAr,
      actionLabelEn: actionLabelEn ?? this.actionLabelEn,
      address: address ?? this.address,
      neighborhood: neighborhood ?? this.neighborhood,
      facade: facade ?? this.facade,
      bedrooms: bedrooms ?? this.bedrooms,
      bathrooms: bathrooms ?? this.bathrooms,
      areaSquareMeter: areaSquareMeter ?? this.areaSquareMeter,
      floorCount: floorCount ?? this.floorCount,
      listingMode: listingMode ?? this.listingMode,
      prepMinutes: prepMinutes ?? this.prepMinutes,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      isAvailable: isAvailable ?? this.isAvailable,
      isApproved: isApproved ?? this.isApproved,
      approvalStatus: approvalStatus ?? this.approvalStatus,
      rejectionMessageAr: rejectionMessageAr ?? this.rejectionMessageAr,
      carYear: carYear ?? this.carYear,
      carColor: carColor ?? this.carColor,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      merchantPhone: merchantPhone ?? this.merchantPhone,
      merchantStoreName: merchantStoreName ?? this.merchantStoreName,
      merchantLatitude: merchantLatitude ?? this.merchantLatitude,
      merchantLongitude: merchantLongitude ?? this.merchantLongitude,
      merchantOpenTime: merchantOpenTime ?? this.merchantOpenTime,
      merchantCloseTime: merchantCloseTime ?? this.merchantCloseTime,
      merchantIsOpen: merchantIsOpen ?? this.merchantIsOpen,
      merchantIsFrozen: merchantIsFrozen ?? this.merchantIsFrozen,
      merchantWhatsApp: merchantWhatsApp ?? this.merchantWhatsApp,
      merchantShowPhoneToCustomers:
          merchantShowPhoneToCustomers ?? this.merchantShowPhoneToCustomers,
      merchantShowWhatsAppToCustomers: merchantShowWhatsAppToCustomers ??
          this.merchantShowWhatsAppToCustomers,
      merchantRatePerKm: merchantRatePerKm ?? this.merchantRatePerKm,
      availableUntil: availableUntil ?? this.availableUntil,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nameAr': nameAr,
      'nameEn': nameEn,
      'descriptionAr': descriptionAr,
      'descriptionEn': descriptionEn,
      'price': price,
      'rating': rating,
      'category': category,
      'subCategory': subCategory,
      'sectionId': sectionId,
      'categoryLabelAr': categoryLabelAr,
      'categoryLabelEn': categoryLabelEn,
      'image': image,
      'imageBase64': imageBase64,
      'galleryImagesBase64': galleryImagesBase64,
      'videoUrl': videoUrl,
      'isFavorite': isFavorite,
      'avgPriceLabelAr': avgPriceLabelAr,
      'avgPriceLabelEn': avgPriceLabelEn,
      'actionLabelAr': actionLabelAr,
      'actionLabelEn': actionLabelEn,
      'address': address,
      'neighborhood': neighborhood,
      'facade': facade,
      'bedrooms': bedrooms,
      'bathrooms': bathrooms,
      'areaSquareMeter': areaSquareMeter,
      'floorCount': floorCount,
      'listingMode': listingMode,
      'prepMinutes': prepMinutes,
      'stockQuantity': stockQuantity,
      'isAvailable': isAvailable,
      'isApproved': isApproved,
      'approvalStatus': approvalStatus,
      'rejectionMessageAr': rejectionMessageAr,
      'carYear': carYear,
      'carColor': carColor,
      'paymentMethod': paymentMethod,
      'merchantPhone': merchantPhone,
      'merchantStoreName': merchantStoreName,
      'merchantLatitude': merchantLatitude,
      'merchantLongitude': merchantLongitude,
      'merchantOpenTime': merchantOpenTime,
      'merchantCloseTime': merchantCloseTime,
      'merchantIsOpen': merchantIsOpen,
      'merchantIsFrozen': merchantIsFrozen,
      'merchantWhatsApp': merchantWhatsApp,
      'merchantShowPhoneToCustomers': merchantShowPhoneToCustomers,
      'merchantShowWhatsAppToCustomers': merchantShowWhatsAppToCustomers,
      'merchantRatePerKm': merchantRatePerKm,
      'availableUntil': availableUntil?.toIso8601String(),
    };
  }

  factory ListItem.fromMap(Map<String, dynamic> map) {
    bool? parseOptionalBool(dynamic value) {
      if (value is bool) return value;
      final normalized = value?.toString().trim().toLowerCase() ?? '';
      if (normalized.isEmpty) return null;
      if (['true', '1', 'yes', 'y', 'on'].contains(normalized)) return true;
      if (['false', '0', 'no', 'n', 'off'].contains(normalized)) return false;
      return null;
    }

    return ListItem(
      id: (map['id'] as String?) ?? '',
      nameAr: (map['nameAr'] ?? map['name_ar'])?.toString() ?? '',
      nameEn: (map['nameEn'] ?? map['name_en'])?.toString() ?? '',
      descriptionAr:
          (map['descriptionAr'] ?? map['description_ar'])?.toString() ?? '',
      descriptionEn:
          (map['descriptionEn'] ?? map['description_en'])?.toString() ?? '',
        price: parseProductPrice(map),
      rating: (map['rating'] as num?)?.toDouble(),
      timesOrdered: (map['timesOrdered'] as num?)?.toInt() ??
          (map['times_ordered'] as num?)?.toInt() ??
          0,
        category: (map['category'] ?? map['service_id'])?.toString() ?? '',
      subCategory: (map['subCategory'] ?? map['sub_category'])?.toString(),
      sectionId: (map['sectionId'] as String?)?.trim().isNotEmpty == true
          ? (map['sectionId'] as String?)?.trim()
          : (map['section_id'] as String?)?.trim(),
      categoryLabelAr:
          (map['categoryLabelAr'] ?? map['category_label_ar'])?.toString() ??
              '',
      categoryLabelEn:
          (map['categoryLabelEn'] ?? map['category_label_en'])?.toString() ??
              '',
      image: (map['image'] as String?) ?? '',
      imageBase64: (map['imageBase64'] ?? map['image_base64'])?.toString(),
      galleryImagesBase64: () {
        final raw = map['galleryImagesBase64'] ?? map['gallery_images_base64'];
        if (raw is List) {
          return raw
              .map((entry) => entry?.toString().trim() ?? '')
              .where((entry) => entry.isNotEmpty)
              .toList();
        }
        return const <String>[];
      }(),
      videoUrl: () {
        final raw = (map['videoUrl'] ?? map['video_url'])?.toString().trim();
        if (raw == null || raw.isEmpty) return null;
        return raw;
      }(),
      isFavorite: (map['isFavorite'] as bool?) ?? false,
      avgPriceLabelAr:
          (map['avgPriceLabelAr'] ?? map['avg_price_label_ar'])?.toString() ??
              '',
      avgPriceLabelEn:
          (map['avgPriceLabelEn'] ?? map['avg_price_label_en'])?.toString() ??
              '',
      actionLabelAr:
          (map['actionLabelAr'] ?? map['action_label_ar'])?.toString() ?? '',
      actionLabelEn:
          (map['actionLabelEn'] ?? map['action_label_en'])?.toString() ?? '',
      address: map['address'] as String?,
      neighborhood: (map['neighborhood'] as String?)?.trim().isNotEmpty == true
          ? (map['neighborhood'] as String?)?.trim()
          : null,
      facade: (map['facade'] as String?)?.trim().isNotEmpty == true
          ? (map['facade'] as String?)?.trim()
          : null,
      bedrooms: (map['bedrooms'] as num?)?.toInt(),
      bathrooms: (map['bathrooms'] as num?)?.toInt(),
      areaSquareMeter: (map['areaSquareMeter'] as num?)?.toInt() ??
          (map['area_square_meter'] as num?)?.toInt(),
      floorCount: (map['floorCount'] as num?)?.toInt() ??
          (map['floor_count'] as num?)?.toInt(),
      listingMode: (map['listingMode'] ?? map['listing_mode'])?.toString(),
      prepMinutes: (map['prepMinutes'] as num?)?.toInt() ??
          (map['prep_minutes'] as num?)?.toInt(),
      stockQuantity: (map['stockQuantity'] as num?)?.toInt() ??
          (map['stock_quantity'] as num?)?.toInt(),
      isAvailable:
          parseOptionalBool(map['isAvailable'] ?? map['is_available']) ?? true,
      isApproved: () {
        final explicit = parseOptionalBool(
          map['isApproved'] ?? map['is_approved'],
        );
        if (explicit != null) return explicit;
        final status = (map['approvalStatus'] ?? map['approval_status'])
            ?.toString()
            .trim()
            .toLowerCase();
        if (status == 'approved') return true;
        if (status == 'pending' || status == 'rejected') return false;
        return true;
      }(),
      approvalStatus: (map['approvalStatus'] ?? map['approval_status'])
          ?.toString(),
      rejectionMessageAr:
          (map['rejectionMessageAr'] ?? map['rejection_message_ar'])
              ?.toString(),
      carYear: (map['carYear'] as num?)?.toInt() ?? (map['car_year'] as num?)?.toInt(),
      carColor: map['carColor'] as String? ?? map['car_color'] as String?,
      paymentMethod: map['paymentMethod'] as String? ?? map['payment_method'] as String?,
      merchantPhone: map['merchantPhone']?.toString() ??
          map['merchant_phone']?.toString() ??
          map['phone']?.toString(),
      merchantStoreName: map['merchantStoreName'] as String?,
      merchantLatitude: (map['merchantLatitude'] as num?)?.toDouble(),
      merchantLongitude: (map['merchantLongitude'] as num?)?.toDouble(),
      merchantOpenTime: map['merchantOpenTime'] as String?,
      merchantCloseTime: map['merchantCloseTime'] as String?,
      merchantIsOpen: map['merchantIsOpen'] as bool?,
      merchantIsFrozen: map['merchantIsFrozen'] as bool?,
      merchantWhatsApp: map['merchantWhatsApp']?.toString() ??
          map['merchant_whatsapp']?.toString() ??
          map['merchant_customer_whatsapp']?.toString(),
      merchantShowPhoneToCustomers: parseOptionalBool(
        map['merchantShowPhoneToCustomers'] ??
            map['merchant_show_phone_to_customers'],
      ),
      merchantShowWhatsAppToCustomers: parseOptionalBool(
        map['merchantShowWhatsAppToCustomers'] ??
            map['merchant_show_whatsapp_to_customers'],
      ),
      merchantRatePerKm: (map['merchantRatePerKm'] as num?)?.toInt() ??
          (map['merchant_rate_per_km'] as num?)?.toInt() ??
          (map['rate_per_km'] as num?)?.toInt() ??
          (map['ratePerKm'] as num?)?.toInt(),
      availableUntil: () {
        final raw = map['availableUntil'] ?? map['available_until'];
        if (raw == null) return null;
        if (raw is DateTime) return raw;
        return DateTime.tryParse(raw.toString());
      }(),
    );
  }
}

class OrderLineItem {
  final String? productId;
  final String nameAr;
  final String nameEn;
  final int quantity;
  final int price;
  final String? image;
  final bool isAvailable;
  final String? subCategory;
  final String? posDepartment;

  const OrderLineItem({
    this.productId,
    required this.nameAr,
    required this.nameEn,
    required this.quantity,
    required this.price,
    this.image,
    this.isAvailable = true,
    this.subCategory,
    this.posDepartment,
  });

  OrderLineItem copyWith({
    String? productId,
    String? nameAr,
    String? nameEn,
    int? quantity,
    int? price,
    String? image,
    bool? isAvailable,
    String? subCategory,
    String? posDepartment,
  }) {
    return OrderLineItem(
      productId: productId ?? this.productId,
      nameAr: nameAr ?? this.nameAr,
      nameEn: nameEn ?? this.nameEn,
      quantity: quantity ?? this.quantity,
      price: price ?? this.price,
      image: image ?? this.image,
      isAvailable: isAvailable ?? this.isAvailable,
      subCategory: subCategory ?? this.subCategory,
      posDepartment: posDepartment ?? this.posDepartment,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (productId != null && productId!.isNotEmpty) 'productId': productId,
      'nameAr': nameAr,
      'nameEn': nameEn,
      'quantity': quantity,
      'price': price,
      'image': image,
      'isAvailable': isAvailable,
      if (subCategory != null && subCategory!.isNotEmpty) 'subCategory': subCategory,
      if (posDepartment != null && posDepartment!.isNotEmpty)
        'posDepartment': posDepartment,
    };
  }

  factory OrderLineItem.fromMap(Map<String, dynamic> map) {
    return OrderLineItem(
      productId: (map['productId'] ?? map['product_id'] ?? map['id'])
          ?.toString()
          .trim(),
      nameAr: (map['nameAr'] as String?) ?? '',
      nameEn: (map['nameEn'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      price: (map['price'] as num?)?.toInt() ?? 0,
      image: map['image'] as String?,
      isAvailable: (map['isAvailable'] as bool?) ?? true,
      subCategory: (map['subCategory'] ?? map['sub_category'])?.toString(),
      posDepartment: (map['posDepartment'] ?? map['pos_department'])?.toString(),
    );
  }
}

class CartItem {
  final String id;
  final String nameAr;
  final String nameEn;
  final int price;
  int count;
  final String image;
  final String category;
  final String? descriptionAr;
  final String? descriptionEn;
  final int? carYear;
  final String? carColor;
  final String? paymentMethod;
  final String? merchantPhone;
  final String? merchantStoreName;
  final String? merchantAddress;
  final double? merchantLatitude;
  final double? merchantLongitude;
  final String? merchantOpenTime;
  final String? merchantCloseTime;
  final bool? merchantIsOpen;
  final bool? merchantIsFrozen;
  final String? optionAr;
  final String? optionEn;
  final String? originalCategory;
  final String? subCategory;
  final int? merchantRatePerKm;

  CartItem({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.price,
    required this.count,
    required this.image,
    required this.category,
    this.descriptionAr,
    this.descriptionEn,
    this.carYear,
    this.carColor,
    this.paymentMethod,
    this.merchantPhone,
    this.merchantStoreName,
    this.merchantAddress,
    this.merchantLatitude,
    this.merchantLongitude,
    this.merchantOpenTime,
    this.merchantCloseTime,
    this.merchantIsOpen,
    this.merchantIsFrozen,
    this.optionAr,
    this.optionEn,
    this.originalCategory,
    this.subCategory,
    this.merchantRatePerKm,
  });
}

class ActiveOrder {
  final String id;
  final String orderNumber;
  final String dateAr;
  final String dateEn;
  final String customerNameAr;
  final String customerNameEn;
  final String customerPhone;
  final String addressAr;
  final String addressEn;
  final String noteAr;
  final String noteEn;
  final String paymentMethodAr;
  final String paymentMethodEn;
  final String statusKey;
  final String statusAr;
  final String statusEn;
  final int price;
  final int itemsCount;
  final String itemsNameAr;
  final String itemsNameEn;
  final List<OrderLineItem> lineItems;
  final String? image;
  final String? iconName;
  final String? deliveryStatusKey;
  final String? deliveryStatusAr;
  final String? deliveryStatusEn;
  final String? assignedCourierName;
  final bool isRestaurantOrder;
  final int? carYear;
  final String? carColor;
  final String? paymentMethod;
  final String? merchantPhone;
  final String? merchantStoreName;
  final double? merchantLatitude;
  final double? merchantLongitude;
  final bool requiresDelivery;
  final bool codConfirmed;
  final String? deliveredAt;
  final int? estimatedArrivalMinutes;
  final String? estimatedArrivalAt;
  final String? courierPhone;
  final double? customerLatitude;
  final double? customerLongitude;
  final String? createdAt;
  final String? merchantReadAt;
  final String? merchantDecisionAt;
  final String? groupId;
  final bool isPriceLocked;
  final bool isRated;
  final int? originalPrice;
  final int? itemsSubtotalIqd;
  final int? deliveryFeeIqd;
  final int? promoDiscountIqd;

  ActiveOrder({
    required this.id,
    required this.orderNumber,
    required this.dateAr,
    required this.dateEn,
    this.customerNameAr = 'العميل',
    this.customerNameEn = 'Customer',
    this.customerPhone = '07700000000',
    this.addressAr = 'الصويرة، العراق',
    this.addressEn = 'Al-Suwayrah, Iraq',
    this.noteAr = '',
    this.noteEn = '',
    this.paymentMethodAr = 'نقدًا',
    this.paymentMethodEn = 'Cash',
    required this.statusKey,
    required this.statusAr,
    required this.statusEn,
    required this.price,
    required this.itemsCount,
    required this.itemsNameAr,
    required this.itemsNameEn,
    this.lineItems = const [],
    this.image,
    this.iconName,
    this.deliveryStatusKey,
    this.deliveryStatusAr,
    this.deliveryStatusEn,
    this.assignedCourierName,
    this.isRestaurantOrder = false,
    this.carYear,
    this.carColor,
    this.paymentMethod,
    this.merchantPhone,
    this.merchantStoreName,
    this.merchantLatitude,
    this.merchantLongitude,
    this.requiresDelivery = true,
    this.codConfirmed = false,
    this.deliveredAt,
    this.estimatedArrivalMinutes,
    this.estimatedArrivalAt,
    this.courierPhone,
    this.customerLatitude,
    this.customerLongitude,
    this.createdAt,
    this.merchantReadAt,
    this.merchantDecisionAt,
    this.groupId,
    this.isPriceLocked = false,
    this.isRated = false,
    this.originalPrice,
    this.itemsSubtotalIqd,
    this.deliveryFeeIqd,
    this.promoDiscountIqd,
  });

  String get customerFacingStatusAr {
    switch (statusKey) {
      case 'pending':
        return 'بانتظار موافقة الإدارة';
      case 'accepted':
        return 'قبلت الإدارة الطلب';
      case 'preparing':
        return 'قيد التحضير';
      case 'delivering':
        return 'في الطريق إليك';
      case 'completed':
        return 'تم التسليم';
      case 'rejected':
        return 'رفضت الإدارة الطلب';
      case 'cancelled':
        return 'ملغي';
      case 'cancel_requested':
        return 'بانتظار موافقة الإلغاء';
      case 'return_pending':
        return 'جاري إرجاع الطلب للمتجر';
      case 'adjustment_pending':
        return 'عدّلت الإدارة الطلب — وافق أو ارفض';
      default:
        return statusAr.trim().isNotEmpty ? statusAr : statusKey;
    }
  }

  String get merchantFacingStatusAr {
    switch (statusKey) {
      case 'pending':
        return 'طلب جديد — اقبل أو ارفض';
      case 'accepted':
      case 'preparing':
        return 'قيد التحضير';
      case 'delivering':
        return 'للتوصيل';
      case 'completed':
        return 'مكتمل';
      case 'cancelled':
      case 'rejected':
        return 'ملغي';
      case 'cancel_requested':
        return 'الزبون طلب الإلغاء';
      case 'return_pending':
        return 'إرجاع للمتجر';
      case 'adjustment_pending':
        return 'بانتظار رد الزبون على التعديل';
      default:
        return statusAr.trim().isNotEmpty ? statusAr : statusKey;
    }
  }

  ActiveOrder copyWith({
    String? id,
    String? orderNumber,
    String? dateAr,
    String? dateEn,
    String? customerNameAr,
    String? customerNameEn,
    String? customerPhone,
    String? addressAr,
    String? addressEn,
    String? noteAr,
    String? noteEn,
    String? paymentMethodAr,
    String? paymentMethodEn,
    String? statusKey,
    String? statusAr,
    String? statusEn,
    int? price,
    int? itemsCount,
    String? itemsNameAr,
    String? itemsNameEn,
    List<OrderLineItem>? lineItems,
    String? image,
    String? iconName,
    String? deliveryStatusKey,
    String? deliveryStatusAr,
    String? deliveryStatusEn,
    String? assignedCourierName,
    bool? isRestaurantOrder,
    int? carYear,
    String? carColor,
    String? paymentMethod,
    String? merchantPhone,
    String? merchantStoreName,
    double? merchantLatitude,
    double? merchantLongitude,
    bool? requiresDelivery,
    bool? codConfirmed,
    String? deliveredAt,
    int? estimatedArrivalMinutes,
    String? estimatedArrivalAt,
    String? courierPhone,
    double? customerLatitude,
    double? customerLongitude,
    String? createdAt,
    String? merchantReadAt,
    String? merchantDecisionAt,
    String? groupId,
    bool? isPriceLocked,
    bool? isRated,
    int? originalPrice,
    int? itemsSubtotalIqd,
    int? deliveryFeeIqd,
    int? promoDiscountIqd,
  }) {
    return ActiveOrder(
      id: id ?? this.id,
      orderNumber: orderNumber ?? this.orderNumber,
      dateAr: dateAr ?? this.dateAr,
      dateEn: dateEn ?? this.dateEn,
      customerNameAr: customerNameAr ?? this.customerNameAr,
      customerNameEn: customerNameEn ?? this.customerNameEn,
      customerPhone: customerPhone ?? this.customerPhone,
      addressAr: addressAr ?? this.addressAr,
      addressEn: addressEn ?? this.addressEn,
      noteAr: noteAr ?? this.noteAr,
      noteEn: noteEn ?? this.noteEn,
      paymentMethodAr: paymentMethodAr ?? this.paymentMethodAr,
      paymentMethodEn: paymentMethodEn ?? this.paymentMethodEn,
      statusKey: statusKey ?? this.statusKey,
      statusAr: statusAr ?? this.statusAr,
      statusEn: statusEn ?? this.statusEn,
      price: price ?? this.price,
      itemsCount: itemsCount ?? this.itemsCount,
      itemsNameAr: itemsNameAr ?? this.itemsNameAr,
      itemsNameEn: itemsNameEn ?? this.itemsNameEn,
      lineItems: lineItems ?? this.lineItems,
      image: image ?? this.image,
      iconName: iconName ?? this.iconName,
      deliveryStatusKey: deliveryStatusKey ?? this.deliveryStatusKey,
      deliveryStatusAr: deliveryStatusAr ?? this.deliveryStatusAr,
      deliveryStatusEn: deliveryStatusEn ?? this.deliveryStatusEn,
      assignedCourierName: assignedCourierName ?? this.assignedCourierName,
      isRestaurantOrder: isRestaurantOrder ?? this.isRestaurantOrder,
      carYear: carYear ?? this.carYear,
      carColor: carColor ?? this.carColor,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      merchantPhone: merchantPhone ?? this.merchantPhone,
      merchantStoreName: merchantStoreName ?? this.merchantStoreName,
      merchantLatitude: merchantLatitude ?? this.merchantLatitude,
      merchantLongitude: merchantLongitude ?? this.merchantLongitude,
      requiresDelivery: requiresDelivery ?? this.requiresDelivery,
      codConfirmed: codConfirmed ?? this.codConfirmed,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      estimatedArrivalMinutes:
          estimatedArrivalMinutes ?? this.estimatedArrivalMinutes,
      estimatedArrivalAt: estimatedArrivalAt ?? this.estimatedArrivalAt,
      courierPhone: courierPhone ?? this.courierPhone,
      customerLatitude: customerLatitude ?? this.customerLatitude,
      customerLongitude: customerLongitude ?? this.customerLongitude,
      createdAt: createdAt ?? this.createdAt,
      merchantReadAt: merchantReadAt ?? this.merchantReadAt,
      merchantDecisionAt: merchantDecisionAt ?? this.merchantDecisionAt,
      groupId: groupId ?? this.groupId,
      isPriceLocked: isPriceLocked ?? this.isPriceLocked,
      isRated: isRated ?? this.isRated,
      originalPrice: originalPrice ?? this.originalPrice,
      itemsSubtotalIqd: itemsSubtotalIqd ?? this.itemsSubtotalIqd,
      deliveryFeeIqd: deliveryFeeIqd ?? this.deliveryFeeIqd,
      promoDiscountIqd: promoDiscountIqd ?? this.promoDiscountIqd,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'orderNumber': orderNumber,
      'dateAr': dateAr,
      'dateEn': dateEn,
      'customerNameAr': customerNameAr,
      'customerNameEn': customerNameEn,
      'customerPhone': customerPhone,
      'addressAr': addressAr,
      'addressEn': addressEn,
      'noteAr': noteAr,
      'noteEn': noteEn,
      'paymentMethodAr': paymentMethodAr,
      'paymentMethodEn': paymentMethodEn,
      'statusKey': statusKey,
      'statusAr': statusAr,
      'statusEn': statusEn,
      'price': price,
      'itemsCount': itemsCount,
      'itemsNameAr': itemsNameAr,
      'itemsNameEn': itemsNameEn,
      'lineItems': lineItems.map((item) => item.toMap()).toList(),
      'image': image,
      'iconName': iconName,
      'deliveryStatusKey': deliveryStatusKey,
      'deliveryStatusAr': deliveryStatusAr,
      'deliveryStatusEn': deliveryStatusEn,
      'assignedCourierName': assignedCourierName,
      'isRestaurantOrder': isRestaurantOrder,
      'carYear': carYear,
      'carColor': carColor,
      'paymentMethod': paymentMethod,
      'merchantPhone': merchantPhone,
      'merchantStoreName': merchantStoreName,
      'merchantLatitude': merchantLatitude,
      'merchantLongitude': merchantLongitude,
      'requiresDelivery': requiresDelivery,
      'codConfirmed': codConfirmed,
      'deliveredAt': deliveredAt,
      'estimatedArrivalMinutes': estimatedArrivalMinutes,
      'estimatedArrivalAt': estimatedArrivalAt,
      'courierPhone': courierPhone,
      'customerLatitude': customerLatitude,
      'customerLongitude': customerLongitude,
      'createdAt': createdAt,
      'merchantReadAt': merchantReadAt,
      'merchantDecisionAt': merchantDecisionAt,
      'groupId': groupId,
      'isPriceLocked': isPriceLocked,
      'isRated': isRated,
      'originalPrice': originalPrice,
      'itemsSubtotalIqd': itemsSubtotalIqd,
      'deliveryFeeIqd': deliveryFeeIqd,
      'promoDiscountIqd': promoDiscountIqd,
    };
  }

  factory ActiveOrder.fromMap(Map<String, dynamic> map) {
    final lineItemsValue = map['lineItems'];
    return ActiveOrder(
      id: (map['id'] as String?) ?? '',
      orderNumber: (map['orderNumber'] as String?) ?? '',
      dateAr: (map['dateAr'] as String?) ?? '',
      dateEn: (map['dateEn'] as String?) ?? '',
      customerNameAr: (map['customerNameAr'] as String?) ?? 'العميل',
      customerNameEn: (map['customerNameEn'] as String?) ?? 'Customer',
      customerPhone: (map['customerPhone'] as String?) ?? '07700000000',
      addressAr: (map['addressAr'] as String?) ?? 'الصويرة، العراق',
      addressEn: (map['addressEn'] as String?) ?? 'Al-Suwayrah, Iraq',
      noteAr: (map['noteAr'] as String?) ?? '',
      noteEn: (map['noteEn'] as String?) ?? '',
      paymentMethodAr: (map['paymentMethodAr'] as String?) ?? 'نقداً',
      paymentMethodEn: (map['paymentMethodEn'] as String?) ?? 'Cash',
      statusKey: (map['statusKey'] as String?) ?? 'pending',
      statusAr: (map['statusAr'] as String?) ?? '',
      statusEn: (map['statusEn'] as String?) ?? '',
      price: (map['price'] as num?)?.toInt() ?? 0,
      itemsCount: (map['itemsCount'] as num?)?.toInt() ?? 0,
      itemsNameAr: (map['itemsNameAr'] as String?) ?? '',
      itemsNameEn: (map['itemsNameEn'] as String?) ?? '',
      lineItems: lineItemsValue is List
          ? lineItemsValue
              .whereType<Map>()
              .map((item) => OrderLineItem.fromMap(
                    Map<String, dynamic>.from(item),
                  ))
              .toList()
          : const [],
      image: map['image'] as String?,
      iconName: map['iconName'] as String?,
      deliveryStatusKey: map['deliveryStatusKey'] as String?,
      deliveryStatusAr: map['deliveryStatusAr'] as String?,
      deliveryStatusEn: map['deliveryStatusEn'] as String?,
      assignedCourierName: map['assignedCourierName'] as String?,
      isRestaurantOrder: (map['isRestaurantOrder'] as bool?) ?? false,
      carYear: (map['carYear'] as num?)?.toInt() ?? (map['car_year'] as num?)?.toInt(),
      carColor: map['carColor'] as String? ?? map['car_color'] as String?,
      paymentMethod: map['paymentMethod'] as String? ?? map['payment_method'] as String?,
      merchantPhone: map['merchantPhone'] as String?,
      merchantStoreName: map['merchantStoreName'] as String?,
      merchantLatitude: (map['merchantLatitude'] as num?)?.toDouble() ??
          (map['merchant_latitude'] as num?)?.toDouble(),
      merchantLongitude: (map['merchantLongitude'] as num?)?.toDouble() ??
          (map['merchant_longitude'] as num?)?.toDouble(),
      requiresDelivery: (map['requiresDelivery'] as bool?) ?? true,
      codConfirmed: (map['codConfirmed'] as bool?) ?? false,
      deliveredAt: map['deliveredAt'] as String?,
      estimatedArrivalMinutes:
          (map['estimatedArrivalMinutes'] as num?)?.toInt(),
      estimatedArrivalAt: map['estimatedArrivalAt'] as String?,
      courierPhone: map['courierPhone'] as String?,
      customerLatitude: (map['customerLatitude'] as num?)?.toDouble(),
      customerLongitude: (map['customerLongitude'] as num?)?.toDouble(),
      createdAt: map['createdAt'] as String?,
      merchantReadAt: map['merchantReadAt'] as String?,
      merchantDecisionAt: map['merchantDecisionAt'] as String?,
      groupId: map['groupId'] as String?,
      isPriceLocked: (map['isPriceLocked'] as bool?) ?? false,
      isRated: (map['isRated'] as bool?) ?? false,
      originalPrice: (map['originalPrice'] as num?)?.toInt(),
      itemsSubtotalIqd: (map['itemsSubtotalIqd'] as num?)?.toInt() ??
          (map['items_subtotal_iqd'] as num?)?.toInt(),
      deliveryFeeIqd: (map['deliveryFeeIqd'] as num?)?.toInt() ??
          (map['delivery_fee_iqd'] as num?)?.toInt(),
      promoDiscountIqd: (map['promoDiscountIqd'] as num?)?.toInt() ??
          (map['promo_discount_iqd'] as num?)?.toInt(),
    );
  }
}
