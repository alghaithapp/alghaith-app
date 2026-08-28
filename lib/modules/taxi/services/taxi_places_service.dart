import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../utils/polyline_decoder.dart';
import '../utils/route_destination_trim.dart';
import '../utils/taxi_distance_calculator.dart';

/// اقتراح مكان من Google Places أو قاعدة محلية.
class TaxiPlaceSuggestion {
  final String displayName;
  final String? subtitle;
  final LatLng? latLng;
  final String? googlePlaceId;
  /// مصدر الاقتراح: builtin | extra | server | google
  final String? source;
  /// مسافة تقريبية (خط مستقيم) من نقطة المرجع بالكيلومتر.
  final double? distanceKm;
  /// منطقة الخدمة التابعة لها (مثلاً suwayra = الصويرة).
  final String? serviceAreaId;

  const TaxiPlaceSuggestion({
    required this.displayName,
    this.subtitle,
    this.latLng,
    this.googlePlaceId,
    this.source,
    this.distanceKm,
    this.serviceAreaId,
  });

  bool get isGoogle => source == 'google' || googlePlaceId != null;

  TaxiPlaceSuggestion copyWith({
    String? displayName,
    String? subtitle,
    LatLng? latLng,
    String? googlePlaceId,
    String? source,
    double? distanceKm,
    String? serviceAreaId,
  }) {
    return TaxiPlaceSuggestion(
      displayName: displayName ?? this.displayName,
      subtitle: subtitle ?? this.subtitle,
      latLng: latLng ?? this.latLng,
      googlePlaceId: googlePlaceId ?? this.googlePlaceId,
      source: source ?? this.source,
      distanceKm: distanceKm ?? this.distanceKm,
      serviceAreaId: serviceAreaId ?? this.serviceAreaId,
    );
  }

  String? get sourceLabelAr {
    switch (source) {
      case 'server':
        return 'محفوظ — يُحدَّث بدون تحديث التطبيق';
      case 'builtin':
        return 'حي أو معلم محلي';
      case 'extra':
        return 'مكان مهم';
      case 'saved':
        return 'محفوظ';
      case 'google':
        return 'خرائط Google';
      default:
        return null;
    }
  }
}

/// مسار قيادة مع مدة ومسافة من واجهة Directions.
class TaxiDrivingRoute {
  final List<LatLng> points;
  final int? durationSeconds;
  final double? distanceMeters;
  final bool isApproximate;
  final List<TaxiDrivingRoute>? alternatives;

  const TaxiDrivingRoute({
    this.points = const [],
    this.durationSeconds,
    this.distanceMeters,
    this.isApproximate = false,
    this.alternatives,
  });

  double? get distanceKm {
    final meters = distanceMeters;
    if (meters == null || meters <= 0) return null;
    return meters / 1000.0;
  }
}

/// بحث الأماكن والمسارات عبر Google Maps (نفس بيانات تطبيق Google Maps).
class TaxiPlacesService {
  static const _biasLat = 32.9256;
  static const _biasLng = 44.7766;

  static String? lastAutocompleteStatus;
  static String? lastAutocompleteError;

  static String get _apiKey => AppConfig.googleMapsApiKey;

  static bool get isGoogleConfigured =>
      _apiKey.isNotEmpty && !_apiKey.startsWith('YOUR_');

  /// اقتراحات أماكن — Google Places Autocomplete.
  static Future<List<TaxiPlaceSuggestion>> autocomplete(
    String query, {
    LatLng? bias,
    int maxResults = 15,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];

    final center = bias ?? const LatLng(_biasLat, _biasLng);
    if (!isGoogleConfigured) {
      if (kDebugMode) debugPrint('[TaxiPlaces] Google API key not configured');
      return _backendPlaceSearch(trimmed, center, maxResults: maxResults);
    }

    final google = await _googleAutocomplete(trimmed, center, maxResults);
    if (google.isNotEmpty) return google;
    return _backendPlaceSearch(trimmed, center, maxResults: maxResults);
  }

