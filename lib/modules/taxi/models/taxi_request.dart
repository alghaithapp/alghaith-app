import 'package:flutter/material.dart';

import '../utils/taxi_distance_calculator.dart';

/// أنواع خدمة التنقل
enum TaxiType { economic, sixSeater, starx11 }

extension TaxiTypeX on TaxiType {
  String get toApiName {
    switch (this) {
      case TaxiType.economic:
        return 'economic';
      case TaxiType.sixSeater:
        return 'six_seater';
      case TaxiType.starx11:
        return 'starx11';
    }
  }

  String get labelAr {
    switch (this) {
      case TaxiType.economic:
        return 'تكسي اقتصادي';
      case TaxiType.sixSeater:
        return 'سيارة 6 مقعد';
      case TaxiType.starx11:
        return 'سيارة 11 راكب';
    }
  }

  String get subtitleAr {
    switch (this) {
      case TaxiType.economic:
        return '4 مقاعد، سيارة';
      case TaxiType.sixSeater:
        return '6 مقعد، فان';
      case TaxiType.starx11:
        return '11 مقعد';
    }
  }

  /// مسار صورة النوع داخل assets/images/
  String get imageAsset {
    switch (this) {
      case TaxiType.economic:
        return 'assets/images/taxi_economy.png';
      case TaxiType.sixSeater:
        return 'assets/images/taxi_six_seater.png';
      case TaxiType.starx11:
        return 'assets/images/taxi_starx11.png';
    }
  }

  /// للعرض في تفاصيل الطلب للزبون
  String get customerServiceLabelAr => labelAr;

  IconData get icon {
    switch (this) {
      case TaxiType.economic:
        return Icons.local_taxi_rounded;
      case TaxiType.sixSeater:
        return Icons.directions_car_rounded;
      case TaxiType.starx11:
        return Icons.airport_shuttle_rounded;
    }
  }

  Color get accentColor {
    switch (this) {
      case TaxiType.economic:
        return const Color(0xFF1B5E20);
      case TaxiType.sixSeater:
        return const Color(0xFF0288D1);
      case TaxiType.starx11:
        return const Color(0xFF6A1B9A);
    }
  }

  static TaxiType fromApiName(String? name) {
    switch (name?.trim().toLowerCase()) {
      case 'starx11':
      case 'starx':
        return TaxiType.starx11;
      case 'six_seater':
      case 'sixseater':
      case '6seater':
      case '6':
        return TaxiType.sixSeater;
      case 'super':
      case 'economic':
      default:
        return TaxiType.economic;
    }
  }
}

/// نقطة توقف وسيطة في الرحلة.
class TaxiWaypoint {
  final String address;
  final double lat;
  final double lng;

  const TaxiWaypoint({
    required this.address,
    required this.lat,
    required this.lng,
  });

  Map<String, dynamic> toApiMap() => {
        'address': address,
        'lat': lat,
        'lng': lng,
      };

  factory TaxiWaypoint.fromMap(Map<String, dynamic> map) {
    return TaxiWaypoint(
      address: (map['address'] as String?) ?? (map['addressAr'] as String?) ?? '',
      lat: (map['lat'] as num?)?.toDouble() ??
          (map['latitude'] as num?)?.toDouble() ??
          0,
      lng: (map['lng'] as num?)?.toDouble() ??
          (map['longitude'] as num?)?.toDouble() ??
          0,
    );
  }
}

/// نموذج طلب التكسي
class TaxiRequest {
  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  final String id;
  final String requestNumber; // TX-XXXXXX
  final String customerName; // فقط اسم أول + أب
  final String? customerPhoto;
  final String customerPhone; // يظهر للكابتن بعد قبول الرحلة للاتصال الخارجي
  final String pickupAddress;
  final String dropoffAddress;
  final double pickupLat;
  final double pickupLng;
  final double dropoffLat;
  final double dropoffLng;
  final double distanceKm;
  final TaxiType taxiType;
  final int fareEconomic;
  final int fareSuper;
  final int fare;
  final String statusKey; // pending -> accepted -> arrived -> picked_up -> completed / cancelled
  final String statusAr;
  final int driverRating;
  final int driverRatingCount;
  final bool cashCollected;
  final DateTime? acceptedAt;
  final DateTime? completedAt;
  final String? driverId;
  final String? driverName;
  final String? driverPhoto;
  final String? driverPhone;
  final String? driverVehicleInfo;
  final String? vehicleModel;
  final String? plateNumber;
  /// صورة سيارة الكابتن (من ملف السائق).
  final String? carImage;
  final double? driverLat;
  final double? driverLng;
  final DateTime? driverLocationUpdatedAt;
  final List<String> rejectedByDriverIds;
  final String? cancellationReason;
  final bool isPaid;
  final String? noteAr;
  final String? assignedDriverName;
  final List<TaxiWaypoint> waypoints;
  final int? liveEtaSeconds;
  final double? liveEtaDistanceKm;
  final bool adminReviewRequired;
  final String? complaintNote;
  final String? cancelRequestReason;
  final DateTime? createdAt;

  final bool isRoundTrip;
  final int? waitingMinutes;

