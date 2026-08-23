import 'package:latlong2/latlong.dart';

import '../services/taxi_places_service.dart';

/// أماكن معروفة في خدمة التكسي — تظهر في بحث الانطلاق/الوصول
/// بجانب الأماكن المحفوظة، ليختارها الزبون بضغطة واحدة.
/// (أغلبها في الصويرة، واسط — إحداثياتها من روابط خرائط Google الرسمية).
const List<TaxiPlaceSuggestion> taxiKnownPlaces = [
  TaxiPlaceSuggestion(
    displayName: 'محلات ابو نور',
    subtitle: 'الصويرة',
    latLng: LatLng(32.931938, 45.781234),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'اسواق العائله',
    subtitle: 'الصويرة',
    latLng: LatLng(32.931938, 45.781234),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'عبير',
    subtitle: 'الصويرة',
    latLng: LatLng(32.931660, 45.781700),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مكتب اتصالاتنا',
    subtitle: 'الصويرة',
    latLng: LatLng(32.931240, 45.782300),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'Venom Gym',
    subtitle: 'الصويرة',
    latLng: LatLng(32.930000, 45.782000),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'محمد لبيع الحاسبات',
    subtitle: 'الصويرة — شارع الزيتون',
    latLng: LatLng(32.931900, 45.781230),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'كوفي وسام نايف',
    subtitle: 'الصويرة',
    latLng: LatLng(32.931210, 45.782360),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'محمد سالم المبارك',
    subtitle: 'الصويرة',
    latLng: LatLng(32.931310, 45.782080),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'كباب محمد عمار',
    subtitle: 'الصويرة',
    latLng: LatLng(32.931210, 45.782610),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'نجارة الكرار',
    subtitle: 'الصويرة',
    latLng: LatLng(32.930860, 45.782020),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'كوزمتك البهاء',
    subtitle: 'الصويرة',
    latLng: LatLng(32.930110, 45.782550),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مكتب عادل للحاسبات',
    subtitle: 'الصويرة',
    latLng: LatLng(32.930110, 45.782550),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'عطية البقال',
    subtitle: 'الصويرة',
    latLng: LatLng(32.930290, 45.782640),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مكتبة عبدالله',
    subtitle: 'الصويرة — تجارة القرطاسية',
    latLng: LatLng(32.931200, 45.782300),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'كوافير نهاد',
    subtitle: 'الصويرة — شارع المركز',
    latLng: LatLng(32.928860, 45.784110),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مركز A.M للموبايل',
    subtitle: 'الصويرة',
    latLng: LatLng(32.928860, 45.784110),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مقهى السعدي',
    subtitle: 'الصويرة',
    latLng: LatLng(32.928860, 45.783950),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'دادو بيتزا',
    subtitle: 'الصويرة',
    latLng: LatLng(32.928990, 45.783920),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مرطبات حمودي حاتم',
    subtitle: 'الصويرة',
    latLng: LatLng(32.929460, 45.784080),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مركز خدمات اسياسيل',
    subtitle: 'الصويرة',
    latLng: LatLng(32.929410, 45.783890),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'عمر الجحيشي للصيانة',
    subtitle: 'الصويرة',
    latLng: LatLng(32.929090, 45.784200),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'دار احمد ابو دبس',
    subtitle: 'الصويرة',
    latLng: LatLng(32.927890, 45.787300),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'جامع سيد بهيه',
    subtitle: 'الصويرة',
    latLng: LatLng(32.927260, 45.787360),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'عطارية السيد علي عبد المطلب',
    subtitle: 'الصويرة',
    latLng: LatLng(32.926040, 45.787670),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'فلكة الشهيد ابو مهدي المهندس',
    subtitle: 'الصويرة',
    latLng: LatLng(32.919540, 45.765270),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'جامع الإمام علي',
    subtitle: 'الصويرة',
    latLng: LatLng(32.918740, 45.766390),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'معرض الاصيل المركزي (محمد الدوغاني)',
    subtitle: 'الصويرة',
    latLng: LatLng(32.917390, 45.765800),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مكتب طريق الحسين للمواد الإنشائية',
    subtitle: 'الصويرة',
    latLng: LatLng(32.911760, 45.761200),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'المسكين',
    subtitle: 'الصويرة',
    latLng: LatLng(32.907060, 45.755940),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'كوفي شوب ازهار الحياة',
    subtitle: 'الصويرة',
    latLng: LatLng(32.781210, 45.608640),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مطعم حماده السياحي 2',
    subtitle: 'الصويرة',
    latLng: LatLng(32.740690, 45.612940),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'مطعم حماده الفرع الثاني',
    subtitle: 'الصويرة',
    latLng: LatLng(32.747960, 45.614920),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'ملعب الفرات للخماسي',
    subtitle: 'الصويرة',
    latLng: LatLng(32.725690, 45.611020),
    source: 'extra',
  ),
  TaxiPlaceSuggestion(
    displayName: 'حي السلام',
    subtitle: 'الصويرة',
    latLng: LatLng(32.930000, 45.782500),
    source: 'extra',
  ),
];
