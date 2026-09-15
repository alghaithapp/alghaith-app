import 'taxi_stop_wait_options.dart';

/// خيارات انتظار الزبون في رحلة ذهاب وعودة (في الوجهة قبل العودة).
class TaxiRoundTripWaitOption {
  const TaxiRoundTripWaitOption({
    required this.minutes,
    required this.extraFare,
    required this.labelAr,
  });

  final int minutes;
  final int extraFare;
  final String labelAr;
}

class TaxiRoundTripWaitOptions {
  static const int freeGraceMinutes = 5;

  static const List<TaxiRoundTripWaitOption> options = [
    TaxiRoundTripWaitOption(minutes: 10, extraFare: 500, labelAr: '10 دقائق'),
    TaxiRoundTripWaitOption(minutes: 20, extraFare: 1000, labelAr: '20 دقيقة'),
    TaxiRoundTripWaitOption(minutes: 30, extraFare: 1500, labelAr: '30 دقيقة'),
    TaxiRoundTripWaitOption(minutes: 40, extraFare: 2000, labelAr: '40 دقيقة'),
  ];

  static const int defaultMinutes = 10;

  static TaxiRoundTripWaitOption? optionForMinutes(int? minutes) {
    if (minutes == null || minutes <= 0) return null;
    for (final option in options) {
      if (option.minutes == minutes) return option;
    }
    return null;
  }

  static int feeForMinutes(int? minutes) =>
      optionForMinutes(minutes)?.extraFare ?? 0;

  static String extraFareText(int extraFare) =>
      extraFare <= 0 ? 'مجاني' : '+$extraFare د.ع';

  static String durationBadge(int? minutes) {
    final option = optionForMinutes(minutes);
    if (option == null) return '';
    return 'انتظار العودة: ${option.labelAr} (${extraFareText(option.extraFare)})';
  }

  static String waitHintAr() =>
      'أول $freeGraceMinutes دقائق مجانية — اختر المدة الإجمالية في الوجهة';

  static String requestWaitBadge({
    required bool isRoundTrip,
    required bool hasWaypointStop,
    int? waitingMinutes,
  }) {
    if (isRoundTrip && !hasWaypointStop) {
      return durationBadge(waitingMinutes);
    }
    if (hasWaypointStop) {
      return TaxiStopWaitOptions.durationBadge(waitingMinutes);
    }
    return '';
  }
}
