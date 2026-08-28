import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateUtils;
import '../../../core/orders/order_adjustment.dart';
import '../../../services/supabase_service.dart';
import '../../../models/app_models.dart';
import '../../../modules/notifications/services/notification_hub.dart';
import '../../../utils/courier_profile_fields.dart';
import '../../../data/repositories/database_repository.dart';

class DeliveryService extends ChangeNotifier {
  // ── Delivery state ─────────────────────────────────────────────
  Map<String, dynamic>? _courierProfile;

  // ── Cross-domain state (set by AppProvider) ────────────────────
  String? _authPhone;
  String? _customerPhone;
  String? _userRole;

  // ── Getters ─────────────────────────────────────────────────────
  Map<String, dynamic>? get courierProfile => _courierProfile;
  bool get hasCourierProfile =>
      CourierProfileFields.isComplete(_courierProfile);
  bool get hasCourierRegistration =>
      CourierProfileFields.name(_courierProfile).isNotEmpty;
  bool get isCourierApproved =>
      CourierProfileFields.isApproved(_courierProfile);
  bool get canUseCourierAccount => hasCourierProfile && isCourierApproved;
  bool get isDelivery => _userRole == 'delivery';

  String get deliveryCourierName {
    if (_userRole == 'driver') return 'كابتن الغيث';
    final name = _courierProfile?['name']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
    return 'مندوب التوصيل';
  }

  String get courierPhone {
    final phone = _courierProfile?['phone']?.toString().trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return _authPhone ?? _customerPhone ?? '';
  }

  bool get isCourierAvailable {
    final value = _courierProfile?['available'];
    if (value is bool) return value;
    return true;
  }

  double get courierRating =>
      (_courierProfile?['rating'] as num?)?.toDouble() ?? 0.0;

  int get courierRatingCount => (_courierProfile?['ratingCount'] as int?) ?? 0;

  List<ActiveOrder> _courierPoolOrders = [];
  List<ActiveOrder> _courierAssignedOrders = [];

  List<ActiveOrder> get deliveryIncomingOrders =>
      List<ActiveOrder>.unmodifiable(_courierPoolOrders);

  List<ActiveOrder> get deliveryActiveOrders =>
      List<ActiveOrder>.unmodifiable(_courierAssignedOrders.where((order) {
        if (order.statusKey == 'return_pending') return true;
        return const {
          'accepted',
          'picked_up',
          'on_way',
          'delivering',
          'returning',
          'return_arrived',
        }.contains(order.deliveryStatusKey);
      }));

  List<ActiveOrder> get deliveryCompletedOrders =>
      List<ActiveOrder>.unmodifiable(_courierAssignedOrders.where((order) {
        return const {'delivered', 'completed', 'done', 'returned'}
            .contains(order.deliveryStatusKey);
      }));

  List<ActiveOrder> get visibleDeliveryIncomingOrders => deliveryIncomingOrders;
  List<ActiveOrder> get visibleDeliveryActiveOrders => deliveryActiveOrders;
  List<ActiveOrder> get visibleDeliveryCompletedOrders =>
      deliveryCompletedOrders;

  /// هل لدى المندوب توصيل نشط يمنع قبول طلب جديد؟
  bool get hasBlockingActiveDelivery => deliveryActiveOrders.isNotEmpty;

  /// يُسمح بقبول طلب/مجموعة جديدة فقط إن لم يوجد توصيل نشط،
  /// أو إن كان النشط من نفس المجموعة (قبول باقي أعضاء المجموعة).
  bool canAcceptNewDelivery({String? groupId}) {
    final active = deliveryActiveOrders;
    if (active.isEmpty) return true;
    final gid = groupId?.trim() ?? '';
    if (gid.isEmpty) return false;
    return active.every((order) => (order.groupId ?? '').trim() == gid);
  }

  static const busyDeliveryMessage =
      'لديك طلب توصيل نشط. أكمله قبل قبول طلب جديد.';

  void _ensureCanAcceptNewDelivery({String? groupId}) {
    if (!canAcceptNewDelivery(groupId: groupId)) {
      throw Exception(busyDeliveryMessage);
    }
  }

  // ── بانرات المندوب (طلب جديد / تعيين / إلغاء) ──────────────────
  List<ActiveOrder>? _bannersPreviousPool;
  List<ActiveOrder>? _bannersPreviousAssigned;
  NotificationHub? _notificationHub;

  void setNotificationHub(NotificationHub hub) => _notificationHub = hub;

  List<RoleBannerData> pollCourierBanners() {
    final hub = _notificationHub;
    final previousPool = _bannersPreviousPool;
    final previousAssigned = _bannersPreviousAssigned;
    _bannersPreviousPool = null;
    _bannersPreviousAssigned = null;
    if (hub == null || previousPool == null || previousAssigned == null) {
      return const [];
    }
    return hub.courierBannersFromDiff(
      previousPool: previousPool,
      pool: _courierPoolOrders,
      previousAssigned: previousAssigned,
      assigned: _courierAssignedOrders,
    );
  }

