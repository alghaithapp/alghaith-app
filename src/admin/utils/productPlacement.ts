import {
  BEAUTY_SUBCATEGORIES,
  OFFERS_SUBCATEGORIES,
  SHOPPING_PRODUCT_SUBCATEGORIES,
  type PendingProductSummary,
} from '../../admin-types';
import { PRODUCT_CATEGORY_LABELS, PRODUCT_LISTING_MODE_LABELS } from '../features/moderation/constants';

export const SHOPPING_SUBCATEGORY_LABELS: Record<string, string> = Object.fromEntries(
  SHOPPING_PRODUCT_SUBCATEGORIES.map((item) => [item.id, item.labelAr]),
);

export const BEAUTY_SUBCATEGORY_LABELS: Record<string, string> = Object.fromEntries(
  BEAUTY_SUBCATEGORIES.map((item) => [item.id, item.labelAr]),
);

export const EXTRA_SUBCATEGORY_LABELS: Record<string, string> = {
  house: 'دار',
  land: 'أرض',
  shops: 'محلات تجارية',
  apartment: 'شقة',
  building: 'بناية سكنية تجارية',
  farm: 'مزرعة',
  car_sell: 'بيع سيارة',
  car_buy: 'شراء سيارة',
  car_request: 'طلب سيارة أجرة',
  car_cargo_request: 'طلب سيارة حمل',
  car_machinery_request: 'طلبات آليات ومعدات إنشائية وزراعية',
  car_4seat: 'سيارة 4 راكب',
  car_starx11: 'سيارة 11 راكب',
  car_bus: 'باص',
  car_truck: 'سيارة حمل',
  car_machinery_construction: 'معدات إنشائية',
  car_machinery_agriculture: 'معدات زراعية',
  taxi_request: 'طلب تكسي',
  china: 'الصين',
  iran: 'إيران',
  printing: 'طباعة',
};

export const OFFERS_SUBCATEGORY_LABELS: Record<string, string> = Object.fromEntries(
  OFFERS_SUBCATEGORIES.map((item) => [item.id, item.labelAr]),
);

export const EXTRA_SUBCATEGORY_OPTIONS = Object.entries(EXTRA_SUBCATEGORY_LABELS).map(([id, labelAr]) => ({
  id,
  labelAr,
}));

export function productSubCategoryOptions(category: string) {
  if (category === 'product') return [...SHOPPING_PRODUCT_SUBCATEGORIES];
  if (category === 'beauty') return [...BEAUTY_SUBCATEGORIES];
  if (category === 'offers') return [...OFFERS_SUBCATEGORIES];
  if (category === 'used') {
    return [
      { id: 'used_other', labelAr: 'متنوعات' },
      ...SHOPPING_PRODUCT_SUBCATEGORIES.map((item) => ({
        id: `used_${item.id}`,
        labelAr: `${item.labelAr} مستعملة`,
      })),
    ];
  }
  return EXTRA_SUBCATEGORY_OPTIONS;
}

export function resolveSubCategoryLabel(category: string, subCategory: string) {
  if (!subCategory) return '';
  const clothingLegacy = new Set([
    'women_clothing',
    'men_clothing',
    'kids_clothing',
  ]);
  const usedClothingLegacy = new Set([
    'used_women_clothing',
    'used_men_clothing',
    'used_kids_clothing',
  ]);
  const normalized =
    subCategory === 'accessories'
      ? 'cosmetics'
      : subCategory === 'used_accessories'
        ? 'used_cosmetics'
        : clothingLegacy.has(subCategory)
          ? 'clothing'
          : usedClothingLegacy.has(subCategory)
            ? 'used_clothing'
            : subCategory;
  if (category === 'product') return SHOPPING_SUBCATEGORY_LABELS[normalized] ?? normalized;
  if (category === 'beauty') return BEAUTY_SUBCATEGORY_LABELS[normalized] ?? normalized;
  if (category === 'offers') return OFFERS_SUBCATEGORY_LABELS[normalized] ?? normalized;
  if (category === 'used') {
    if (normalized === 'used_other') return 'متنوعات';
    if (normalized === 'used_cosmetics') return 'كوزمتك مستعملة';
    if (normalized === 'used_clothing') return 'ملابس مستعملة';
    return (
      SHOPPING_SUBCATEGORY_LABELS[normalized.replace(/^used_/, '')] ??
      EXTRA_SUBCATEGORY_LABELS[normalized] ??
      normalized
    );
  }
  return EXTRA_SUBCATEGORY_LABELS[normalized] ?? normalized;
}

export function resolveProductPlacement(item: PendingProductSummary) {
  const category = item.category || '';
  const categoryLabel = PRODUCT_CATEGORY_LABELS[category] ?? (category || 'غير محدد');
  const subCategory = String(item.sub_category ?? item.subCategory ?? '').trim();
  const subCategoryLabel = resolveSubCategoryLabel(category, subCategory);
  const mode = String(item.listing_mode ?? item.listingMode ?? '').trim();
  const modeLabel = mode ? PRODUCT_LISTING_MODE_LABELS[mode] ?? mode : '';
  const fullLabel = [categoryLabel, subCategoryLabel, modeLabel].filter(Boolean).join(' / ');

  return {
    categoryLabel,
    subCategory,
    subCategoryLabel,
    modeLabel,
    fullLabel: fullLabel || categoryLabel,
  };
}
