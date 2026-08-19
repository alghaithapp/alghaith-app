/// خيارات مدة التوقف في رحلة بنقطة توقف، ورسوم الانتظار المضافة للأجرة.
class TaxiStopWaitOption {
  const TaxiStopWaitOption({
    required this.minutes,
    required this.extraFare,
    required this.labelAr,
  });

  final int minutes;
  final int extraFare;
  final String labelAr;
}

class TaxiStopWaitOptions {
  static const List<TaxiStopWaitOption> all = [
    TaxiStopWaitOption(minutes: 15, extraFare: 500, labelAr: '15 دقيقة'),
    TaxiStopWaitOption(minutes: 30, extraFare: 1000, labelAr: '30 دقيقة'),
    TaxiStopWaitOption(minutes: 60, extraFare: 4000, labelAr: '1 ساعة'),
    TaxiStopWaitOption(minutes: 120, extraFare: 8000, labelAr: '2 ساعة'),
    TaxiStopWaitOption(minutes: 180, extraFare: 12000, labelAr: '3 ساعات'),
    TaxiStopWaitOption(minutes: 240, extraFare: 16000, labelAr: '4 ساعات'),
    TaxiStopWaitOption(minutes: 300, extraFare: 20000, labelAr: '5 ساعات'),
  ];

  static TaxiStopWaitOption? optionForMinutes(int? minutes) {
    if (minutes == null || minutes <= 0) return null;
    for (final option in all) {
      if (option.minutes == minutes) return option;
    }
    return null;
  }

  static int feeForMinutes(int? minutes) =>
      optionForMinutes(minutes)?.extraFare ?? 0;

  static String labelForMinutes(int? minutes) =>
      optionForMinutes(minutes)?.labelAr ?? '';

  static String extraFareText(int extraFare) => '+$extraFare د.ع';

  static String menuLabel(TaxiStopWaitOption option) =>
      '${option.labelAr} — ${extraFareText(option.extraFare)}';

  static String durationBadge(int? minutes) {
    final label = labelForMinutes(minutes);
    return label.isEmpty ? '' : 'مدة التوقف: $label';
  }
}
