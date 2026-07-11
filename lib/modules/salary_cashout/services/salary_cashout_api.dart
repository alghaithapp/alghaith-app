import '../../../core/network/api_client.dart';
import '../models/salary_cashout_request.dart';

class SalaryCashoutApi {
  SalaryCashoutApi._();

  static const _base = '/db/salary-cashout';

  static Future<SalaryCashoutRequest> createRequest({
    required SalaryCashoutServiceKind serviceKind,
    required String fullName,
    required int amountIqd,
    required double customerLat,
    required double customerLng,
    String landmark = '',
    String addressText = '',
    String contactPhone = '',
  }) async {
    final raw = await ApiClient.instance.post('$_base/requests', body: {
      'requestType': serviceKind.apiValue,
      'fullName': fullName,
      'amountIqd': amountIqd,
      'customerLat': customerLat,
      'customerLng': customerLng,
      'landmark': landmark,
      'addressText': addressText,
      'contactPhone': contactPhone,
    });
    final map = Map<String, dynamic>.from(raw as Map);
    return SalaryCashoutRequest.fromMap(
      Map<String, dynamic>.from(map['request'] as Map),
    );
  }

  static Future<List<SalaryCashoutRequest>> myRequests({
    SalaryCashoutServiceKind? serviceKind,
  }) async {
    final raw = await ApiClient.instance.get('$_base/my-requests');
    final rows = _parseList(raw);
    if (serviceKind == null) return rows;
    return rows.where((e) => e.serviceKind == serviceKind).toList();
  }

  static Future<void> cancelRequest(String id) async {
    await ApiClient.instance.post('$_base/requests/$id/cancel');
  }

  static Future<List<SalaryCashoutRequest>> outletPending() async {
    final raw = await ApiClient.instance.get('$_base/outlet/pending');
    return _parseList(raw);
  }

  static Future<List<SalaryCashoutRequest>> outletActive() async {
    final raw = await ApiClient.instance.get('$_base/outlet/active');
    return _parseList(raw);
  }

  static Future<SalaryCashoutRequest> outletAccept(String id) async {
    final raw =
        await ApiClient.instance.post('$_base/outlet/requests/$id/accept');
    return _parseOne(raw);
  }

  static Future<SalaryCashoutRequest> outletReject(String id) async {
    final raw =
        await ApiClient.instance.post('$_base/outlet/requests/$id/reject');
    return _parseOne(raw);
  }

  static Future<List<SalaryCashoutRequest>> courierPool() async {
    final raw = await ApiClient.instance.get('$_base/courier/pool');
    return _parseList(raw);
  }

  static Future<List<SalaryCashoutRequest>> courierAssigned() async {
    final raw = await ApiClient.instance.get('$_base/courier/assigned');
    return _parseList(raw);
  }

  static Future<SalaryCashoutRequest> courierAccept(String id) async {
    final raw =
        await ApiClient.instance.post('$_base/courier/requests/$id/accept');
    return _parseOne(raw);
  }

  static Future<SalaryCashoutRequest> courierSetStatus(
    String id,
    String statusKey,
  ) async {
    final raw = await ApiClient.instance.post(
      '$_base/courier/requests/$id/status',
      body: {'statusKey': statusKey},
    );
    return _parseOne(raw);
  }

  static List<SalaryCashoutRequest> _parseList(dynamic raw) {
    final map = Map<String, dynamic>.from(raw as Map);
    final list = map['requests'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => SalaryCashoutRequest.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  static SalaryCashoutRequest _parseOne(dynamic raw) {
    final map = Map<String, dynamic>.from(raw as Map);
    return SalaryCashoutRequest.fromMap(
      Map<String, dynamic>.from(map['request'] as Map),
    );
  }
}
