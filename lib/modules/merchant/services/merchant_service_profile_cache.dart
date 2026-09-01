/// Per-service merchant profile cache — keeps restaurant / product / professional
/// data isolated on the same phone account.
class MerchantServiceProfileCache {
  static String profileKey(String serviceId, {String serviceSubCategory = ''}) {
    final id = serviceId.trim();
    final sub = serviceSubCategory.trim();
    if (sub.isEmpty) return id;
    return '$id::$sub';
  }

  static Map<String, String> parseProfileKey(String key) {
    final raw = key.trim();
    final parts = raw.split('::');
    if (parts.length >= 2) {
      return {
        'serviceId': parts.first,
        'serviceSubCategory': parts.sublist(1).join('::'),
      };
    }
    return {'serviceId': raw, 'serviceSubCategory': ''};
  }

  static String resolveSubCategory(Map<String, dynamic>? store) {
    if (store == null) return '';
    final direct = (store['serviceSubCategory'] ?? store['service_sub_category'])
        ?.toString()
        .trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final info = store['professionalInfo'] ?? store['professional_info'];
    if (info is Map) {
      final nested = (info['serviceSubCategory'] ?? info['service_sub_category'])
          ?.toString()
          .trim();
      if (nested != null && nested.isNotEmpty) return nested;
    }
    return '';
  }

  static Map<String, dynamic> extractFromStore(
    Map<String, dynamic> store, {
    required String serviceId,
    String serviceSubCategory = '',
  }) {
    return {
      'serviceId': serviceId,
      'name': store['name']?.toString() ?? store['store_name']?.toString() ?? '',
      'description': store['description']?.toString() ?? '',
      'restaurantCategory': store['restaurantCategory']?.toString() ??
          store['restaurant_category']?.toString(),
      'restaurantCuisine': store['restaurantCuisine']?.toString() ??
          store['restaurant_cuisine']?.toString(),
      'serviceSubCategory': serviceSubCategory.isNotEmpty
          ? serviceSubCategory
          : resolveSubCategory(store),
      'professionalCategoryId': store['professionalCategoryId']?.toString(),
      'professionalInfo': store['professionalInfo'] ?? store['professional_info'],
      'coverImageBase64': store['coverImageBase64']?.toString() ??
          store['cover_image_url']?.toString() ??
          store['coverImage']?.toString(),
      'logoImageBase64': store['logoImageBase64']?.toString() ??
          store['logo_image_url']?.toString() ??
          store['logoImage']?.toString(),
      'profileImageBase64': store['profileImageBase64']?.toString() ??
          store['profile_image_base64']?.toString(),
      'workSampleImagesBase64':
          store['workSampleImagesBase64'] ?? store['work_sample_images_base64'],
      'phone': store['phone']?.toString() ?? '',
      'whatsapp': store['whatsapp']?.toString() ?? '',
      'address': store['address']?.toString() ?? '',
      'governorate': store['governorate']?.toString() ?? '',
      'district': store['district']?.toString() ?? '',
      'locality': store['locality']?.toString() ?? '',
      'area': store['area']?.toString() ?? '',
      'latitude': store['latitude'] ?? store['lat'],
      'longitude': store['longitude'] ?? store['lng'],
      'openTime': store['openTime'] ?? store['open_time'],
      'closeTime': store['closeTime'] ?? store['close_time'],
      'doctorPhone': store['doctorPhone'] ?? store['doctor_phone'],
      'clinicPhone': store['clinicPhone'] ?? store['clinic_phone'],
      'deliveryFee': store['deliveryFee'] ?? store['delivery_fee'],
      'ratePerKm': store['ratePerKm'] ?? store['rate_per_km'],
      'rate_per_km': store['rate_per_km'] ?? store['ratePerKm'],
      'deliveryAreas': store['deliveryAreas'] ?? store['delivery_areas'],
      'productSections': store['productSections'] ?? store['product_sections'],
      'specialty': store['specialty'],
      'specialties': store['specialties'],
      'workingDays': store['workingDays'],
      'showPhoneToCustomers':
          store['showPhoneToCustomers'] ?? store['show_phone_to_customers'],
      'showWhatsAppToCustomers':
          store['showWhatsAppToCustomers'] ?? store['show_whatsapp_to_customers'],
    };
  }

