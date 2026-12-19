/// سجل تنبيهات طلبات الكابتن والتطبيق مفتوح: تنبيه واحد لكل جولة من أي طريق
/// وصلت (Push أو القائمة/السوكيت)، والجولة المجدَّدة (رفع أجرة / تحويل / إعادة
/// إرسال) تُنبِّه من جديد.
class IncomingAlertLedger {
  IncomingAlertLedger({DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// الخادم لا يعيد الإرسال داخل الجولة الواحدة، لكن القائمة أو الرسالة
  /// المرافقة قد تسبق الـ Push أو تتبعه بثوانٍ.
  static const Duration duplicateWindow = Duration(seconds: 20);
  static const int _maxEntries = 80;

  final DateTime Function() _now;

  /// [round] مجهولة (null) بعد Push من خادم قديم لا يرسلها، وتملؤها القائمة.
  final Map<String, ({DateTime at, int fare, int? round})> _alerts = {};

  /// مع [round] من الخادم: Push متأخر للجولة نفسها لا يُنبِّه مهما تأخر.
  bool shouldAlertFromPush(String requestId, {int fare = 0, int? round}) {
    final last = _alerts[requestId];
    final now = _now();
    if (last != null && !_raised(last.fare, fare)) {
      final lastRound = last.round;
      final duplicate = round != null && lastRound != null
          ? round <= lastRound
          : now.difference(last.at) <= duplicateWindow;
      if (duplicate) return false;
    }
    _store(
      requestId,
      now,
      _max(fare, last?.fare ?? 0),
      round == null ? null : _max(round, last?.round ?? 0),
    );
    return true;
  }

  /// [round] = عدد مرات التحويل وإعادة الإرسال كما يرسله الخادم.
  bool shouldAlertFromList(String requestId, {int fare = 0, int round = 0}) {
    final last = _alerts[requestId];
    final now = _now();
    if (last == null) {
      _store(requestId, now, fare, round);
      return true;
    }
    final lastRound = last.round;
    final renewed = lastRound != null
        ? round > lastRound
        : round > 0 && now.difference(last.at) > duplicateWindow;
    final alert = renewed || _raised(last.fare, fare);
    _store(
      requestId,
      alert ? now : last.at,
      _max(fare, last.fare),
      _max(round, lastRound ?? 0),
    );
    return alert;
  }

  static bool _raised(int before, int fare) => before > 0 && fare > before;

  static int _max(int a, int b) => a > b ? a : b;

  void _store(String id, DateTime at, int fare, int? round) {
    _alerts[id] = (at: at, fare: fare, round: round);
    if (_alerts.length > _maxEntries) _alerts.remove(_alerts.keys.first);
  }
}