  /// المسافة المعروضة: ذهاب وعودة = ضعف مسار الذهاب. الرحلة المفتوحة تستخدم العداد.
  double get billedDistanceKm {
    if (isOpenTrip) return tripDistanceKm;
    return TaxiDistanceCalculator.billedDistanceKm(
      distanceKm,
      isRoundTrip: isRoundTrip,
    );
  }

  /// طلب صادر من رقم إدارة المنصة — يظهر للكابتن كشارة فقط.
  final bool isAdminCustomer;

  /// طلب أُنشئ من لوحة الأدمن باسم زبون (يتجاوز حصرية الأولوية).
  final bool createdViaAdmin;

  /// كابتن أولوية لطلبات الاقتصادي (أول 25 ثانية).
  final String? priorityCaptainPhone;
  final DateTime? priorityExclusiveUntil;
  final bool priorityRadarOpened;

  /// تكسي البازار
  final String? serviceKind;
  final String? tripCode;
  final int outboundFareDue;
  final int returnFareDue;
  final DateTime? returnExpiresAt;
  final bool returnSkipped;
  final int fareBeforeDiscount;
  final String? originalPickupAddress;
  final double originalPickupLat;
  final double originalPickupLng;

  // ── رحلة مفتوحة (عداد): مسافة + وقت ──
  final String tripMode;
  final DateTime? meterStartedAt;
  /// لحظة بدء احتساب الوقت بعد تجاوز المسافة المجانية (رحلات جديدة).
  final DateTime? meterChargeStartedAt;
  final double tripDistanceKm;
  final int tripMeterBase;
  final int tripPerKm;
  final int tripPerMin;
  final double tripFreeKm;
  final int meterFare;

  /// «أنا مستعجل»: عدد مرات رفع الأجرة أثناء الانتظار.
  final int hurryBumpCount;
  final int hurryBumpTotal;
  final int? baseFareBeforeHurry;
  final int hurryBumpStep;
  final int maxHurryBumps;
  /// جولة العرض على الكباتن: تزيد مع كل تحويل أو إعادة إرسال من الإدارة.
  final int renewRound;

  const TaxiRequest({
    required this.id,
    required this.requestNumber,
    this.customerName = '',
    this.customerPhoto,
    this.customerPhone = '',
    required this.pickupAddress,
    required this.dropoffAddress,
    this.pickupLat = 0,
    this.pickupLng = 0,
    this.dropoffLat = 0,
    this.dropoffLng = 0,
    this.distanceKm = 0,
    this.taxiType = TaxiType.economic,
    this.fareEconomic = 0,
    this.fareSuper = 0,
    this.fare = 0,
    this.statusKey = 'pending',
    this.statusAr = '',
    this.driverRating = 0,
    this.driverRatingCount = 0,
    this.cashCollected = false,
    this.acceptedAt,
    this.completedAt,
    this.driverId,
    this.driverName,
    this.driverPhoto,
    this.driverPhone,
    this.driverVehicleInfo,
    this.vehicleModel,
    this.plateNumber,
    this.carImage,
    this.driverLat,
    this.driverLng,
    this.driverLocationUpdatedAt,
    this.rejectedByDriverIds = const [],
    this.cancellationReason,
    this.isPaid = false,
    this.noteAr,
    this.assignedDriverName,
    this.waypoints = const [],
    this.liveEtaSeconds,
    this.liveEtaDistanceKm,
    this.adminReviewRequired = false,
    this.complaintNote,
    this.cancelRequestReason,
    this.createdAt,
    this.isRoundTrip = false,
    this.waitingMinutes,
    this.isAdminCustomer = false,
    this.createdViaAdmin = false,
    this.priorityCaptainPhone,
    this.priorityExclusiveUntil,
    this.priorityRadarOpened = false,
    this.serviceKind,
    this.tripCode,
    this.outboundFareDue = 0,
    this.returnFareDue = 0,
    this.returnExpiresAt,
    this.returnSkipped = false,
    this.fareBeforeDiscount = 0,
    this.originalPickupAddress,
    this.originalPickupLat = 0,
    this.originalPickupLng = 0,
    this.tripMode = '',
    this.meterStartedAt,
    this.meterChargeStartedAt,
    this.tripDistanceKm = 0,
    this.tripMeterBase = 2000,
    this.tripPerKm = 330,
    this.tripPerMin = 90,
    this.tripFreeKm = 1.5,
    this.meterFare = 0,
    this.hurryBumpCount = 0,
    this.hurryBumpTotal = 0,
    this.baseFareBeforeHurry,
    this.hurryBumpStep = 1000,
    this.maxHurryBumps = 10,
    this.renewRound = 0,
  });

  bool get isBazaarDelivery => serviceKind == 'taxi_delivery';

  /// هل الطلب ما زال محصوراً بكابتن الأولوية (ويُخفى عن غير ذلك الكابتن)؟
  bool isHiddenByEconomicPriorityFor(String? driverPhone) {
    if (isBazaarDelivery) return false;
    if (taxiType != TaxiType.economic) return false;
    if (priorityRadarOpened) return false;
    final priorityKey = _phoneLast10(priorityCaptainPhone);
    // بدون كابتن أولوية في الحمولة = لا حصرية (مثلاً عند إيقاف الأولوية مؤقتاً).
    if (priorityKey.isEmpty) return false;
    final myKey = _phoneLast10(driverPhone);
    DateTime? until = priorityExclusiveUntil;
    if (until == null && createdAt != null) {
      until = createdAt!.toUtc().add(const Duration(seconds: 25));
    }
    // حمولة Socket ناقصة بدون وقت: أخفِ عن غير كابتن الأولوية.
    if (until == null) {
      if (myKey.isEmpty) return true;
      return myKey != priorityKey;
    }
    if (DateTime.now().toUtc().isAfter(until.toUtc())) return false;
    if (myKey.isEmpty) return true;
    return myKey != priorityKey;
  }

