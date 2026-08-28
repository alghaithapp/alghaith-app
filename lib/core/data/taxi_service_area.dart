/// منطقة خدمة طلب التكسي.
class TaxiServiceArea {
  final String id;
  final String nameAr;
  final String governorateNameAr;
  final double centerLat;
  final double centerLng;

  const TaxiServiceArea({
    required this.id,
    required this.nameAr,
    required this.governorateNameAr,
    required this.centerLat,
    required this.centerLng,
  });
}
