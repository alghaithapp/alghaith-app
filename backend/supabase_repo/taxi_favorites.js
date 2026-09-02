const { v4: uuidv4 } = require('uuid');
const { resolvePhoneKey, nowIso } = require('./common');
const { getUserState, saveUserState } = require('./users');

const MAX_PLACES = 10;

/**
 * أماكن عامة (معالم الصويرة) تُدمج مع أماكن الزبون المحفوظة —
 * تظهر دائماً لكل الزبائن في خدمة التاكسي.
 */
const DEFAULT_PLACES = [
  {
    id: 'default_alt_sohaira_bridge',
    label: 'مجسر الصويرة',
    address: 'مجسر الصويرة — الصويرة، واسط',
    lat: 33.0142497,
    lng: 44.8170489,
    sortOrder: 0,
  },
  {
    id: 'default_abu_ghazwan',
    label: 'معرض ابو غزوان',
    address: 'معرض ابو غزوان للجرارات الزراعية — الصويرة، واسط',
    lat: 33.0073955,
    lng: 44.8264198,
    sortOrder: 1,
  },
  {
    id: 'default_kadhim_alshmari',
    label: 'كاظم الشمري',
    address: 'كاظم الشمري — الصويرة، واسط',
    lat: 33.0137489,
    lng: 44.8438649,
    sortOrder: 2,
  },
  {
    id: 'default_ceramic_alrahman',
    label: 'مجمع سيراميك الرحمن',
    address: 'مجمع سيراميك الرحمن — الصويرة، واسط',
    lat: 33.0039763,
    lng: 44.8312261,
    sortOrder: 3,
  },
  {
    id: 'default_shams_aldeen_school',
    label: 'متوسطة شمس الدين للبنين',
    address: 'متوسطة شمس الدين للبنين — الصويرة، واسط',
    lat: 33.0012386,
    lng: 44.8461133,
    sortOrder: 4,
  },
  {
    id: 'default_hafriya_rest',
    label: 'مطعم الحفرية السياحي',
    address: 'مطعم الحفرية السياحي — الحفرية، الصويرة، واسط',
    lat: 32.9915924,
    lng: 44.8436386,
    sortOrder: 5,
  },
  {
    id: 'default_saleem_comms',
    label: 'شركة سليم للاتصالات',
    address: 'شركة سليم للاتصالات وبطاقة كي كارد — الصويرة، واسط',
    lat: 32.9878184,
    lng: 44.8410994,
    sortOrder: 6,
  },
  {
    id: 'default_barakat_rest',
    label: 'أستراحة بركات تاج الدين',
    address: 'أستراحة بركات تاج الدين (ع) — الحفرية، واسط',
    lat: 32.9836556,
    lng: 44.8463691,
    sortOrder: 7,
  },,
  {
    id: 'd_مسجد_الإمام_الحسن_ع',
    label: 'مسجد الإمام الحسن (ع)',
    address: 'مسجد الإمام الحسن (ع) — الصويرة، واسط',
    lat: 32.968937,
    lng: 44.982937,
    sortOrder: 8,
  },
  {
    id: 'd_القطنية_واسط',
    label: 'القطنية / واسط',
    address: 'القطنية — واسط محافظة',
    lat: 32.9166669,
    lng: 44.95,
    sortOrder: 9,
  },
  {
    id: 'd_سيد_محمد_أبو_حية',
    label: 'سيد محمد أبو حية',
    address: 'سيد محمد أبو حية — العزيزية، واسط',
    lat: 32.884937,
    lng: 44.982187,
    sortOrder: 10,
  },
  {
    id: 'd_منطقة_صيد_السمك_العزيزية',
    label: 'منطقة صيد السمك العزيزية',
    address: 'منطقة صيد السمك — العزيزية، واسط',
    lat: 32.871062,
    lng: 44.972812,
    sortOrder: 11,
  },
  {
    id: 'd_منطقة_عبدالله_وصراط',
    label: 'منطقة عبدالله وصراط',
    address: 'منطقة عبدالله وصراط — الصويرة، واسط',
    lat: 32.855562,
    lng: 44.973422,
    sortOrder: 12,
  },
  {
    id: 'd_بيت_جمعة',
    label: 'بيت جمعة',
    address: 'بيت جمعة — الصويرة، واسط',
    lat: 32.860213,
    lng: 44.961328,
    sortOrder: 13,
  },
  {
    id: 'd_قرية_ذهب',
    label: 'قرية ذهب',
    address: 'قرية ذهب — واسط',
    lat: 32.841114,
    lng: 44.946772,
    sortOrder: 14,
  },
  {
    id: 'd_اسواق_جملة_بركات_ام_البنين',
    label: 'اسواق جملة بركات ام البنين',
    address: 'اسواق جملة بركات ام البنين — العزيزية، واسط',
    lat: 32.814437,
    lng: 45.053203,
    sortOrder: 15,
  },
  {
    id: 'd_حمودي_بلادي',
    label: 'حمودي بلادي',
    address: 'حمودي بلادي — الزبيدية، واسط',
    lat: 32.805687,
    lng: 45.074672,
    sortOrder: 16,
  },
  {
    id: 'd_دار_الشيخ_علي_عزيز_حسن_نايف',
    label: 'دار الشيخ علي عزيز حسن نايف',
    address: 'دار الشيخ علي عزيز حسن نايف — واسط',
    lat: 32.818812,
    lng: 45.109687,
    sortOrder: 17,
  },
  {
    id: 'd_نزهان_ابو_معتز',
    label: 'نزهان ابو معتز',
    address: 'نزهان ابو معتز — واسط',
    lat: 32.809312,
    lng: 45.151188,
    sortOrder: 18,
  },
  {
    id: 'd_الشركة_الحديثة_للدواجن',
    label: 'الشركة الحديثة للدواجن',
    address: 'الشركة الحديثة للدواجن المحدودة — واسط',
    lat: 32.823287,
    lng: 45.151234,
    sortOrder: 19,
  },
  {
    id: 'd_محطة_وقود_الليث_الابيض',
    label: 'محطة وقود الليث الابيض',
    address: 'محطة وقود الليث الابيض — واسط',
    lat: 32.819312,
    lng: 45.143984,
    sortOrder: 20,
  },
  {
    id: 'd_محطة_وقود_السبطين',
    label: 'محطة وقود السبطين',
    address: 'محطة وقود السبطين — واسط',
    lat: 32.796562,
    lng: 45.164828,
    sortOrder: 21,
  },
  {
    id: 'd_تنزيلات_ابو_عبدالله',
    label: 'تنزيلات ابو عبدالله',
    address: 'تنزيلات ابو عبدالله — الصويرة، واسط',
    lat: 32.925363,
    lng: 44.787516,
    sortOrder: 22,
  },
  {
    id: 'd_عطور_المميز_ابو_رضا',
    label: 'عطور المميز ابو رضا',
    address: 'عطور المميز ابو رضا — الصويرة، واسط',
    lat: 32.925238,
    lng: 44.787234,
    sortOrder: 23,
  },
  {
    id: 'd_جوتن_الصويره',
    label: 'جوتن الصويره',
    address: 'جوتن الصويره — شارع الحلة، الصويرة',
    lat: 32.924196,
    lng: 44.783523,
    sortOrder: 24,
  },
  {
    id: 'd_حي_العروبة_شارع_ام_وليد',
    label: 'حي العروبة شارع ام وليد',
    address: 'حي العروبة — شارع ام وليد، الصويرة',
    lat: 32.927563,
    lng: 44.782141,
    sortOrder: 25,
  },
  {
    id: 'd_الحياة_الخضراء',
    label: 'الحياة الخضراء',
    address: 'الحياة الخضراء — الصويرة، واسط',
    lat: 32.927988,
    lng: 44.782578,
    sortOrder: 26,
  },
  {
    id: 'd_مكتبة_الجواهري',
    label: 'مكتبة الجواهري',
    address: 'مكتبة الجواهري — الصويرة، واسط',
    lat: 32.927813,
    lng: 44.783422,
    sortOrder: 27,
  },
  {
    id: 'd_ابو_فراس_الشمري',
    label: 'ابو فراس الشمري',
    address: 'ابو فراس الشمري — الصويرة، واسط',
    lat: 32.927813,
    lng: 44.783203,
    sortOrder: 28,
  },
  {
    id: 'd_حسين_اغسطس',
    label: 'حسين اغسطس',
    address: 'حسين اغسطس — الصويرة، واسط',
    lat: 32.926663,
    lng: 44.782422,
    sortOrder: 29,
  },
  {
    id: 'd_متوسطة_فاطمة_بنت_أسد',
    label: 'متوسطة فاطمة بنت أسد',
    address: 'متوسطة فاطمة بنت أسد للبنات — الصويرة',
    lat: 32.927463,
    lng: 44.778797,
    sortOrder: 30,
  },
  {
    id: 'd_صالون_غزل_البنات',
    label: 'صالون غزل البنات',
    address: 'صالون غزل البنات — الصويرة، واسط',
    lat: 32.933262,
    lng: 44.774047,
    sortOrder: 31,
  },
  {
    id: 'd_اسواق_سرمد_محمد',
    label: 'اسواق سرمد محمد',
    address: 'اسواق سرمد محمد — الصويرة، واسط',
    lat: 32.936363,
    lng: 44.773109,
    sortOrder: 32,
  },
  {
    id: 'd_سونار_النجوم',
    label: 'سونار النجوم',
    address: 'سونار النجوم — الصويرة، واسط',
    lat: 32.937488,
    lng: 44.773422,
    sortOrder: 33,
  },
  {
    id: 'd_مقبرة_ألسيد_أحمد',
    label: 'مقبرة ألسيد أحمد',
    address: 'مقبرة السيد أحمد — الصويرة، واسط',
    lat: 32.945613,
    lng: 44.743547,
    sortOrder: 34,
  },
  {
    id: 'd_مدرسه_السراج_المنير',
    label: 'مدرسه السراج المنير',
    address: 'مدرسة السراج المنير — الصويرة، واسط',
    lat: 32.944563,
    lng: 44.742312,
    sortOrder: 35,
  },
  {
    id: 'd_جويميسه_الغربيه',
    label: 'جويميسه الغربيه',
    address: 'جويميسه الغربية — الصويرة، واسط',
    lat: 32.952384,
    lng: 44.744539,
    sortOrder: 36,
  },
  {
    id: 'd_الشيخ_امجد_ذهيب_الجحيشي',
    label: 'الشيخ امجد ذهيب الجحيشي',
    address: 'الشيخ امجد ذهيب الجحيشي — الصويرة',
    lat: 32.954263,
    lng: 44.738141,
    sortOrder: 37,
  },
  {
    id: 'd_اسواق_ابو_نجاح_الجحيشي',
    label: 'اسواق ابو نجاح الجحيشي',
    address: 'اسواق ابو نجاح الجحيشي — الصويرة',
    lat: 32.954488,
    lng: 44.736953,
    sortOrder: 38,
  },
  {
    id: 'd_مركز_هنداس_الثقافي',
    label: 'مركز هنداس الثقافي',
    address: 'مركز هنداس الثقافي — الصويرة، واسط',
    lat: 32.961313,
    lng: 44.728188,
    sortOrder: 39,
  },
  {
    id: 'd_مدرسة_دير_ياسين_الابتدائية',
    label: 'مدرسة دير ياسين الابتدائية',
    address: 'مدرسة دير ياسين الابتدائية المختلطة — الصويرة',
    lat: 32.995188,
    lng: 44.734312,
    sortOrder: 40,
  },
  {
    id: 'd_صيدلية_اغصان_الزيتون',
    label: 'صيدلية اغصان الزيتون',
    address: 'صيدلية اغصان الزيتون — الصويرة، واسط',
    lat: 32.986038,
    lng: 44.730359,
    sortOrder: 41,
  },
  {
    id: 'd_جامع_الصادق_الأمين',
    label: 'جامع الصادق الأمين',
    address: 'جامع الصادق الأمين — الصويرة، واسط',
    lat: 32.978166,
    lng: 44.713996,
    sortOrder: 42,
  },
  {
    id: 'd_محطة_وقود_السلامة_المشيدة',
    label: 'محطة وقود السلامة المشيدة',
    address: 'محطة وقود السلامة المشيدة — طريق بغداد-واسط',
    lat: 33.085693,
    lng: 44.737126,
    sortOrder: 43,
  },
  {
    id: 'd_مزرعة_حسن_دويحه',
    label: 'مزرعة حسن دويحه',
    address: 'مزرعة حسن دويحه — العزيزية، واسط',
    lat: 32.866312,
    lng: 45.113312,
    sortOrder: 44,
  },
  {
    id: 'd_محل_حسين_مالك_للزيوت',
    label: 'محل حسين مالك للزيوت',
    address: 'محل حسين مالك لتبديل الزيوت — العزيزية',
    lat: 32.877579,
    lng: 45.041688,
    sortOrder: 45,
  },
  {
    id: 'd_صيدلية_الكرم',
    label: 'صيدلية الكرم',
    address: 'صيدلية الكرم — العزيزية، واسط',
    lat: 32.870837,
    lng: 45.044859,
    sortOrder: 46,
  },
  {
    id: 'd_حقول_دواجن_حسين_عيال',
    label: 'حقول دواجن حسين عيال',
    address: 'حقول دواجن حسين عيال — العزيزية، واسط',
    lat: 32.879062,
    lng: 45.051938,
    sortOrder: 47,
  },
  {
    id: 'd_الصويرة_حي_الزهراء',
    label: 'الصويرة حي الزهراء',
    address: 'الصويرة — حي الزهراء',
    lat: 32.910063,
    lng: 44.788984,
    sortOrder: 48,
  },
  {
    id: 'd_حي_الربيع',
    label: 'حي الربيع',
    address: 'حي الربيع — الصويرة، واسط',
    lat: 32.913088,
    lng: 44.786453,
    sortOrder: 49,
  },
  {
    id: 'd_ساحة_مصطفى_خشوم',
    label: 'ساحة مصطفى خشوم',
    address: 'ساحة مصطفى خشوم — الصويرة، واسط',
    lat: 32.912788,
    lng: 44.781016,
    sortOrder: 50,
  },
  {
    id: 'd_شركه_بارقة_النور',
    label: 'شركه بارقة النور',
    address: 'شركة بارقة النور — الصويرة، واسط',
    lat: 32.913638,
    lng: 44.780859,
    sortOrder: 51,
  },
  {
    id: 'd_الاسواق_النموذجية',
    label: 'الاسواق النموذجية',
    address: 'الاسواق النموذجية — الصويرة، واسط',
    lat: 32.915163,
    lng: 44.778766,
    sortOrder: 52,
  },
  {
    id: 'd_حسين_مقبل',
    label: 'حسين مقبل',
    address: 'حسين مقبل — الصويرة، واسط',
    lat: 32.913397,
    lng: 44.779451,
    sortOrder: 53,
  },
  {
    id: 'd_بساتين_الشجيرية',
    label: 'بساتين الشجيرية',
    address: 'بساتين الشجيرية — الصويرة، واسط',
    lat: 32.968063,
    lng: 44.736328,
    sortOrder: 54,
  },
  {
    id: 'd_مخابز_القرية_العراقية',
    label: 'مخابز القرية العراقية',
    address: 'مخابز القرية العراقية — الصويرة، واسط',
    lat: 32.930163,
    lng: 44.762734,
    sortOrder: 55,
  },
  {
    id: 'd_بيت_عرفان',
    label: 'بيت عرفان',
    address: 'بيت عرفان — الصويرة، واسط',
    lat: 32.932213,
    lng: 44.765953,
    sortOrder: 56,
  },
  {
    id: 'd_بيت_ابو_نبأ_الكهربائي',
    label: 'بيت ابو نبأ الكهربائي',
    address: 'بيت ابو نبأ — كهربائي صويرة',
    lat: 32.933313,
    lng: 44.769313,
    sortOrder: 57,
  },
  {
    id: 'd_الغانمي_جعفر',
    label: 'الغانمي جعفر',
    address: 'الغانمي جعفر — الصويرة، واسط',
    lat: 32.933262,
    lng: 44.769859,
    sortOrder: 58,
  },
  {
    id: 'd_كوفي_الاضواء',
    label: 'كوفي الاضواء',
    address: 'كوفي الاضواء — الصويرة، واسط',
    lat: 32.934512,
    lng: 44.772484,
    sortOrder: 59,
  },
  {
    id: 'd_ياسر_شامل',
    label: 'ياسر شامل',
    address: 'ياسر شامل — الصويرة، واسط',
    lat: 32.941213,
    lng: 44.780828,
    sortOrder: 60,
  },
  {
    id: 'd_ماركت_محمد_سياب',
    label: 'ماركت محمد سياب',
    address: 'ماركت محمد سياب الفرع الثاني — الصويرة',
    lat: 32.941388,
    lng: 44.781641,
    sortOrder: 61,
  },
  {
    id: 'd_مكتب_الحاج_شامل_للعقار',
    label: 'مكتب الحاج شامل للعقار',
    address: 'مكتب الحاج شامل للعقار — الصويرة',
    lat: 32.940063,
    lng: 44.781703,
    sortOrder: 62,
  },
  {
    id: 'd_مطعم_وكافيه_عبق_الشام',
    label: 'مطعم وكافيه عبق الشام',
    address: 'مطعم وكافيه عبق الشام — الصويرة، واسط',
    lat: 32.949638,
    lng: 44.777984,
    sortOrder: 63,
  },
  {
    id: 'd_محطة_رضا_الصالح_المشيدة',
    label: 'محطة رضا الصالح المشيدة',
    address: 'محطة رضا الصالح المشيدة — الصويرة',
    lat: 32.956518,
    lng: 44.779157,
    sortOrder: 64,
  },
  {
    id: 'd_سكلة_نزار_عبيد_العجيلي',
    label: 'سكلة نزار عبيد العجيلي',
    address: 'سكلة نزار عبيد العجيلي — الصويرة',
    lat: 32.970062,
    lng: 44.778938,
    sortOrder: 65,
  },
  {
    id: 'd_أسواق_جويميسة',
    label: 'أسواق جويميسة',
    address: 'أسواق جويميسة — الصويرة، واسط',
    lat: 32.970588,
    lng: 44.778953,
    sortOrder: 66,
  },
  {
    id: 'd_ملعب_أسود_الرافدين_السباعي',
    label: 'ملعب أسود الرافدين السباعي',
    address: 'ملعب أسود الرافدين السباعي — الصويرة',
    lat: 32.966713,
    lng: 44.777703,
    sortOrder: 67,
  },
  {
    id: 'd_مركز_تسويق_الصويره',
    label: 'مركز تسويق الصويره',
    address: 'مركز تسويق الصويره — الصويرة، واسط',
    lat: 32.961388,
    lng: 44.776859,
    sortOrder: 68,
  },
  {
    id: 'd_نزار_المالكي',
    label: 'نزار المالكي',
    address: 'نزار المالكي — الصويرة، واسط',
    lat: 32.957188,
    lng: 44.776563,
    sortOrder: 69,
  },
  {
    id: 'd_محطة_وغسل_محمد_ال_وليد',
    label: 'محطة وغسل محمد ال وليد',
    address: 'محطة وغسل محمد آل وليد — الصويرة',
    lat: 32.953312,
    lng: 44.777438,
    sortOrder: 70,
  },
  {
    id: 'd_مجمع_الكفيل',
    label: 'مجمع الكفيل',
    address: 'مجمع الكفيل — الصويرة، واسط',
    lat: 32.948813,
    lng: 44.776547,
    sortOrder: 71,
  },
  {
    id: 'd_شركة_السما_للماء',
    label: 'شركة السما للماء',
    address: 'شركة السما للماء الآرو — الصويرة',
    lat: 32.958262,
    lng: 44.751234,
    sortOrder: 72,
  },
  {
    id: 'd_مطعم_الساحل_الاخضر',
    label: 'مطعم الساحل الاخضر',
    address: 'مطعم الساحل الاخضر — الصويرة، واسط',
    lat: 32.975838,
    lng: 44.764578,
    sortOrder: 73,
  },
  {
    id: 'd_چایخانه_سنتی_بابا_رحیم',
    label: 'چایخانه سنتی بابا رحیم',
    address: 'چایخانه سنتی بابا رحیم — بغداد-ديالى',
    lat: 33.114493,
    lng: 45.093981,
    sortOrder: 74,
  },
  {
    id: 'd_مدرسة_فتوى_الجهاد',
    label: 'مدرسة فتوى الجهاد',
    address: 'مدرسة فتوى الجهاد — بابل',
    lat: 32.746938,
    lng: 44.663188,
    sortOrder: 75,
  },
  {
    id: 'd_اسواق_محمد_التميمي',
    label: 'اسواق محمد التميمي',
    address: 'اسواق محمد التميمي — الصويرة، واسط',
    lat: 32.757062,
    lng: 44.892187,
    sortOrder: 76,
  },
  {
    id: 'd_تل_شاهدوك',
    label: 'تل شاهدوك',
    address: 'تل شاهدوك — الشومية، بابل',
    lat: 32.746313,
    lng: 44.891687,
    sortOrder: 77,
  },
  {
    id: 'd_غابات_الشحيميه',
    label: 'غابات الشحيميه',
    address: 'غابات الشحيمية — بابل',
    lat: 32.735088,
    lng: 44.936016,
    sortOrder: 78,
  },
];