  void updateSession({String? authPhone, String? customerPhone, String? userRole}) {
    _authPhone = authPhone?.trim();
    _customerPhone = customerPhone?.trim();
    _userRole = userRole?.trim();
  }

  Future<void> refreshCourierOrders() async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null || !SupabaseService.isConfigured) return;
    _bannersPreviousPool = List<ActiveOrder>.from(_courierPoolOrders);
    _bannersPreviousAssigned = List<ActiveOrder>.from(_courierAssignedOrders);
    try {
      final results = await Future.wait([
        SupabaseService.loadDeliveryPool(phone),
        SupabaseService.loadCourierOrders(phone),
      ]);
      _courierPoolOrders = results[0];
      _courierAssignedOrders = results[1];
      notifyListeners();
    } catch (error) {
      debugPrint('COURIER_ORDERS_LOAD_ERROR: $error');
    }
  }

  int _deliveryFeeFromOrder(ActiveOrder order) =>
      resolveOrderDeliveryFee(order);

  int courierDeliveryFeeForOrder(ActiveOrder order) =>
      _deliveryFeeFromOrder(order);

  bool _isDeliveredWithinDays(ActiveOrder order, int days) {
    final deliveredAt = order.deliveredAt;
    if (deliveredAt == null || deliveredAt.trim().isEmpty) return false;
    final parsed = DateTime.tryParse(deliveredAt.trim());
    if (parsed == null) return false;
    final now = DateTime.now();
    if (days <= 1) {
      return DateUtils.isSameDay(parsed.toLocal(), now);
    }
    final diff = now.difference(parsed.toLocal());
    return !diff.isNegative && diff <= Duration(days: days);
  }

  int get courierTotalEarnings => deliveryCompletedOrders.fold<int>(
      0, (sum, order) => sum + _deliveryFeeFromOrder(order));

  int get courierTodayEarnings => deliveryCompletedOrders
      .where((order) => _isDeliveredWithinDays(order, 1))
      .fold<int>(0, (sum, order) => sum + _deliveryFeeFromOrder(order));

  int get courierWeeklyEarnings => deliveryCompletedOrders
      .where((order) => _isDeliveredWithinDays(order, 7))
      .fold<int>(0, (sum, order) => sum + _deliveryFeeFromOrder(order));

  int get courierMonthlyEarnings => deliveryCompletedOrders
      .where((order) => _isDeliveredWithinDays(order, 30))
      .fold<int>(0, (sum, order) => sum + _deliveryFeeFromOrder(order));

  int get courierCompletedCount => deliveryCompletedOrders.length;

  /// Move accepted orders from pool → assigned immediately so the UI
  /// does not wait on a full refresh round-trip.
  void _applyAcceptedLocally(Iterable<String> orderIds) {
    final idSet = orderIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (idSet.isEmpty) return;

    final accepted = <ActiveOrder>[];
    for (final order in _courierPoolOrders) {
      if (!idSet.contains(order.id)) continue;
      accepted.add(
        order.copyWith(
          deliveryStatusKey: 'accepted',
          deliveryStatusAr: 'تم قبول الطلب',
          deliveryStatusEn: 'Accepted',
        ),
      );
    }
    if (accepted.isEmpty) return;

    _courierPoolOrders =
        _courierPoolOrders.where((o) => !idSet.contains(o.id)).toList();
    final existing = _courierAssignedOrders.map((o) => o.id).toSet();
    _courierAssignedOrders = [
      ...accepted.where((o) => !existing.contains(o.id)),
      ..._courierAssignedOrders,
    ];
    notifyListeners();
  }

  Future<void> acceptDeliveryOrder(String orderId) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;

    ActiveOrder? target;
    for (final o in _courierPoolOrders) {
      if (o.id == orderId) {
        target = o;
        break;
      }
    }
    if (target != null && target.groupId != null) {
      await acceptDeliveryGroup(target.groupId!);
      return;
    }

    _ensureCanAcceptNewDelivery(groupId: target?.groupId);

    try {
      await SupabaseService.acceptDeliveryOrder(
        phone,
        orderId,
        courierName: deliveryCourierName,
      );
      _applyAcceptedLocally([orderId]);
      unawaited(refreshCourierOrders());
    } catch (error) {
      debugPrint('ACCEPT_DELIVERY_ERROR: $error');
      await refreshCourierOrders();
      rethrow;
    }
  }

  Future<void> acceptDeliveryGroup(String groupId) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;
    final related =
        _courierPoolOrders.where((o) => o.groupId == groupId).toList();
    if (related.isEmpty) return;

    _ensureCanAcceptNewDelivery(groupId: groupId);

    try {
      await Future.wait(
        related.map(
          (order) => SupabaseService.acceptDeliveryOrder(
            phone,
            order.id,
            courierName: deliveryCourierName,
          ),
        ),
      );
      _applyAcceptedLocally(related.map((o) => o.id));
      unawaited(refreshCourierOrders());
    } catch (error) {
      debugPrint('ACCEPT_GROUP_ERROR: $error');
      await refreshCourierOrders();
      rethrow;
    }
  }

  Future<void> rejectDeliveryOrder(String orderId) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;

    ActiveOrder? target;
    for (final o in _courierPoolOrders) {
      if (o.id == orderId) {
        target = o;
        break;
      }
    }
    if (target != null && target.groupId != null) {
      await rejectDeliveryGroup(target.groupId!);
      return;
    }

    try {
      await SupabaseService.rejectDeliveryOrder(phone, orderId);
      _courierPoolOrders.removeWhere((order) => order.id == orderId);
      notifyListeners();
      await refreshCourierOrders();
    } catch (error) {
      debugPrint('REJECT_DELIVERY_ERROR: $error');
    }
  }

  Future<void> rejectDeliveryGroup(String groupId) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;
    final related =
        _courierPoolOrders.where((o) => o.groupId == groupId).toList();
    if (related.isEmpty) return;
    try {
      for (final order in related) {
        await SupabaseService.rejectDeliveryOrder(phone, order.id);
      }
      _courierPoolOrders.removeWhere((o) => o.groupId == groupId);
      notifyListeners();
      await refreshCourierOrders();
    } catch (error) {
      debugPrint('REJECT_GROUP_ERROR: $error');
    }
  }

  Future<void> cancelAssignedDelivery(String orderId, {required String reason}) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;

    ActiveOrder? target;
    for (final o in _courierAssignedOrders) {
      if (o.id == orderId) {
        target = o;
        break;
      }
    }
    if (target != null && target.groupId != null) {
      await cancelAssignedDeliveryGroup(target.groupId!, reason: reason);
      return;
    }

    await SupabaseService.cancelAssignedDeliveryOrder(phone, orderId, reason: reason);
    _courierAssignedOrders.removeWhere((order) => order.id == orderId);
    notifyListeners();
    await refreshCourierOrders();
  }

  Future<void> cancelAssignedDeliveryGroup(String groupId, {required String reason}) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;
    final related =
        _courierAssignedOrders.where((o) => o.groupId == groupId).toList();
    if (related.isEmpty) return;
    for (final order in related) {
      await SupabaseService.cancelAssignedDeliveryOrder(phone, order.id, reason: reason);
    }
    _courierAssignedOrders.removeWhere((o) => o.groupId == groupId);
    notifyListeners();
    await refreshCourierOrders();
  }

  Future<void> _updateCourierDeliveryStatus(
    String orderId,
    String deliveryStatusKey,
    String deliveryStatusAr,
    String deliveryStatusEn,
  ) async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;
    try {
      await SupabaseService.updateDeliveryOrderStatus(
        phone,
        orderId,
        deliveryStatusKey: deliveryStatusKey,
        deliveryStatusAr: deliveryStatusAr,
        deliveryStatusEn: deliveryStatusEn,
      );
      await refreshCourierOrders();
    } catch (error) {
      debugPrint('UPDATE_DELIVERY_STATUS_ERROR: $error');
    }
  }

  Future<void> markDeliveryPickedUp(String orderId) async =>
      _updateCourierDeliveryStatus(
        orderId,
        'picked_up',
        'تم استلام الطلب من المتجر',
        'Order picked up from store',
      );

  Future<void> markDeliveryOnTheWay(String orderId) async {
    ActiveOrder? target;
    for (final o in _courierAssignedOrders) {
      if (o.id == orderId) {
        target = o;
        break;
      }
    }
    if (target != null && target.groupId != null) {
      final related = _courierAssignedOrders
          .where((o) => o.groupId == target!.groupId)
          .toList();
      for (final order in related) {
        await _updateCourierDeliveryStatus(
          order.id,
          'on_way',
          'في الطريق للزبون',
          'On the way to customer',
        );
      }
      return;
    }
    await _updateCourierDeliveryStatus(
      orderId,
      'on_way',
      'في الطريق للزبون',
      'On the way to customer',
    );
  }

  Future<void> markDeliveryCompleted(String orderId) async {
    ActiveOrder? target;
    for (final o in _courierAssignedOrders) {
      if (o.id == orderId) {
        target = o;
        break;
      }
    }
    if (target != null && target.groupId != null) {
      final related = _courierAssignedOrders
          .where((o) => o.groupId == target!.groupId)
          .toList();
      for (final order in related) {
        await _updateCourierDeliveryStatus(
          order.id,
          'delivered',
          'تم التسليم — دفع نقداً',
          'Delivered — cash collected',
        );
      }
      return;
    }
    await _updateCourierDeliveryStatus(
      orderId,
      'delivered',
      'تم التسليم — دفع نقداً',
      'Delivered — cash collected',
    );
  }

  // ── Cross-domain setters ──────────────────────────────────────
  void updateAuthPhone(String? phone) => _authPhone = phone;
  void updateCustomerPhone(String? phone) => _customerPhone = phone;
  void updateUserRole(String? role) => _userRole = role;

  /// تحميل ملف المندوب من بيانات السيرفر (دون حفظ)
  void loadProfileFromRemoteState(Map<String, dynamic>? state) {
    if (state == null) return;
    final cp = state['courierProfile'];
    if (cp is Map) {
      _courierProfile = Map<String, dynamic>.from(cp);
    }
  }

  // ── Methods ────────────────────────────────────────────────────
  Future<void> setCourierProfile(Map<String, dynamic> profile) async {
    final wasApproved =
        CourierProfileFields.isApproved(_courierProfile);
    final next = Map<String, dynamic>.from(profile);
    next.remove('isApproved');
    next.remove('approvalStatus');
    next.remove('rejectionReasonKey');
    next.remove('rejectionMessageAr');
    next.remove('rejectedAt');
    _courierProfile = {
      ...?_courierProfile,
      ...next,
      'isApproved': wasApproved,
    };
    if (!wasApproved) {
      _courierProfile!['approvalStatus'] = 'pending';
      _courierProfile!.remove('rejectionReasonKey');
      _courierProfile!.remove('rejectionMessageAr');
      _courierProfile!.remove('rejectedAt');
    }
    final phone =
        _trimmedOrNull(_authPhone) ?? _trimmedOrNull(_customerPhone);
    if (phone != null) {
      await SupabaseService.saveCourierProfile(phone, _courierProfile ?? {});
    }
    await _persistLocalBackup();
    notifyListeners();
  }

  Future<void> setCourierAvailability(bool available) async {
    await setCourierProfile({'available': available});
  }

  Future<void> reportLiveLocation(double lat, double lng) async {
    final phone = courierPhone.trim();
    if (phone.isEmpty) return;
    try {
      await DatabaseRepository.instance.updateCourierLiveLocation(phone, lat, lng);
    } catch (error) {
      debugPrint('COURIER_LOCATION_ERROR: $error');
    }
  }

  void notifyCourierApprovalTransition({
    required bool wasApproved,
    required bool wasRejected,
    required String previousRejectionMessage,
  }) {
    _notifyCourierApprovalTransition(
      wasApproved: wasApproved,
      wasRejected: wasRejected,
      previousRejectionMessage: previousRejectionMessage,
    );
  }

  void _notifyCourierApprovalTransition({
    required bool wasApproved,
    required bool wasRejected,
    required String previousRejectionMessage,
  }) {
    if (!hasCourierProfile) return;

    final nowApproved = isCourierApproved;
    final nowRejected =
        CourierProfileFields.isRejected(_courierProfile);
    final rejectionMessage =
        CourierProfileFields.rejectionMessage(_courierProfile);

    if (nowApproved && !wasApproved) {
      notifyListeners();
      return;
    }

    if (nowRejected &&
        (!wasRejected ||
            rejectionMessage != previousRejectionMessage)) {
      notifyListeners();
    }
  }

  Future<void> refreshCourierApprovalIfNeeded() async {
    if (!hasCourierProfile || isCourierApproved) {
      return;
    }
    if (_onRefreshAccountFromCloud != null) {
      await _onRefreshAccountFromCloud!();
    }
  }

  Future<void> handleCourierStatusPush() async {
    // لا نربط التحديث بالدور الحالي: أي حساب مسجّل مندوب يستقبل تحديثات التوصيل.
    if (canUseCourierAccount || hasCourierRegistration) {
      if (_onRefreshAccountFromCloud != null) await _onRefreshAccountFromCloud!();
      await refreshCourierOrders();
    }
    if (_userRole == 'merchant' && _onRefreshAccountFromCloud != null) {
      await _onRefreshAccountFromCloud!();
    }
  }

  // ── Callbacks (set by AppProvider) ────────────────────────────
  Future<void> Function()? _onRefreshAccountFromCloud;
  Future<void> Function()? _onRefreshDriverProfile;

  void setOnRefreshAccountFromCloud(Future<void> Function() cb) =>
      _onRefreshAccountFromCloud = cb;

  void setOnRefreshDriverProfile(Future<void> Function() cb) =>
      _onRefreshDriverProfile = cb;

  Future<void> _persistLocalBackup() async {}

  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
