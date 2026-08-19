import '../../../services/app_config_service.dart';

/// خيارات مدة التوقف في رحلة بنقطة توقف، ورسوم الانتظار المضافة للأجرة.
class TaxiStopWaitOption {
  const TaxiStopWaitOption({
    required this.minutes,
    required this.labelAr,
  });

  final int minutes;
  final String labelAr;

  int extraFareFor(double distanceKm) =>
      TaxiStopWaitOptions.feeForMinutes(minutes, distanceKm: distanceKm);
}

class TaxiStopWaitOptions {
  static const List<TaxiStopWaitOption> cityOptions = [
    TaxiStopWaitOption(minutes: 15, labelAr: '15 دقيقة'),
    TaxiStopWaitOption(minutes: 30, labelAr: '30 دقيقة'),
    TaxiStopWaitOption(minutes: 60, labelAr: '1 ساعة'),
    TaxiStopWaitOption(minutes: 120, labelAr: '2 ساعة'),
    TaxiStopWaitOption(minutes: 180, labelAr: '3 ساعات'),
    TaxiStopWaitOption(minutes: 240, labelAr: '4 ساعات'),
    TaxiStopWaitOption(minutes: 300, labelAr: '5 ساعات'),
  ];

  static const List<TaxiStopWaitOption> longTripOptions = [
    TaxiStopWaitOption(minutes: 15, labelAr: '15 دقيقة'),
    TaxiStopWaitOption(minutes: 30, labelAr: '30 دقيقة'),
    TaxiStopWaitOption(minutes: 60, labelAr: '1 ساعة'),
    TaxiStopWaitOption(minutes: 120, labelAr: '2 ساعة'),
    TaxiStopWaitOption(minutes: 180, labelAr: '3 ساعات'),
    TaxiStopWaitOption(minutes: 240, labelAr: '4 ساعات'),
    TaxiStopWaitOption(minutes: 300, labelAr: '5 ساعات'),
    TaxiStopWaitOption(minutes: 360, labelAr: '6 ساعات'),
    TaxiStopWaitOption(minutes: 420, labelAr: '7 ساعات'),
    TaxiStopWaitOption(minutes: 480, labelAr: '8 ساعات'),
    TaxiStopWaitOption(minutes: 540, labelAr: '9 ساعات'),
    TaxiStopWaitOption(minutes: 600, labelAr: '10 ساعات'),
    TaxiStopWaitOption(minutes: 660, labelAr: '11 ساعة'),
    TaxiStopWaitOption(minutes: 720, labelAr: '12 ساعة'),
  ];

  static const Map<int, int> _cityFees = {
    15: 500,
    30: 1000,
    60: 4000,
    120: 8000,
    180: 12000,
    240: 16000,
    300: 20000,
  };

  static List<TaxiStopWaitOption> get all => cityOptions;

  static double get longTripWaitMinKm =>
      _d(AppConfigService.instance.taxiPricing, 'longTripWaitMinKm', 20);

  static int get longTripWaitFreeHours =>
      _i(AppConfigService.instance.taxiPricing, 'longTripWaitFreeHours', 4);

  static int get longTripWaitHourlyFee =>
      _i(AppConfigService.instance.taxiPricing, 'longTripWaitHourlyFee', 4000);

  static bool isLongTripWait(double distanceKm) =>
      distanceKm.isFinite && distanceKm >= longTripWaitMinKm;

  static List<TaxiStopWaitOption> optionsForDistance(double distanceKm) =>
      isLongTripWait(distanceKm) ? longTripOptions : cityOptions;

  static TaxiStopWaitOption? optionForMinutes(int? minutes) {
    if (minutes == null || minutes <= 0) return null;
    for (final option in longTripOptions) {
      if (option.minutes == minutes) return option;
    }
    for (final option in cityOptions) {
      if (option.minutes == minutes) return option;
    }
    return null;
  }

  static int feeForMinutes(int? minutes, {double distanceKm = 0}) {
    final option = optionForMinutes(minutes);
    if (option == null) return 0;
    if (isLongTripWait(distanceKm)) {
      final extraHours = (option.minutes ~/ 60) - longTripWaitFreeHours;
      return extraHours > 0 ? extraHours * longTripWaitHourlyFee : 0;
    }
    return _cityFees[option.minutes] ?? 0;
  }

  static String labelForMinutes(int? minutes) =>
      optionForMinutes(minutes)?.labelAr ?? '';

  static String extraFareText(int extraFare) =>
      extraFare <= 0 ? 'مجاني' : '+$extraFare د.ع';

  static String menuLabel(TaxiStopWaitOption option, {double distanceKm = 0}) =>
      '${option.labelAr} — ${extraFareText(option.extraFareFor(distanceKm))}';

  static String durationBadge(int? minutes) {
    final label = labelForMinutes(minutes);
    return label.isEmpty ? '' : 'مدة التوقف: $label';
  }

  static int _i(Map<String, dynamic> pricing, String key, int fallback) {
    final v = pricing[key];
    if (v is int) return v;
    if (v is double) return v.round();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static double _d(Map<String, dynamic> pricing, String key, double fallback) {
    final v = pricing[key];
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }
}