function normalizePlace(raw = {}) {
  const lat = Number(raw.lat ?? raw.latitude ?? 0);
  const lng = Number(raw.lng ?? raw.longitude ?? 0);
  const address = String(raw.address ?? raw.addressText ?? raw.address_text ?? '').trim();
  const label = String(raw.label ?? '').trim();
  return {
    id: String(raw.id || uuidv4()).trim(),
    label: label || 'مكان مفضل',
    address,
    lat: Number.isFinite(lat) ? lat : 0,
    lng: Number.isFinite(lng) ? lng : 0,
    sortOrder: Number.parseInt(raw.sortOrder ?? raw.sort_order, 10) || 0,
    updatedAt: raw.updatedAt || raw.updated_at || nowIso(),
  };
}

function readPlaces(state) {
  const list = state?.taxiFavoritePlaces;
  if (!Array.isArray(list)) return [];
  return list
    .map((item) => normalizePlace(item))
    .filter((item) => item.address && item.lat && item.lng)
    .sort((a, b) => a.sortOrder - b.sortOrder || a.label.localeCompare(b.label, 'ar'));
}

async function getTaxiFavoritePlaces(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const state = (await getUserState(phoneKey)) || {};
  const userPlaces = readPlaces(state);
  const userIds = new Set(userPlaces.map((item) => item.id));
  const hiddenDefaultIds = new Set(
    (Array.isArray(state.hiddenDefaultPlaces) ? state.hiddenDefaultPlaces : [])
      .map((id) => String(id).trim())
      .filter(Boolean)
  );
  const defaults = DEFAULT_PLACES.map((item) =>
    normalizePlace({ ...item, updatedAt: item.updatedAt })
  ).filter(
    (item) => !userIds.has(item.id) && !hiddenDefaultIds.has(item.id)
  );
  // الأماكن العامة أولاً ثم أماكن الزبون.
  return [...defaults, ...userPlaces];
}

