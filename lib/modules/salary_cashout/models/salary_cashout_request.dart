class SalaryCashoutRequest {
  final String id;
  final String customerPhone;
  final String fullName;
  final int amountIqd;
  final double customerLat;
  final double customerLng;
  final String landmark;
  final String statusKey;
  final String outletPhone;
  final String courierPhone;
  final String? createdAt;
  final String? completedAt;

  const SalaryCashoutRequest({
    required this.id,
    required this.customerPhone,
    required this.fullName,
    required this.amountIqd,
    required this.customerLat,
    required this.customerLng,
    this.landmark = '',
    required this.statusKey,
    this.outletPhone = '',
    this.courierPhone = '',
    this.createdAt,
    this.completedAt,
  });

  factory SalaryCashoutRequest.fromMap(Map<String, dynamic> map) {
    return SalaryCashoutRequest(
      id: map['id']?.toString() ?? '',
      customerPhone: map['customerPhone']?.toString() ?? '',
      fullName: map['fullName']?.toString() ?? '',
      amountIqd: (map['amountIqd'] as num?)?.toInt() ?? 0,
      customerLat: (map['customerLat'] as num?)?.toDouble() ?? 0,
      customerLng: (map['customerLng'] as num?)?.toDouble() ?? 0,
      landmark: map['landmark']?.toString() ?? '',
      statusKey: map['statusKey']?.toString() ?? 'pending_outlet',
      outletPhone: map['outletPhone']?.toString() ?? '',
      courierPhone: map['courierPhone']?.toString() ?? '',
      createdAt: map['createdAt']?.toString(),
      completedAt: map['completedAt']?.toString(),
    );
  }

  String get statusLabelAr {
    switch (statusKey) {
      case 'pending_outlet':
        return 'بانتظار موافقة المنفذ';
      case 'rejected_outlet':
        return 'مرفوض من المنفذ';
      case 'accepted_outlet':
        return 'مقبول — بانتظار المندوب';
      case 'assigned_courier':
        return 'تم تعيين مندوب';
      case 'on_way':
        return 'المندوب في الطريق';
      case 'completed':
        return 'مكتمل';
      case 'cancelled':
        return 'ملغي';
      default:
        return statusKey;
    }
  }
}