  static Map<String, dynamic> applyToStore(
    Map<String, dynamic> baseStore,
    Map<String, dynamic> profile, {
    required String serviceId,
    String serviceSubCategory = '',
  }) {
    final next = Map<String, dynamic>.from(baseStore);
    void put(String key, dynamic value) {
      if (value == null) return;
      if (value is String && value.trim().isEmpty) return;
      next[key] = value;
    }

    put('name', profile['name'] ?? profile['storeName']);
    put('description', profile['description']);
    put('restaurantCategory', profile['restaurantCategory']);
    put('restaurant_category', profile['restaurantCategory']);
    put('restaurantCuisine', profile['restaurantCuisine']);
    put('restaurant_cuisine', profile['restaurantCuisine']);
    final sub = (profile['serviceSubCategory'] ?? serviceSubCategory)?.toString();
    if (sub != null && sub.isNotEmpty) {
      next['serviceSubCategory'] = sub;
      next['service_sub_category'] = sub;
    }
    // إن وُجد تخصص مطبخ في البروفايل بدون serviceSubCategory
    final cuisine = (profile['restaurantCuisine'] ?? profile['restaurant_cuisine'])
        ?.toString()
        .trim();
    if (cuisine != null && cuisine.isNotEmpty) {
      next['restaurantCuisine'] = cuisine;
      next['restaurant_cuisine'] = cuisine;
      if ((next['serviceSubCategory']?.toString().trim() ?? '').isEmpty) {
        next['serviceSubCategory'] = cuisine;
        next['service_sub_category'] = cuisine;
      }
    }
    put('professionalCategoryId', profile['professionalCategoryId']);
    if (profile['professionalInfo'] is Map) {
      next['professionalInfo'] = Map<String, dynamic>.from(
        profile['professionalInfo'] as Map,
      );
      next['professional_info'] = next['professionalInfo'];
    }
    put('coverImageBase64', profile['coverImageBase64'] ?? profile['coverImageUrl']);
    put('logoImageBase64', profile['logoImageBase64'] ?? profile['logoImageUrl']);
    put('profileImageBase64',
        profile['profileImageBase64'] ?? profile['profileImageUrl']);
    if (profile['workSampleImagesBase64'] != null) {
      next['workSampleImagesBase64'] = profile['workSampleImagesBase64'];
      next['work_sample_images_base64'] = profile['workSampleImagesBase64'];
    }
    put('phone', profile['phone']);
    put('whatsapp', profile['whatsapp']);
    put('address', profile['address']);
    put('governorate', profile['governorate']);
    put('district', profile['district']);
    put('locality', profile['locality']);
    put('area', profile['area']);
    if (profile['latitude'] != null) next['latitude'] = profile['latitude'];
    if (profile['longitude'] != null) next['longitude'] = profile['longitude'];
    put('openTime', profile['openTime']);
    put('closeTime', profile['closeTime']);
    put('open_time', profile['openTime']);
    put('close_time', profile['closeTime']);
    put('doctorPhone', profile['doctorPhone']);
    put('doctor_phone', profile['doctorPhone']);
    put('clinicPhone', profile['clinicPhone']);
    put('clinic_phone', profile['clinicPhone']);
    if (profile['deliveryFee'] != null) next['deliveryFee'] = profile['deliveryFee'];
    if (profile['ratePerKm'] != null) next['ratePerKm'] = profile['ratePerKm'];
    if (profile['rate_per_km'] != null) next['rate_per_km'] = profile['rate_per_km'];
    put('deliveryAreas', profile['deliveryAreas']);
    if (profile['productSections'] != null) {
      next['productSections'] = profile['productSections'];
      next['product_sections'] = profile['productSections'];
    }
    put('specialty', profile['specialty']);
    if (profile['specialties'] is List) next['specialties'] = profile['specialties'];
    if (profile['workingDays'] is List) next['workingDays'] = profile['workingDays'];

    next['category'] = serviceId;
    next['activeServiceId'] = serviceId;
    next['active_service_id'] = serviceId;
    return next;
  }

  static Map<String, Map<String, dynamic>> parseRemoteProfiles(
    dynamic raw,
  ) {
    if (raw is! Map) return {};
    final out = <String, Map<String, dynamic>>{};
    raw.forEach((key, value) {
      if (value is Map) {
        out[key.toString()] = Map<String, dynamic>.from(value);
      }
    });
    return out;
  }

  /// Ensures legacy flat-store data is copied into per-service cache entries
  /// without overwriting profiles that already exist.
  static void backfillMissingProfiles(
    Map<String, Map<String, dynamic>> profiles,
    Map<String, dynamic> store,
    List<String> serviceIds,
  ) {
    if (store.isEmpty || serviceIds.isEmpty) return;
    final name = (store['name'] ?? store['store_name'] ?? '').toString().trim();
    if (name.isEmpty) return;

    final sub = resolveSubCategory(store);

    for (final rawId in serviceIds) {
      final serviceId = rawId.trim();
      if (serviceId.isEmpty) continue;
      final hasProfile = profiles.entries.any((entry) {
        final parsed = parseProfileKey(entry.key);
        return parsed['serviceId'] == serviceId;
      });
      if (hasProfile) continue;

      profiles[profileKey(serviceId, serviceSubCategory: sub)] =
          extractFromStore(
        store,
        serviceId: serviceId,
        serviceSubCategory: sub,
      );
    }
  }
}