  static Future<List<TaxiPlaceSuggestion>> _googleAutocomplete(
    String trimmed,
    LatLng center,
    int maxResults,
  ) async {
    try {
      final params = {
        'input': trimmed,
        'key': _apiKey,
        'language': 'ar',
        'components': 'country:iq',
        'location': '${center.latitude},${center.longitude}',
        'radius': '80000',
      };
      final uri = Uri.https(
        'maps.googleapis.com',
        '/maps/api/place/autocomplete/json',
        params,
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        lastAutocompleteStatus = 'HTTP_${response.statusCode}';
        lastAutocompleteError = response.body;
        if (kDebugMode) {
          debugPrint('[TaxiPlaces] Autocomplete HTTP ${response.statusCode}');
        }
        return [];
      }

      final data = jsonDecode(response.body);
      if (data is! Map) return [];

      final status = data['status']?.toString() ?? 'UNKNOWN';
      lastAutocompleteStatus = status;
      lastAutocompleteError = data['error_message']?.toString();

      if (status != 'OK') {
        if (kDebugMode && status != 'ZERO_RESULTS') {
          debugPrint(
            '[TaxiPlaces] Autocomplete $status: ${lastAutocompleteError ?? ''}',
          );
        }
        return [];
      }

      final predictions = data['predictions'];
      if (predictions is! List) return [];

      return predictions.take(maxResults).map((item) {
        if (item is! Map) {
          return const TaxiPlaceSuggestion(displayName: '');
        }
        final main =
            (item['structured_formatting']?['main_text'] ?? item['description'])
                ?.toString()
                .trim();
        final secondary =
            item['structured_formatting']?['secondary_text']?.toString().trim();
        final description = item['description']?.toString().trim();
        return TaxiPlaceSuggestion(
          displayName: (main?.isNotEmpty == true ? main! : description) ?? '',
          subtitle: secondary,
          googlePlaceId: item['place_id']?.toString(),
          source: 'google',
        );
      }).where((s) => s.displayName.isNotEmpty).toList();
    } catch (error) {
      lastAutocompleteStatus = 'EXCEPTION';
      lastAutocompleteError = error.toString();
      if (kDebugMode) {
        debugPrint('[TaxiPlaces] Autocomplete error: $error');
      }
      return [];
    }
  }

