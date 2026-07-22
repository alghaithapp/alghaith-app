import '../../../models/app_models.dart';
import '../../taxi/models/taxi_request.dart';

/// عنصر موحّد في مركز نشاط الزبون (طلباتي).
sealed class CustomerActivityItem {
  const CustomerActivityItem();

  DateTime get sortAt;
  bool get isActive;
}

final class MarketplaceActivityItem extends CustomerActivityItem {
  final ActiveOrder order;

  const MarketplaceActivityItem(this.order);

  @override
  DateTime get sortAt {
    final raw = order.createdAt?.trim();
    if (raw != null && raw.isNotEmpty) {
      return DateTime.tryParse(raw)?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  @override
  bool get isActive =>
      order.statusKey != 'completed' &&
      order.statusKey != 'rejected' &&
      order.statusKey != 'cancelled';
}

final class TaxiActivityItem extends CustomerActivityItem {
  final TaxiRequest request;

  const TaxiActivityItem(this.request);

  @override
  DateTime get sortAt =>
      (request.completedAt ??
              request.acceptedAt ??
              request.createdAt ??
              DateTime.fromMillisecondsSinceEpoch(0))
          .toLocal();

  @override
  bool get isActive => !request.isCompleted && !request.isCancelled;
}

/// نافذة السجل السابق: اليوم + الأيام الستة السابقة = 7 أيام.
DateTime customerActivityHistoryWindowStart([DateTime? now]) {
  final n = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(n.year, n.month, n.day);
  return todayStart.subtract(const Duration(days: 6));
}

DateTime customerActivityTodayStart([DateTime? now]) {
  final n = (now ?? DateTime.now()).toLocal();
  return DateTime(n.year, n.month, n.day);
}

bool isWithinCustomerActivityHistoryWindow(DateTime at, [DateTime? now]) {
  return !at.toLocal().isBefore(customerActivityHistoryWindowStart(now));
}

bool isCustomerActivityToday(DateTime at, [DateTime? now]) {
  return !at.toLocal().isBefore(customerActivityTodayStart(now));
}

List<CustomerActivityItem> buildCustomerActivityFeed({
  required List<ActiveOrder> orders,
  required TaxiRequest? activeTaxi,
  required List<TaxiRequest> taxiHistory,
  required bool activeOnly,
}) {
  final items = <CustomerActivityItem>[];
  final seenTaxiIds = <String>{};
  final now = DateTime.now();

  for (final order in orders) {
    final item = MarketplaceActivityItem(order);
    if (item.isActive != activeOnly) continue;
    if (!activeOnly && !isWithinCustomerActivityHistoryWindow(item.sortAt, now)) {
      continue;
    }
    items.add(item);
  }

  void addTaxi(TaxiRequest request) {
    final id = request.id.trim();
    if (id.isEmpty || seenTaxiIds.contains(id)) return;
    final item = TaxiActivityItem(request);
    if (item.isActive != activeOnly) return;
    if (!activeOnly && !isWithinCustomerActivityHistoryWindow(item.sortAt, now)) {
      return;
    }
    seenTaxiIds.add(id);
    items.add(item);
  }

  if (activeTaxi != null) addTaxi(activeTaxi);
  for (final trip in taxiHistory) {
    addTaxi(trip);
  }

  items.sort((a, b) => b.sortAt.compareTo(a.sortAt));
  return items;
}

/// يقسم السجل السابق إلى: اليوم | آخر 7 أيام (بدون اليوم).
({List<CustomerActivityItem> today, List<CustomerActivityItem> last7Days})
    splitPastCustomerActivity(List<CustomerActivityItem> pastItems) {
  final now = DateTime.now();
  final today = <CustomerActivityItem>[];
  final last7Days = <CustomerActivityItem>[];
  for (final item in pastItems) {
    if (!isWithinCustomerActivityHistoryWindow(item.sortAt, now)) continue;
    if (isCustomerActivityToday(item.sortAt, now)) {
      today.add(item);
    } else {
      last7Days.add(item);
    }
  }
  return (today: today, last7Days: last7Days);
}
