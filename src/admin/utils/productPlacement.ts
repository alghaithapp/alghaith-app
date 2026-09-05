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
  if (category === 'product') return SHOPPING_SUBCATEGORY_LABELS[subCategory] ?? subCategory;
  if (category === 'beauty') return BEAUTY_SUBCATEGORY_LABELS[subCategory] ?? subCategory;
  if (category === 'offers') return OFFERS_SUBCATEGORY_LABELS[subCategory] ?? subCategory;
  if (category === 'used') {
    if (subCategory === 'used_other') return 'متنوعات';
    return (
      SHOPPING_SUBCATEGORY_LABELS[subCategory.replace(/^used_/, '')] ??
      EXTRA_SUBCATEGORY_LABELS[subCategory] ??
      subCategory
    );
  }
  return EXTRA_SUBCATEGORY_LABELS[subCategory] ?? subCategory;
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
