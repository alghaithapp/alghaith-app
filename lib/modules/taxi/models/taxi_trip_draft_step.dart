/// خطوات مسودة طلب التكسي — تُشتق من الحالة أو تُحدَّث صراحة عند الانتقالات الحرجة.
enum TaxiTripDraftStep {
  /// لا بيانات رحلة.
  idle,

  /// تحرير الانطلاق / الوصول / التوقفات.
  editingLocations,

  /// كلا النقطتين محددتان — مراجعة المسار والسعر قبل اختيار المركبة.
  reviewingRoute,

  /// اختيار نوع المركبة والتأكيد.
  selectingVehicle,
}

extension TaxiTripDraftStepLabels on TaxiTripDraftStep {
  String get labelAr {
    switch (this) {
      case TaxiTripDraftStep.idle:
        return 'بداية';
      case TaxiTripDraftStep.editingLocations:
        return 'تحديد المواقع';
      case TaxiTripDraftStep.reviewingRoute:
        return 'مراجعة الرحلة';
      case TaxiTripDraftStep.selectingVehicle:
        return 'اختيار المركبة';
    }
  }
}