async function saveTaxiFavoritePlace(phone, data = {}) {
  const phoneKey = await resolvePhoneKey(phone);
  const state = (await getUserState(phoneKey)) || {};
  const places = readPlaces(state);
  const next = normalizePlace(data);

  if (!next.address) {
    throw new Error('Address is required.');
  }
  if (!next.lat || !next.lng) {
    throw new Error('Valid coordinates are required.');
  }

  const existingIndex = places.findIndex((item) => item.id === next.id);
  if (existingIndex >= 0) {
    places[existingIndex] = { ...places[existingIndex], ...next, updatedAt: nowIso() };
  } else {
    if (places.length >= MAX_PLACES) {
      throw new Error(`Maximum ${MAX_PLACES} favorite places allowed.`);
    }
    next.sortOrder = places.length;
    places.push({ ...next, updatedAt: nowIso() });
  }

  await saveUserState(phoneKey, {
    ...state,
    taxiFavoritePlaces: places,
  });
  return places;
}

async function deleteTaxiFavoritePlace(phone, placeId) {
  const phoneKey = await resolvePhoneKey(phone);
  const id = String(placeId || '').trim();
  if (!id) throw new Error('Place id is required.');

  const state = (await getUserState(phoneKey)) || {};
  const places = readPlaces(state).filter((item) => item.id !== id);

  // إن كان المكان عاماً (في DEFAULT_PLACES) فأخفِه لهذا الزبون فقط.
  const isDefault = DEFAULT_PLACES.some((item) => item.id === id);
  const hiddenDefaultIds = new Set(
    (Array.isArray(state.hiddenDefaultPlaces) ? state.hiddenDefaultPlaces : [])
      .map((entry) => String(entry).trim())
      .filter(Boolean)
  );
  if (isDefault) {
    hiddenDefaultIds.add(id);
  }

  await saveUserState(phoneKey, {
    ...state,
    taxiFavoritePlaces: places,
    hiddenDefaultPlaces: [...hiddenDefaultIds],
  });
  return places;
}

module.exports = {
  getTaxiFavoritePlaces,
  saveTaxiFavoritePlace,
  deleteTaxiFavoritePlace,
  MAX_PLACES,
};
