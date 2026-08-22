import { useQuery } from '@tanstack/react-query';
import { loadAdminProfessionalCategories } from '../../../admin-api';
import { PROFESSIONAL_CATEGORIES, type ProfessionalCategoriesConfig } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';

export function buildFallbackProfessionalCategories(): ProfessionalCategoriesConfig {
  return {
    items: PROFESSIONAL_CATEGORIES.map((item, index) => ({
      id: item.id,
      labelAr: item.label,
      labelEn: item.label,
      enabled: true,
      builtin: true,
      sortOrder: index + 1,
    })),
    updatedAt: null,
  };
}

export function useProfessionalCategories() {
  const token = useAdminToken();
  return useQuery({
    queryKey: ['professional-categories'],
    queryFn: async () => {
      try {
        const result = await loadAdminProfessionalCategories(token);
        if (result?.items?.length) return result;
        return buildFallbackProfessionalCategories();
      } catch {
        return buildFallbackProfessionalCategories();
      }
    },
    enabled: Boolean(token),
    staleTime: 60_000,
    initialData: buildFallbackProfessionalCategories(),
  });
}

export function enabledProfessionalCategories(
  data: { items: Array<{ id: string; labelAr: string; enabled?: boolean }> } | undefined,
) {
  const items = data?.items?.filter((item) => item.enabled !== false) ?? [];
  return items.map((item) => ({
    id: item.id,
    label: item.labelAr,
    labelAr: item.labelAr,
  }));
}