  static String _phoneLast10(String? phone) {
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) return '';
    return digits.substring(digits.length - 10);
  }

  bool get isInReturnPhase =>
      isReturnWaiting || isReturnOnWay || isReturnArrived;

  int get outboundHalfDue =>
      outboundFareDue > 0 ? outboundFareDue : fare;

  int get returnHalfDue => 0;

  bool get hasFreeReturn => isBazaarDelivery;

  /// رحلة مفتوحة (عداد): بدون وجهة، والأجرة بالمسافة + الوقت.
  bool get isOpenTrip => tripMode == 'open' || serviceKind == 'open_trip';

  /// هل يمكن رفع الأجرة بزر «أنا مستعجل»؟
  bool get canHurryBumpFare =>
      isPending &&
      !isOpenTrip &&
      !isBazaarDelivery &&
      hurryBumpCount < maxHurryBumps;

  /// نوع الرحلة للكابتن: ذهاب فقط / ذهاب وعودة / مفتوحة / بازار.
  String get tripKindLabelAr {
    if (isOpenTrip) return 'رحلة مفتوحة';
    if (isBazaarDelivery) return 'توصيل بازار';
    if (isRoundTrip) return 'ذهاب وعودة';
    return 'ذهاب فقط';
  }

  /// المسافة المجانية قبل بدء احتساب الوقت + المسافة المدفوعة.
  double get meterFreeDistanceKm => tripFreeKm > 0 ? tripFreeKm : 1.2;

  int get openTripBaseFare => tripMeterBase > 0 ? tripMeterBase : 2000;
  int get openTripPerKm => tripPerKm > 0 ? tripPerKm : 330;
  int get openTripPerMin => tripPerMin > 0 ? tripPerMin : 90;

  /// رحلات قديمة: freeKm صغير → الوقت من بداية العداد مباشرة.
  bool get _openTripLegacyImmediateTime => meterFreeDistanceKm < 1.0;

  /// الثواني القابلة للفوترة (بعد freeKm للرحلات الجديدة).
  int get openTripElapsedSeconds {
    if (_openTripLegacyImmediateTime) {
      final started = meterChargeStartedAt ?? meterStartedAt;
      if (started == null) return 0;
      final seconds = DateTime.now().difference(started).inSeconds;
      return seconds < 0 ? 0 : seconds;
    }
    final chargeStart = meterChargeStartedAt;
    if (chargeStart != null) {
      final seconds = DateTime.now().difference(chargeStart).inSeconds;
      return seconds < 0 ? 0 : seconds;
    }
    if (tripDistanceKm < meterFreeDistanceKm) return 0;
    return 0;
  }

  /// مدة الرحلة المكتملة بالثواني (من القبول أو بدء العداد حتى الإكمال).
  int get completedTripDurationSeconds {
    final end = completedAt;
    if (end == null) return 0;
    final start = meterStartedAt ?? acceptedAt ?? createdAt;
    if (start == null) return 0;
    final seconds = end.difference(start).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  /// الدقائق المنقضية منذ بدء العداد.
  int get openTripMinutes => openTripElapsedSeconds ~/ 60;

  /// الأجرة اللحظية للرحلة المفتوحة (تتحرك مع الوقت حتى بدون تحديث الخادم).
  int get openTripFareNow => meterFare > 0 && meterFare >= _computedLiveFare
      ? meterFare
      : _computedLiveFare;

  /// السعر المعروض: يفضّل السعر النهائي الفعلي (العداد) عند توفره
  /// حتى لا يظهر سعر البداية القديم بدل السعر الحقيقي بعد اكتمال الرحلة.
  int get displayedFare {
    if (isOpenTrip && meterFare > fare) return meterFare;
    return fare;
  }

  int get _computedLiveFare {
    final chargeableKm =
        tripDistanceKm > meterFreeDistanceKm
            ? tripDistanceKm - meterFreeDistanceKm
            : 0.0;
    // دقائق كسرية (الثواني/60) حتى يتحرك العداد أمام المستخدم كل ثانية.
    final fractionalMinutes = openTripElapsedSeconds / 60.0;
    return (openTripBaseFare +
            openTripPerKm * chargeableKm +
            openTripPerMin * fractionalMinutes)
        .round();
  }

  String get returnDestinationAddress =>
      (originalPickupAddress ?? '').trim().isNotEmpty
          ? originalPickupAddress!.trim()
          : pickupAddress;

  double get returnDestinationLat =>
      originalPickupLat.abs() > 0.001 ? originalPickupLat : pickupLat;

  double get returnDestinationLng =>
      originalPickupLng.abs() > 0.001 ? originalPickupLng : pickupLng;

  String get pickupAddressAr => pickupAddress;
  String get dropoffAddressAr => dropoffAddress;
  String get customerNameAr => customerName;

  bool get isPending => statusKey == 'pending';
  bool get isAccepted => statusKey == 'accepted';
  bool get isOnWay => statusKey == 'on_way';
  bool get isArrived => statusKey == 'arrived';
  bool get isPickedUp => statusKey == 'picked_up' || statusKey == 'in_progress';
  bool get isCompleted => statusKey == 'completed';
  bool get isCancelled => statusKey == 'cancelled';
  bool get isCancelRequested => statusKey == 'cancel_requested';
  bool get isReturnWaiting => statusKey == 'return_waiting';
  bool get isReturnOnWay => statusKey == 'return_on_way';
  bool get isReturnArrived => statusKey == 'return_arrived';

  /// رحلة ذهاب وعودة عادية؛ رحلة البازار لها مسار تحصيل منفصل.
  bool get isStandardRoundTrip => isRoundTrip && !isBazaarDelivery;

  String? get driverNextTripStatus => switch (statusKey) {
        'accepted' || 'on_way' => 'arrived',
        'arrived' => 'picked_up',
        'picked_up' || 'in_progress' =>
          isStandardRoundTrip ? 'return_waiting' : 'completed',
        'return_waiting' => 'return_on_way',
        'return_on_way' => 'return_arrived',
        'return_arrived' => 'completed',
        _ => null,
      };

  bool get driverShouldCollectFare => driverNextTripStatus == 'completed';

  bool get canCustomerCancel =>
      !isCompleted && !isCancelled && !isReturnWaiting;

  bool get canCustomerRequestCancel =>
      isAccepted || isOnWay || isArrived;

  /// يمكن للزبون إنهاء الرحلة إذا نسي الكابتن.
  /// ذهاب وعودة: بعد العودة لنقطة الانطلاق فقط. ذهاب فقط: بعد الركوب.
  bool get canCustomerCompleteTrip =>
      isReturnArrived ||
      (!isBazaarDelivery && !isRoundTrip && isPickedUp);

  /// يمكن للزبون بدء عداد الرحلة المفتوحة إذا نسي الكابتن بعد الوصول.
  bool get canCustomerStartMeter =>
      isOpenTrip && isArrived && meterStartedAt == null;

  bool get hasAssignedDriver =>
      isAccepted ||
      isOnWay ||
      isArrived ||
      isPickedUp ||
      isCancelRequested ||
      isReturnWaiting ||
      isReturnOnWay ||
      isReturnArrived;

  /// يمكن للزبون فتح شاشة التتبع المباشر ولوحة الرحلة
  bool get canShowLiveTracking => hasAssignedDriver;

  /// يمكن إعادة نفس المسار (انطلاق + وجهة) من سجل الرحلات.
  bool get canReplayTrip =>
      pickupAddress.trim().isNotEmpty &&
      dropoffAddress.trim().isNotEmpty &&
      pickupLat.abs() > 0.001 &&
      pickupLng.abs() > 0.001 &&
      dropoffLat.abs() > 0.001 &&
      dropoffLng.abs() > 0.001;

  bool get hasComplaint => (complaintNote ?? '').trim().isNotEmpty;

  /// شكوى على الكابتن بعد اكتمال الرحلة (مرة واحدة).
  bool get canSubmitComplaint => isCompleted && !hasComplaint;

  String get taxiTypeLabelAr => taxiType.customerServiceLabelAr;

  /// نص الحالة لواجهة **الزبون**.
  String get statusLabelAr {
    switch (statusKey) {
      case 'pending':
        if (statusAr.contains('تحويل') || statusAr.contains('كابتن آخر')) {
          return statusAr;
        }
        return 'قيد الانتظار';
      case 'accepted':
        return 'تم قبول الطلب';
      case 'on_way':
        return 'الكابتن في الطريق إليك';
      case 'arrived':
        return 'وصل الكابتن';
      case 'picked_up':
        return isBazaarDelivery ? 'في الطريق إلى البازار' : 'أنت في الرحلة';
      case 'completed':
        return 'اكتملت الرحلة';
      case 'cancelled':
        return 'ملغي';
      case 'cancel_requested':
        return 'بانتظار موافقة الكابتن على الإلغاء';
      case 'return_waiting':
        return isBazaarDelivery
            ? 'وصلت للبازار — احفظ كود العودة المجانية'
            : 'وصلت للوجهة — بانتظار بدء العودة';
      case 'return_on_way':
        return isBazaarDelivery
            ? 'الكابتن في طريق العودة إليك'
            : 'في طريق العودة إلى نقطة الانطلاق';
      case 'return_arrived':
        return isBazaarDelivery
            ? 'وصل الكابتن — العودة مجانية'
            : 'وصلت لنقطة الانطلاق — أنهِ الرحلة';
      default:
        return statusAr.isNotEmpty ? statusAr : statusKey;
    }
  }

  /// نص الحالة لواجهة **الكابتن** (بدون مخاطبة الزبون).
  String get driverStatusLabelAr {
    switch (statusKey) {
      case 'pending':
        if (statusAr.contains('تحويل') || statusAr.contains('كابتن آخر')) {
          return statusAr;
        }
        return 'بانتظار القبول';
      case 'accepted':
        return 'مقبولة — توجّه للزبون';
      case 'on_way':
        return 'أنت في الطريق للزبون';
      case 'arrived':
        return 'وصلت لمكان الزبون';
      case 'picked_up':
      case 'in_progress':
        return isBazaarDelivery
            ? 'الزبون معك — إلى البازار'
            : 'الزبون معك في الرحلة';
      case 'completed':
        return 'اكتملت الرحلة';
      case 'cancelled':
        return 'رحلة ملغاة';
      case 'cancel_requested':
        return 'الزبون طلب الإلغاء';
      case 'return_waiting':
        return isBazaarDelivery
            ? 'بانتظار العودة — حصّل أجرة الذهاب'
            : isRoundTrip
                ? 'وصلت للوجهة — بانتظار بدء العودة'
                : 'بانتظار الزبون للعودة';
      case 'return_on_way':
        return isBazaarDelivery
            ? 'في طريق العودة المجانية'
            : 'في طريق العودة لنقطة الانطلاق';
      case 'return_arrived':
        return isBazaarDelivery
            ? 'وصلت — العودة مجانية، أنهِ الرحلة'
            : 'وصلت لنقطة انطلاق الزبون — أنهِ الرحلة';
      default:
        return statusAr.isNotEmpty ? statusAr : statusKey;
    }
  }

  String get rideTypeAr => taxiTypeLabelAr;

  String get vehicleModelDisplay {
    final model = vehicleModel?.trim();
    if (model != null && model.isNotEmpty) return model;
    final info = driverVehicleInfo?.trim() ?? '';
    if (info.contains(' / ')) return info.split(' / ').first.trim();
    return info.isNotEmpty ? info : 'مركبة';
  }

  String get plateNumberDisplay {
    final plate = plateNumber?.trim();
    if (plate != null && plate.isNotEmpty) return plate;
    final info = driverVehicleInfo?.trim() ?? '';
    if (info.contains(' / ')) {
      return info.split(' / ').last.trim();
    }
    return '';
  }

  bool get hasCarImage => (carImage ?? '').trim().isNotEmpty;

  bool get hasDriverLocation =>
      driverLat != null && driverLng != null && driverLat != 0 && driverLng != 0;

  bool get hasFreshDriverLocation {
    final updatedAt = driverLocationUpdatedAt;
    if (!hasDriverLocation || updatedAt == null) return false;
    final age = DateTime.now().difference(updatedAt);
    return age >= const Duration(seconds: -10) &&
        age < const Duration(seconds: 90);
  }

  bool get hasLiveEta => liveEtaSeconds != null && liveEtaSeconds! > 0;

  String get liveEtaLabelAr {
    final secs = liveEtaSeconds;
    if (secs == null || secs <= 0) return '';
    return TaxiDistanceCalculator.formatDrivingDurationAr(secs);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'requestNumber': requestNumber,
      'customerName': customerName,
      if (customerPhoto != null && customerPhoto!.isNotEmpty)
        'customerPhoto': customerPhoto,
      'customerPhone': customerPhone,
      'pickupAddress': pickupAddress,
      'dropoffAddress': dropoffAddress,
      'pickupLat': pickupLat,
      'pickupLng': pickupLng,
      'dropoffLat': dropoffLat,
      'dropoffLng': dropoffLng,
      'distanceKm': distanceKm,
      'taxiType': taxiType.toApiName,
      'fareEconomic': fareEconomic,
      'fareSuper': fareSuper,
      'fare': fare,
      'statusKey': statusKey,
      'statusAr': statusAr,
      'driverRating': driverRating,
      'driverRatingCount': driverRatingCount,
      'cashCollected': cashCollected,
      'acceptedAt': acceptedAt?.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'driverId': driverId,
      'driverName': driverName,
      if (driverPhoto != null && driverPhoto!.isNotEmpty) 'driverPhoto': driverPhoto,
      'driverPhone': driverPhone,
      'driverVehicleInfo': driverVehicleInfo,
      'vehicleModel': vehicleModel,
      'plateNumber': plateNumber,
      if (carImage != null && carImage!.isNotEmpty) 'carImage': carImage,
      'driverLat': driverLat,
      'driverLng': driverLng,
      if (driverLocationUpdatedAt != null)
        'driverLocationUpdatedAt': driverLocationUpdatedAt!.toIso8601String(),
      'rejectedByDriverIds': rejectedByDriverIds,
      'cancellationReason': cancellationReason,
      'isPaid': isPaid,
      if (noteAr != null) 'noteAr': noteAr,
      if (assignedDriverName != null) 'assignedDriverName': assignedDriverName,
      'waypoints': waypoints.map((wp) => wp.toApiMap()).toList(),
      if (liveEtaSeconds != null) 'liveEtaSeconds': liveEtaSeconds,
      if (liveEtaDistanceKm != null) 'liveEtaDistanceKm': liveEtaDistanceKm,
      'adminReviewRequired': adminReviewRequired,
      if (complaintNote != null && complaintNote!.isNotEmpty)
        'complaintNote': complaintNote,
      if (cancelRequestReason != null) 'cancelRequestReason': cancelRequestReason,
      if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      'isRoundTrip': isRoundTrip,
      if (waitingMinutes != null) 'waitingMinutes': waitingMinutes,
      'isAdminCustomer': isAdminCustomer,
      'tripMode': tripMode,
      if (meterStartedAt != null)
        'meterStartedAt': meterStartedAt!.toIso8601String(),
      if (meterChargeStartedAt != null)
        'meterChargeStartedAt': meterChargeStartedAt!.toIso8601String(),
      'tripDistanceKm': tripDistanceKm,
      'tripMeterBase': tripMeterBase,
      'tripPerKm': tripPerKm,
      'tripPerMin': tripPerMin,
      'tripFreeKm': tripFreeKm,
      'meterFare': meterFare,
      'hurryBumpCount': hurryBumpCount,
      'hurryBumpTotal': hurryBumpTotal,
      if (baseFareBeforeHurry != null) 'baseFareBeforeHurry': baseFareBeforeHurry,
      'hurryBumpStep': hurryBumpStep,
      'maxHurryBumps': maxHurryBumps,
    };
  }

  factory TaxiRequest.fromMap(Map<String, dynamic> map) {
    return TaxiRequest(
      id: (map['id'] as String?) ?? '',
      requestNumber: (map['requestNumber'] as String?) ?? '',
      customerName: (map['customerName'] as String?) ?? '',
      customerPhoto: (map['customerPhoto'] as String?)?.trim(),
      customerPhone: (map['customerPhone'] as String?) ?? '',
      pickupAddress: (map['pickupAddress'] as String?) ?? '',
      dropoffAddress: (map['dropoffAddress'] as String?) ?? '',
      pickupLat: (map['pickupLat'] as num?)?.toDouble() ?? 0.0,
      pickupLng: (map['pickupLng'] as num?)?.toDouble() ?? 0.0,
      dropoffLat: (map['dropoffLat'] as num?)?.toDouble() ?? 0.0,
      dropoffLng: (map['dropoffLng'] as num?)?.toDouble() ?? 0.0,
      distanceKm: (map['distanceKm'] as num?)?.toDouble() ?? 0.0,
      taxiType: TaxiTypeX.fromApiName(map['taxiType']?.toString()),
      fareEconomic: (map['fareEconomic'] as num?)?.toInt() ?? 0,
      fareSuper: (map['fareSuper'] as num?)?.toInt() ?? 0,
      fare: (map['fare'] as num?)?.toInt() ?? 0,
      statusKey: (map['statusKey'] as String?) ?? 'pending',
      statusAr: (map['statusAr'] as String?) ?? '',
      driverRating: (map['driverRating'] as num?)?.toInt() ?? 0,
      driverRatingCount: (map['driverRatingCount'] as num?)?.toInt() ?? 0,
      cashCollected: (map['cashCollected'] as bool?) ?? false,
      acceptedAt: map['acceptedAt'] != null
          ? DateTime.tryParse(map['acceptedAt'] as String)
          : null,
      completedAt: map['completedAt'] != null
          ? DateTime.tryParse(map['completedAt'] as String)
          : null,
      driverId: map['driverId'] as String?,
      driverName: map['driverName'] as String?,
      driverPhoto: (map['driverPhoto'] as String?)?.trim(),
      driverPhone: map['driverPhone'] as String?,
      driverVehicleInfo: map['driverVehicleInfo'] as String?,
      vehicleModel: map['vehicleModel'] as String?,
      plateNumber: map['plateNumber'] as String?,
      carImage: (map['carImage'] as String?)?.trim(),
      driverLat: (map['driverLat'] as num?)?.toDouble(),
      driverLng: (map['driverLng'] as num?)?.toDouble(),
      driverLocationUpdatedAt: _parseDate(map['driverLocationUpdatedAt']),
      rejectedByDriverIds: map['rejectedByDriverIds'] is List
          ? (map['rejectedByDriverIds'] as List)
              .map((e) => e.toString())
              .toList()
          : const [],
      cancellationReason: map['cancellationReason'] as String?,
      isPaid: (map['isPaid'] as bool?) ?? false,
      noteAr: map['noteAr'] as String?,
      assignedDriverName: map['assignedDriverName'] as String?,
      waypoints: map['waypoints'] is List
          ? (map['waypoints'] as List)
              .whereType<Map>()
              .map((e) => TaxiWaypoint.fromMap(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      liveEtaSeconds: (map['liveEtaSeconds'] as num?)?.toInt(),
      liveEtaDistanceKm: (map['liveEtaDistanceKm'] as num?)?.toDouble(),
      adminReviewRequired: (map['adminReviewRequired'] as bool?) ?? false,
      complaintNote: (map['complaintNote'] as String?)?.trim(),
      cancelRequestReason: map['cancelRequestReason'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'] as String)
          : null,
      isRoundTrip: (map['isRoundTrip'] as bool?) ??
          (map['tripType']?.toString() == 'round_trip' ||
              map['tripType']?.toString() == 'bazaar_round_trip'),
      waitingMinutes: (map['waitingMinutes'] as num?)?.toInt(),
      isAdminCustomer: _parseAdminCustomerFlag(map['isAdminCustomer']),
      createdViaAdmin: map['createdViaAdmin'] == true ||
          (map['adminCreatedBy']?.toString().trim().isNotEmpty ?? false),
      priorityCaptainPhone: map['priorityCaptainPhone']?.toString().trim(),
      priorityExclusiveUntil: map['priorityExclusiveUntil'] != null
          ? DateTime.tryParse(map['priorityExclusiveUntil'].toString())
          : null,
      priorityRadarOpened: map['priorityRadarOpened'] == true,
      serviceKind: map['serviceKind']?.toString(),
      tripCode: map['tripCode']?.toString(),
      outboundFareDue: (map['outboundFareDue'] as num?)?.toInt() ?? 0,
      returnFareDue: (map['returnFareDue'] as num?)?.toInt() ?? 0,
      returnExpiresAt: map['returnExpiresAt'] != null
          ? DateTime.tryParse(map['returnExpiresAt'].toString())
          : null,
      returnSkipped: map['returnSkipped'] == true,
      fareBeforeDiscount: (map['fareBeforeDiscount'] as num?)?.toInt() ?? 0,
      originalPickupAddress: map['originalPickupAddress']?.toString(),
      originalPickupLat:
          (map['originalPickupLat'] as num?)?.toDouble() ?? 0,
      originalPickupLng:
          (map['originalPickupLng'] as num?)?.toDouble() ?? 0,
      tripMode: (map['tripMode'] as String?)?.trim() ?? '',
      meterStartedAt: _parseDate(map['meterStartedAt']),
      meterChargeStartedAt: _parseDate(map['meterChargeStartedAt']),
      tripDistanceKm: (map['tripDistanceKm'] as num?)?.toDouble() ?? 0,
      tripMeterBase:
          (map['tripMeterBase'] as num?)?.toInt() ?? 2000,
      tripPerKm: (map['tripPerKm'] as num?)?.toInt() ?? 330,
      tripPerMin: (map['tripPerMin'] as num?)?.toInt() ?? 90,
      tripFreeKm: (map['tripFreeKm'] as num?)?.toDouble() ?? 1.5,
      meterFare: (map['meterFare'] as num?)?.toInt() ?? 0,
      hurryBumpCount: (map['hurryBumpCount'] as num?)?.toInt() ?? 0,
      hurryBumpTotal: (map['hurryBumpTotal'] as num?)?.toInt() ?? 0,
      baseFareBeforeHurry: (map['baseFareBeforeHurry'] as num?)?.toInt(),
      hurryBumpStep: (map['hurryBumpStep'] as num?)?.toInt() ?? 1000,
      maxHurryBumps: (map['maxHurryBumps'] as num?)?.toInt() ?? 10,
      renewRound: ((map['transferCount'] as num?)?.toInt() ?? 0) +
          ((map['rematchCount'] as num?)?.toInt() ?? 0),
    );
  }

  TaxiRequest copyWith({
    String? id,
    String? requestNumber,
    String? customerName,
    String? customerPhoto,
    String? customerPhone,
    String? pickupAddress,
    String? dropoffAddress,
    double? pickupLat,
    double? pickupLng,
    double? dropoffLat,
    double? dropoffLng,
    double? distanceKm,
    TaxiType? taxiType,
    int? fareEconomic,
    int? fareSuper,
    int? fare,
    String? statusKey,
    String? statusAr,
    int? driverRating,
    int? driverRatingCount,
    bool? cashCollected,
    DateTime? acceptedAt,
    DateTime? completedAt,
    String? driverId,
    String? driverName,
    String? driverPhoto,
    String? driverPhone,
    String? driverVehicleInfo,
    String? vehicleModel,
    String? plateNumber,
    String? carImage,
    double? driverLat,
    double? driverLng,
    DateTime? driverLocationUpdatedAt,
    List<String>? rejectedByDriverIds,
    String? cancellationReason,
    bool? isPaid,
    String? noteAr,
    String? assignedDriverName,
    List<TaxiWaypoint>? waypoints,
    int? liveEtaSeconds,
    double? liveEtaDistanceKm,
    bool? adminReviewRequired,
    String? complaintNote,
    String? cancelRequestReason,
    DateTime? createdAt,
    bool? isRoundTrip,
    int? waitingMinutes,
    bool? isAdminCustomer,
    bool? createdViaAdmin,
    String? priorityCaptainPhone,
    DateTime? priorityExclusiveUntil,
    bool? priorityRadarOpened,
    String? serviceKind,
    String? tripCode,
    int? outboundFareDue,
    int? returnFareDue,
    DateTime? returnExpiresAt,
    bool? returnSkipped,
    int? fareBeforeDiscount,
    String? originalPickupAddress,
    double? originalPickupLat,
    double? originalPickupLng,
    String? tripMode,
    DateTime? meterStartedAt,
    DateTime? meterChargeStartedAt,
    double? tripDistanceKm,
    int? tripMeterBase,
    int? tripPerKm,
    int? tripPerMin,
    double? tripFreeKm,
    int? meterFare,
    int? hurryBumpCount,
    int? hurryBumpTotal,
    int? baseFareBeforeHurry,
    int? hurryBumpStep,
    int? maxHurryBumps,
  }) {
    return TaxiRequest(
      id: id ?? this.id,
      requestNumber: requestNumber ?? this.requestNumber,
      customerName: customerName ?? this.customerName,
      customerPhoto: customerPhoto ?? this.customerPhoto,
      customerPhone: customerPhone ?? this.customerPhone,
      pickupAddress: pickupAddress ?? this.pickupAddress,
      dropoffAddress: dropoffAddress ?? this.dropoffAddress,
      pickupLat: pickupLat ?? this.pickupLat,
      pickupLng: pickupLng ?? this.pickupLng,
      dropoffLat: dropoffLat ?? this.dropoffLat,
      dropoffLng: dropoffLng ?? this.dropoffLng,
      distanceKm: distanceKm ?? this.distanceKm,
      taxiType: taxiType ?? this.taxiType,
      fareEconomic: fareEconomic ?? this.fareEconomic,
      fareSuper: fareSuper ?? this.fareSuper,
      fare: fare ?? this.fare,
      statusKey: statusKey ?? this.statusKey,
      statusAr: statusAr ?? this.statusAr,
      driverRating: driverRating ?? this.driverRating,
      driverRatingCount: driverRatingCount ?? this.driverRatingCount,
      cashCollected: cashCollected ?? this.cashCollected,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      completedAt: completedAt ?? this.completedAt,
      driverId: driverId ?? this.driverId,
      driverName: driverName ?? this.driverName,
      driverPhoto: driverPhoto ?? this.driverPhoto,
      driverPhone: driverPhone ?? this.driverPhone,
      driverVehicleInfo: driverVehicleInfo ?? this.driverVehicleInfo,
      vehicleModel: vehicleModel ?? this.vehicleModel,
      plateNumber: plateNumber ?? this.plateNumber,
      carImage: carImage ?? this.carImage,
      driverLat: driverLat ?? this.driverLat,
      driverLng: driverLng ?? this.driverLng,
      driverLocationUpdatedAt:
          driverLocationUpdatedAt ?? this.driverLocationUpdatedAt,
      rejectedByDriverIds: rejectedByDriverIds ?? this.rejectedByDriverIds,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      isPaid: isPaid ?? this.isPaid,
      noteAr: noteAr ?? this.noteAr,
      assignedDriverName: assignedDriverName ?? this.assignedDriverName,
      waypoints: waypoints ?? this.waypoints,
      liveEtaSeconds: liveEtaSeconds ?? this.liveEtaSeconds,
      liveEtaDistanceKm: liveEtaDistanceKm ?? this.liveEtaDistanceKm,
      adminReviewRequired: adminReviewRequired ?? this.adminReviewRequired,
      complaintNote: complaintNote ?? this.complaintNote,
      cancelRequestReason: cancelRequestReason ?? this.cancelRequestReason,
      createdAt: createdAt ?? this.createdAt,
      isRoundTrip: isRoundTrip ?? this.isRoundTrip,
      waitingMinutes: waitingMinutes ?? this.waitingMinutes,
      isAdminCustomer: isAdminCustomer ?? this.isAdminCustomer,
      createdViaAdmin: createdViaAdmin ?? this.createdViaAdmin,
      priorityCaptainPhone: priorityCaptainPhone ?? this.priorityCaptainPhone,
      priorityExclusiveUntil:
          priorityExclusiveUntil ?? this.priorityExclusiveUntil,
      priorityRadarOpened: priorityRadarOpened ?? this.priorityRadarOpened,
      serviceKind: serviceKind ?? this.serviceKind,
      tripCode: tripCode ?? this.tripCode,
      outboundFareDue: outboundFareDue ?? this.outboundFareDue,
      returnFareDue: returnFareDue ?? this.returnFareDue,
      returnExpiresAt: returnExpiresAt ?? this.returnExpiresAt,
      returnSkipped: returnSkipped ?? this.returnSkipped,
      fareBeforeDiscount: fareBeforeDiscount ?? this.fareBeforeDiscount,
      originalPickupAddress:
          originalPickupAddress ?? this.originalPickupAddress,
      originalPickupLat: originalPickupLat ?? this.originalPickupLat,
      originalPickupLng: originalPickupLng ?? this.originalPickupLng,
      tripMode: tripMode ?? this.tripMode,
      meterStartedAt: meterStartedAt ?? this.meterStartedAt,
      meterChargeStartedAt:
          meterChargeStartedAt ?? this.meterChargeStartedAt,
      tripDistanceKm: tripDistanceKm ?? this.tripDistanceKm,
      tripMeterBase: tripMeterBase ?? this.tripMeterBase,
      tripPerKm: tripPerKm ?? this.tripPerKm,
      tripPerMin: tripPerMin ?? this.tripPerMin,
      tripFreeKm: tripFreeKm ?? this.tripFreeKm,
      meterFare: meterFare ?? this.meterFare,
      hurryBumpCount: hurryBumpCount ?? this.hurryBumpCount,
      hurryBumpTotal: hurryBumpTotal ?? this.hurryBumpTotal,
      baseFareBeforeHurry: baseFareBeforeHurry ?? this.baseFareBeforeHurry,
      hurryBumpStep: hurryBumpStep ?? this.hurryBumpStep,
      maxHurryBumps: maxHurryBumps ?? this.maxHurryBumps,
      renewRound: renewRound,
    );
  }
}

bool _parseAdminCustomerFlag(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final raw = value?.toString().trim().toLowerCase() ?? '';
  return raw == '1' || raw == 'true' || raw == 'yes';
}