  /// تفاصيل مكان (إحداثيات دقيقة) من place_id.
  static Future<TaxiPlaceSuggestion?> placeDetails(String placeId) async {
    if (placeId.trim().isEmpty || !isGoogleConfigured) return null;
    try {
      final params = {
        'place_id': placeId,
        'key': _apiKey,
        'language': 'ar',
        'fields': 'geometry,formatted_address,name',
      };
      final uri = Uri.https(
        'maps.googleapis.com',
        '/maps/api/place/details/json',
        params,
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map || data['status'] != 'OK') return null;
      final result = data['result'];
      if (result is! Map) return null;

      final location = result['geometry']?['location'];
      if (location is! Map) return null;
      final lat = (location['lat'] as num?)?.toDouble();
      final lng = (location['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;

      final name = result['name']?.toString().trim();
      final formatted = result['formatted_address']?.toString().trim();
      return TaxiPlaceSuggestion(
        displayName: (formatted?.isNotEmpty == true
                ? formatted!
                : name?.isNotEmpty == true
                    ? name!
                    : 'موقع محدد'),
        latLng: LatLng(lat, lng),
        googlePlaceId: placeId,
      );
    } catch (_) {
      return null;
    }
  }

  /// تحويل الإحداثيات إلى عنوان (Google Geocoding) مع تفضيل الحي/الشارع.
  static Future<String> reverseGeocode(LatLng point) async {
    final resolved = await resolveMapTapPlace(point);
    return resolved.displayName;
  }

  /// عند الضغط المطوّل على الخريطة: يعرض إحداثيات رقمية مباشرة
  /// (بدلاً من اسم أقرب حي أو مكان — بناءً على طلب المستخدم).
  static Future<TaxiPlaceSuggestion> resolveMapTapPlace(LatLng point) async {
    return TaxiPlaceSuggestion(
      displayName: _fallbackCoordsLabel(point),
      latLng: point,
    );
  }

  static Future<TaxiPlaceSuggestion?> _backendReverseGeocode(LatLng point) async {
    if (!AppConfig.isBackendConfigured) return null;
    try {
      final result = await ApiClient.instance.post(
        '/maps/reverse-geocode',
        body: {'latitude': point.latitude, 'longitude': point.longitude},
      );
      if (result is! Map) return null;

      final name = result['name']?.toString().trim() ?? '';
      final address = result['address']?.toString().trim() ?? '';
      final label = name.isNotEmpty ? name : address;
      if (label.isEmpty || _looksLikeBareCoordsOrPlusCode(label)) return null;

      final lat = (result['latitude'] as num?)?.toDouble();
      final lng = (result['longitude'] as num?)?.toDouble();
      final isPoi = result['isPoi'] == true;

      return TaxiPlaceSuggestion(
        displayName: label,
        subtitle: address.isNotEmpty && address != label ? address : null,
        latLng: isPoi && lat != null && lng != null ? LatLng(lat, lng) : point,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<TaxiPlaceSuggestion>> _backendPlaceSearch(
    String query,
    LatLng center, {
    int maxResults = 8,
  }) async {
    if (!AppConfig.isBackendConfigured) return [];
    try {
      final result = await ApiClient.instance.post(
        '/maps/place-search',
        body: {
          'query': query,
          'latitude': center.latitude,
          'longitude': center.longitude,
        },
      );
      final rawResults = (result is Map) ? result['results'] : null;
      if (rawResults is! List) return [];

      final suggestions = <TaxiPlaceSuggestion>[];
      for (final entry in rawResults.take(maxResults)) {
        if (entry is! Map) continue;
        final name = entry['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        final lat = (entry['latitude'] as num?)?.toDouble();
        final lng = (entry['longitude'] as num?)?.toDouble();
        if (lat == null || lng == null) continue;
        final address = entry['address']?.toString().trim() ?? '';
        suggestions.add(
          TaxiPlaceSuggestion(
            displayName: name,
            subtitle: address.isNotEmpty && address != name ? address : null,
            latLng: LatLng(lat, lng),
            source: 'server',
          ),
        );
      }
      return suggestions;
    } catch (_) {
      return [];
    }
  }

  static Future<TaxiPlaceSuggestion?> _nearbyPlace(LatLng point) async {
    try {
      final params = {
        'location': '${point.latitude},${point.longitude}',
        'rankby': 'distance',
        'key': _apiKey,
        'language': 'ar',
      };
      final uri = Uri.https(
        'maps.googleapis.com',
        '/maps/api/place/nearbysearch/json',
        params,
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map || data['status'] != 'OK') return null;
      final results = data['results'];
      if (results is! List || results.isEmpty) return null;

      for (final raw in results.take(8)) {
        if (raw is! Map) continue;
        final name = raw['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;

        final geometry = raw['geometry'];
        final location = geometry is Map ? geometry['location'] : null;
        final lat = (location is Map ? location['lat'] as num? : null)?.toDouble();
        final lng = (location is Map ? location['lng'] as num? : null)?.toDouble();
        if (lat == null || lng == null) continue;

        final placeCoord = LatLng(lat, lng);
        final meters = _haversineMeters(point, placeCoord);
        // نقبل فقط الأماكن القريبة جداً من نقطة النقر (أيقونة المشفى/المطعم)
        if (meters > 90) continue;

        final vicinity = raw['vicinity']?.toString().trim() ?? '';
        final types = (raw['types'] is List)
            ? (raw['types'] as List).map((e) => e.toString()).toList()
            : const <String>[];
        if (!_looksLikeSelectablePoi(types, name)) continue;

        final label = vicinity.isNotEmpty ? '$name، $vicinity' : name;
        return TaxiPlaceSuggestion(
          displayName: label,
          latLng: placeCoord,
          googlePlaceId: raw['place_id']?.toString(),
        );
      }
    } catch (_) {}
    return null;
  }

  static bool _looksLikeSelectablePoi(List<String> types, String name) {
    const preferred = {
      'point_of_interest',
      'establishment',
      'hospital',
      'doctor',
      'pharmacy',
      'restaurant',
      'cafe',
      'food',
      'meal_takeaway',
      'supermarket',
      'grocery_or_supermarket',
      'shopping_mall',
      'store',
      'mosque',
      'school',
      'university',
      'bank',
      'atm',
      'gas_station',
      'parking',
      'lodging',
      'park',
      'gym',
      'beauty_salon',
      'hair_care',
      'local_government_office',
      'police',
      'fire_station',
      'bus_station',
      'train_station',
      'subway_station',
      'airport',
      'car_dealer',
      'car_repair',
    };
    if (types.any(preferred.contains)) return true;
    // بعض النتائج تكون بدون أنواع مفيدة لكن لها اسم واضح غير رقمي
    final digitsOnly = RegExp(r'^[\d\s,.\-+]+$');
    return name.trim().length >= 3 && !digitsOnly.hasMatch(name.trim());
  }

  static Future<TaxiPlaceSuggestion?> _reverseGeocodeDetailed(LatLng point) async {
    try {
      // بدون result_type الضيق حتى لا نفقد أسماء الأحياء والأماكن في العراق
      final params = {
        'latlng': '${point.latitude},${point.longitude}',
        'key': _apiKey,
        'language': 'ar',
      };
      final uri = Uri.https(
        'maps.googleapis.com',
        '/maps/api/geocode/json',
        params,
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map || data['status'] != 'OK') return null;
      final results = data['results'];
      if (results is! List || results.isEmpty) return null;

      for (final raw in results) {
        if (raw is! Map) continue;
        final label = _formatGeocodeResult(raw);
        if (label == null || label.isEmpty) continue;
        if (_looksLikeBareCoordsOrPlusCode(label)) continue;
        return TaxiPlaceSuggestion(displayName: label, latLng: point);
      }

      // آخر محاولة: أي عنوان غير فارغ
      final first = results.first;
      if (first is Map) {
        final formatted = first['formatted_address']?.toString().trim();
        if (formatted != null &&
            formatted.isNotEmpty &&
            !_looksLikeBareCoordsOrPlusCode(formatted)) {
          return TaxiPlaceSuggestion(displayName: formatted, latLng: point);
        }
      }
    } catch (_) {}
    return null;
  }

  static String? _formatGeocodeResult(Map raw) {
    final components = raw['address_components'];
    if (components is! List) {
      return raw['formatted_address']?.toString().trim();
    }

    String? pick(Set<String> types) {
      for (final c in components) {
        if (c is! Map) continue;
        final cTypes = (c['types'] is List)
            ? (c['types'] as List).map((e) => e.toString()).toSet()
            : <String>{};
        if (cTypes.intersection(types).isNotEmpty) {
          final longName = c['long_name']?.toString().trim() ?? '';
          if (longName.isNotEmpty) return longName;
        }
      }
      return null;
    }

    final poi = pick({'point_of_interest', 'establishment', 'premise'});
    final route = pick({'route', 'street_address'});
    final neighborhood = pick({
      'neighborhood',
      'sublocality',
      'sublocality_level_1',
      'sublocality_level_2',
    });
    final locality = pick({'locality', 'administrative_area_level_2'});
    final city = pick({'administrative_area_level_1'});

    final parts = <String>[];
    if (poi != null) parts.add(poi);
    if (route != null && route != poi) parts.add(route);
    if (neighborhood != null &&
        neighborhood != route &&
        neighborhood != poi &&
        neighborhood != locality) {
      parts.add(neighborhood);
    }
    if (locality != null && !parts.contains(locality)) parts.add(locality);
    if (city != null && !parts.contains(city) && parts.length < 3) {
      parts.add(city);
    }

    if (parts.isNotEmpty) return parts.join('، ');

    final formatted = raw['formatted_address']?.toString().trim();
    return (formatted != null && formatted.isNotEmpty) ? formatted : null;
  }

  static bool _looksLikeBareCoordsOrPlusCode(String value) {
    final v = value.trim();
    if (RegExp(r'^-?\d+(\.\d+)?\s*,\s*-?\d+(\.\d+)?$').hasMatch(v)) {
      return true;
    }
    // Plus codes مثل 8CQX+2M
    if (RegExp(r'^[A-Z0-9]{4,}\+[A-Z0-9]{2,}').hasMatch(v)) return true;
    if (RegExp(r'^[A-Z0-9]{4,}\+[A-Z0-9]{2,},').hasMatch(v)) {
      // إن كان plus code فقط بدون حي واضح بعده
      final after = v.split(',').skip(1).join(',').trim();
      return after.isEmpty;
    }
    return false;
  }

  static double _haversineMeters(LatLng a, LatLng b) {
    const earth = 6371000.0;
    final dLat = _degToRad(b.latitude - a.latitude);
    final dLng = _degToRad(b.longitude - a.longitude);
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);
    final h = (math.sin(dLat / 2) * math.sin(dLat / 2)) +
        (math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2));
    return 2 * earth * math.asin(math.sqrt(h));
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// مسار القيادة — الخادم أولاً ثم Google ثم Mapbox ثم خط مباشر.
  static Future<TaxiDrivingRoute> fetchDrivingRoute(LatLng from, LatLng to) async {
    final backend = await _backendDirections(from, to);
    if (backend.points.length >= 2) return _finalizeDrivingRoute(backend, from, to);

    final google = await _googleDirections(from, to, alternatives: false);
    if (google.points.length >= 2) {
      return _finalizeDrivingRoute(google, from, to);
    }

    final mapbox = await _mapboxDirections(from, to);
    if (mapbox.points.length >= 2) {
      return _finalizeDrivingRoute(mapbox, from, to);
    }

    return _finalizeDrivingRoute(_straightLineRoute(from, to), from, to);
  }

  static Future<List<TaxiDrivingRoute>> fetchDrivingRouteAlternatives(
    LatLng from,
    LatLng to,
  ) async {
    final rawRoutes = <TaxiDrivingRoute>[];

    // Mapbox عبر الخادم يستخدم approaches=unrestricted — يقلّل الاستدارات البعيدة.
    // الآن يعيد أيضاً المسارات البديلة لنختار منها الأقصر.
    final backend = await _backendDirections(from, to);
    if (backend.points.length >= 2) {
      rawRoutes.add(backend);
      if (backend.alternatives != null) {
        rawRoutes.addAll(backend.alternatives!);
      }
    }

    if (isGoogleConfigured) {
      final main = await _googleDirections(from, to, alternatives: true);
      if (main.points.length >= 2) {
        rawRoutes.add(main);
        if (main.alternatives != null) {
          rawRoutes.addAll(main.alternatives!);
        }
      }
    }

    if (rawRoutes.isEmpty) {
      return [await fetchDrivingRoute(from, to)];
    }

    final routes = rawRoutes
        .where((route) => route.points.length >= 2)
        .map((route) => _finalizeDrivingRoute(route, from, to))
        .toList()
      ..sort((a, b) {
        final da = a.distanceMeters ?? double.infinity;
        final db = b.distanceMeters ?? double.infinity;
        return da.compareTo(db);
      });

    if (routes.isEmpty) return [await fetchDrivingRoute(from, to)];
    if (routes.length > 2) return routes.sublist(0, 2);
    return routes;
  }

  /// نسبة المسافة القصوى المقبولة مقارنةً بالخط المستقيم.
  /// يمنع التضخم عند وجود نقطة على الجهة المعاكسة من الطريق
  /// (استدارة طويلة حول طريق أحادي الاتجاه / جسر).
  static const double maxRouteDistanceMultiplier = 2.8;

  /// حدّ متكيّف: الرحلات القصيرة أكثر عرضة لمشكلة "الجهة المعاكسة"
  /// (تقاطع مع جسر/حاجز وسطي) فتضبط بنسبة أدق، أما الطويلة فقد تحتاج
  /// التفافاً مشروعاً أكبر (أنهار/جسور) فتسمح بهامش أوسع.
  static double maxDistanceMultiplierFor(double straightMeters) {
    if (straightMeters < 3000) return 2.5;
    if (straightMeters < 10000) return 2.8;
    return 3.2;
  }

  static TaxiDrivingRoute _finalizeDrivingRoute(
    TaxiDrivingRoute route,
    LatLng origin,
    LatLng destination,
  ) {
    if (route.points.length < 2) return route;
    final trimmed = trimRouteNearEndpoints(
      points: route.points,
      origin: origin,
      destination: destination,
      distanceMeters: route.distanceMeters,
      durationSeconds: route.durationSeconds,
    );

    // حدّ ذكاء: إذا كانت مسافة الطريق أطول بشكل غير طبيعي من الخط المستقيم
    // (نقطة على الجهة المعاكسة) نضبطها إلى حد معقول بدل تضخم الأجرة.
    var distanceMeters = trimmed.distanceMeters;
    var isApproximate = route.isApproximate;
    if (distanceMeters != null && distanceMeters > 0) {
      final straightMeters = TaxiDistanceCalculator.calculateDistance(
            origin.latitude,
            origin.longitude,
            destination.latitude,
            destination.longitude,
          ) *
          1000;
      final maxReasonable =
          straightMeters * maxDistanceMultiplierFor(straightMeters);
      if (distanceMeters > maxReasonable) {
        distanceMeters = maxReasonable;
        isApproximate = true;
      }
    }

    return TaxiDrivingRoute(
      points: trimmed.points,
      distanceMeters: distanceMeters,
      durationSeconds: trimmed.durationSeconds,
      isApproximate: isApproximate,
    );
  }

  static Future<TaxiDrivingRoute> _backendDirections(LatLng from, LatLng to) async {
    if (!AppConfig.isBackendConfigured) return const TaxiDrivingRoute();
    try {
      final result = await ApiClient.instance.post(
        '/maps/driving-route',
        body: {
          'pickupLatitude': from.latitude,
          'pickupLongitude': from.longitude,
          'dropoffLatitude': to.latitude,
          'dropoffLongitude': to.longitude,
        },
      );
      if (result is! Map) return const TaxiDrivingRoute();

      TaxiDrivingRoute? mainRoute;
      final altRoutes = <TaxiDrivingRoute>[];

      // استلام كل المسارات (الرئيسية + البدائل) واختيار الأقصر
      final routesPayload = result['routes'];
      if (routesPayload is List && routesPayload.isNotEmpty) {
        final parsed = routesPayload.whereType<Map>().map((r) {
          final rawPoints = r['points'];
          final points = <LatLng>[];
          if (rawPoints is List) {
            for (final entry in rawPoints) {
              if (entry is! Map) continue;
              final lat = (entry['latitude'] as num?)?.toDouble();
              final lng = (entry['longitude'] as num?)?.toDouble();
              if (lat == null || lng == null) continue;
              points.add(LatLng(lat, lng));
            }
          }
          return TaxiDrivingRoute(
            points: points,
            durationSeconds: (r['durationSeconds'] as num?)?.toInt(),
            distanceMeters: (r['distanceMeters'] as num?)?.toDouble(),
          );
        }).where((r) => r.points.length >= 2).toList();

        parsed.sort(
          (a, b) => (a.distanceMeters ?? double.infinity).compareTo(b.distanceMeters ?? double.infinity),
        );

        if (parsed.isNotEmpty) {
          mainRoute = parsed.first;
          if (parsed.length > 1) altRoutes.addAll(parsed.skip(1));
        }
      } else {
        // التوافق القديم: نقاط مفردة
        final rawPoints = result['points'];
        final points = <LatLng>[];
        if (rawPoints is List) {
          for (final entry in rawPoints) {
            if (entry is! Map) continue;
            final lat = (entry['latitude'] as num?)?.toDouble();
            final lng = (entry['longitude'] as num?)?.toDouble();
            if (lat == null || lng == null) continue;
            points.add(LatLng(lat, lng));
          }
        }
        if (points.length >= 2) {
          mainRoute = TaxiDrivingRoute(
            points: points,
            durationSeconds: (result['durationSeconds'] as num?)?.toInt(),
            distanceMeters: (result['distanceMeters'] as num?)?.toDouble(),
          );
        }
      }

      if (mainRoute == null) return const TaxiDrivingRoute();
      return TaxiDrivingRoute(
        points: mainRoute.points,
        durationSeconds: mainRoute.durationSeconds,
        distanceMeters: mainRoute.distanceMeters,
        alternatives: altRoutes.isNotEmpty ? altRoutes : null,
      );
    } catch (_) {
      return const TaxiDrivingRoute();
    }
  }

  static TaxiDrivingRoute _straightLineRoute(LatLng from, LatLng to) {
    const steps = 24;
    final points = <LatLng>[];
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      points.add(
        LatLng(
          from.latitude + (to.latitude - from.latitude) * t,
          from.longitude + (to.longitude - from.longitude) * t,
        ),
      );
    }

    final distanceKm = TaxiDistanceCalculator.calculateDistance(
      from.latitude,
      from.longitude,
      to.latitude,
      to.longitude,
    );

    return TaxiDrivingRoute(
      points: points,
      distanceMeters: distanceKm * 1000,
      durationSeconds:
          TaxiDistanceCalculator.estimateDrivingDurationSeconds(distanceKm),
      isApproximate: true,
    );
  }

  static TaxiDrivingRoute _routeFromDirectionsMap(Map route) {
    final polyline = route['overview_polyline']?['points']?.toString();
    if (polyline == null || polyline.isEmpty) return const TaxiDrivingRoute();

    int? durationSeconds;
    double? distanceMeters;
    final legs = route['legs'];
    if (legs is List) {
      for (final leg in legs) {
        if (leg is! Map) continue;
        final legDuration = (leg['duration']?['value'] as num?)?.toInt();
        final legDistance = (leg['distance']?['value'] as num?)?.toDouble();
        if (legDuration != null && legDuration > 0) durationSeconds = (durationSeconds ?? 0) + legDuration;
        if (legDistance != null && legDistance > 0) distanceMeters = (distanceMeters ?? 0) + legDistance;
      }
    }

    return TaxiDrivingRoute(
      points: decodeGooglePolyline(polyline),
      durationSeconds: durationSeconds,
      distanceMeters: distanceMeters,
    );
  }

  static Future<TaxiDrivingRoute> _googleDirections(LatLng from, LatLng to, {bool alternatives = false}) async {
    if (!isGoogleConfigured) return const TaxiDrivingRoute();
    try {
      final params = <String, String>{
        'origin': '${from.latitude},${from.longitude}',
        'destination': '${to.latitude},${to.longitude}',
        'key': _apiKey,
        'language': 'ar',
        'mode': 'driving',
        'traffic_model': 'best_guess',
        'departure_time': 'now',
      };
      if (alternatives) params['alternatives'] = 'true';
      final uri = Uri.https('maps.googleapis.com', '/maps/api/directions/json', params);
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return const TaxiDrivingRoute();

      final data = jsonDecode(response.body);
      if (data is! Map || data['status'] != 'OK') return const TaxiDrivingRoute();
      final routes = data['routes'];
      if (routes is! List || routes.isEmpty) return const TaxiDrivingRoute();

      final mainRoute = _routeFromDirectionsMap(routes.first);
      if (mainRoute.points.length < 2) return const TaxiDrivingRoute();

      final altRoutes = <TaxiDrivingRoute>[];
      if (alternatives && routes.length > 1) {
        for (var i = 1; i < routes.length && i < 3; i++) {
          final alt = _routeFromDirectionsMap(routes[i]);
          if (alt.points.length >= 2) altRoutes.add(alt);
        }
      }

      return TaxiDrivingRoute(
        points: mainRoute.points,
        durationSeconds: mainRoute.durationSeconds,
        distanceMeters: mainRoute.distanceMeters,
        alternatives: altRoutes.isNotEmpty ? altRoutes : null,
      );
    } catch (_) {
      return const TaxiDrivingRoute();
    }
  }

  static Future<TaxiDrivingRoute> _mapboxDirections(LatLng from, LatLng to) async {
    final token = AppConfig.effectiveMapboxPublicToken;
    if (token.isEmpty || !token.startsWith('pk.')) return const TaxiDrivingRoute();
    try {
      final uri = Uri.parse(
        'https://api.mapbox.com/directions/v5/mapbox/driving/'
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?geometries=geojson&access_token=$token'
        // unrestricted على الطرفين يمنع فرض وصول من جهة الرصيف (استدارة طويلة).
        '&language=ar&overview=full&approaches=unrestricted;unrestricted',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return const TaxiDrivingRoute();

      final data = jsonDecode(response.body);
      final routes = data['routes'] as List?;
      if (routes == null || routes.isEmpty) return const TaxiDrivingRoute();
      final route = routes[0];
      if (route is! Map) return const TaxiDrivingRoute();

      final geometry = route['geometry'] as Map?;
      final coordinates = geometry?['coordinates'] as List?;
      if (coordinates == null || coordinates.length < 2) {
        return const TaxiDrivingRoute();
      }

      final durationSeconds = (route['duration'] as num?)?.round();
      final distanceMeters = (route['distance'] as num?)?.toDouble();

      return TaxiDrivingRoute(
        points: coordinates
            .map(
              (c) => LatLng(
                (c[1] as num).toDouble(),
                (c[0] as num).toDouble(),
              ),
            )
            .toList(),
        durationSeconds:
            durationSeconds != null && durationSeconds > 0 ? durationSeconds : null,
        distanceMeters:
            distanceMeters != null && distanceMeters > 0 ? distanceMeters : null,
      );
    } catch (_) {
      return const TaxiDrivingRoute();
    }
  }

  static String _fallbackCoordsLabel(LatLng point) =>
      '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
}
