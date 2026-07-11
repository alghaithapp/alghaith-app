enum SalaryCashoutServiceKind {
  salaryCashout,
  cardTopup,
}

extension SalaryCashoutServiceKindX on SalaryCashoutServiceKind {
  String get apiValue => switch (this) {
        SalaryCashoutServiceKind.salaryCashout => 'salary_cashout',
        SalaryCashoutServiceKind.cardTopup => 'card_topup',
      };

  String get titleAr => switch (this) {
        SalaryCashoutServiceKind.salaryCashout => 'صرف مستحقات رواتب',
        SalaryCashoutServiceKind.cardTopup => 'شحن بطاقات',
      };

  static SalaryCashoutServiceKind fromApi(String? raw) {
    switch ((raw ?? '').trim()) {
      case 'card_topup':
        return SalaryCashoutServiceKind.cardTopup;
      default:
        return SalaryCashoutServiceKind.salaryCashout;
    }
  }
}

class SalaryCashoutRequest {
  final String id;
  final String requestType;
  final String customerPhone;
  final String contactPhone;
  final String fullName;
  final int amountIqd;
  final double customerLat;
  final double customerLng;
  final String addressText;
  final String landmark;
  final String statusKey;
  final String outletPhone;
  final String courierPhone;
  final String? createdAt;
  final String? completedAt;

  const SalaryCashoutRequest({
    required this.id,
    this.requestType = 'salary_cashout',
    required this.customerPhone,
    this.contactPhone = '',
    required this.fullName,
    required this.amountIqd,
    required this.customerLat,
    required this.customerLng,
    this.addressText = '',
    this.landmark = '',
    required this.statusKey,
    this.outletPhone = '',
    this.courierPhone = '',
    this.createdAt,
    this.completedAt,
  });

  SalaryCashoutServiceKind get serviceKind =>
      SalaryCashoutServiceKindX.fromApi(requestType);

  String get displayPhone {
    final contact = contactPhone.trim();
    if (contact.isNotEmpty) return contact;
    return customerPhone.trim();
  }

  factory SalaryCashoutRequest.fromMap(Map<String, dynamic> map) {
    return SalaryCashoutRequest(
      id: map['id']?.toString() ?? '',
      requestType: map['requestType']?.toString() ??
          map['request_type']?.toString() ??
          'salary_cashout',
      customerPhone: map['customerPhone']?.toString() ?? '',
      contactPhone: map['contactPhone']?.toString() ??
          map['contact_phone']?.toString() ??
          '',
      fullName: map['fullName']?.toString() ?? '',
      amountIqd: (map['amountIqd'] as num?)?.toInt() ?? 0,
      customerLat: (map['customerLat'] as num?)?.toDouble() ?? 0,
      customerLng: (map['customerLng'] as num?)?.toDouble() ?? 0,
      addressText: map['addressText']?.toString() ??
          map['address_text']?.toString() ??
          '',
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
