import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/storage/bazaar_approval_notice_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/app_models.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/sync_error_message.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../../widgets/app_image.dart';
import '../widgets/merchant_publish_blocked_dialog.dart';
import 'merchant_dashboard_screen.dart';
import 'merchant_store_sections_screen.dart';
import 'merchant_store_settings_screen.dart';
import 'merchant_profile_screen.dart';
import 'product_form_screen.dart';

const _bg = Color(0xFFF2F2F7);
const _brand = Color(0xFFF01008);

const _shadowSoft = [
  BoxShadow(
    color: Color(0x12000000),
    blurRadius: 16,
    offset: Offset(0, 6),
  ),
];

class MerchantProductsScreen extends StatefulWidget {
  const MerchantProductsScreen({super.key});

  @override
  State<MerchantProductsScreen> createState() => _MerchantProductsScreenState();
}

class _MerchantProductsScreenState extends State<MerchantProductsScreen> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  bool _isSyncingCatalog = false;
  bool _isRefreshingProducts = false;
  bool _showBazaarApprovedNotice = false;
  bool? _lastBazaarApproved;
  /// 0 الكل / 1 متاح / 2 غير متاح / 3 بانتظار
  int _availabilityFilter = 0;

  bool _ensureCanPublish(MerchantService merchant, String serviceId) {
    if (merchant.canPublishForService(serviceId)) return true;
    showMerchantPublishBlockedDialog(
      context,
      blockers: merchant.publishBlockersForService(serviceId),
      serviceId: serviceId,
    );
    return false;
  }

  Future<void> _syncCatalogNow(MerchantService merchant) async {
    if (_isSyncingCatalog) return;
    setState(() => _isSyncingCatalog = true);
    try {
      await merchant.syncMerchantCatalogToCloud();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تمت مزامنة بيانات المتجر والمنتجات بنجاح.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            syncErrorMessage(error),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSyncingCatalog = false);
    }
  }

  void _openProfessionalProfileEditor() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MerchantStoreSettingsScreen()),
    );
  }

  void _openAddForm(MerchantService merchant, String serviceId) {
    if (!_ensureCanPublish(merchant, serviceId)) return;
    if (serviceId == 'professionals') {
      _openProfessionalProfileEditor();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(
          isRestaurant: serviceId == 'restaurant',
          serviceId: serviceId,
        ),
      ),
    );
  }

  void _openEditForm(MerchantService merchant, ListItem item, String serviceId) {
    if (serviceId == 'professionals') {
      _openProfessionalProfileEditor();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(
          isRestaurant: serviceId == 'restaurant',
          serviceId: serviceId,
          item: item,
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    MerchantService merchant,
    ListItem item,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'حذف المنتج',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: Text(
          'هل تريد حذف «${item.nameAr}»؟',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: AppButtonStyles.accentFilled(),
            child: const Text(
              'حذف',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await merchant.deleteProduct(item.id);
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تعذّر حذف المنتج. تحقق من الاتصال وحاول مجدداً.',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
      }
    }
  }

  String _pageSubtitle(String serviceId, MerchantServiceLabels labels) {
    switch (normalizeMerchantServiceId(serviceId)) {
      case 'restaurant':
        return 'إدارة منيو مطعمك وخدماتك بسهولة';
      case 'cars':
        return 'إدارة سيارات المعرض المعروضة للبيع';
      case 'cars_request':
        return 'إدارة خدمات طلب السيارة';
      case 'professionals':
        return 'إدارة ملفك المهني وخدماتك بسهولة';
      default:
        return 'إدارة ${labels.itemPluralAr}ك وخدماتك بسهولة';
    }
  }

  String? _professionalCategoryName(String? categoryId) {
    final id = categoryId?.trim();
    if (id == null || id.isEmpty) return null;
    for (final category in DummyData.professionalsSubCategories) {
      if (category.id == id) return category.titleAr;
    }
    return null;
  }

  Widget _buildProfessionalProfileTab(
    BuildContext context,
    MerchantService merchant,
    MerchantServiceLabels labels,
    List<String> serviceIds,
  ) {
    final storeName = merchant.merchantStoreName.trim().isNotEmpty
        ? merchant.merchantStoreName.trim()
        : 'اسم المهني';
    final description = merchant.merchantDescription.trim().isNotEmpty
        ? merchant.merchantDescription.trim()
        : 'أضف وصفاً مختصراً عن خبرتك وخدماتك.';
    final professionName =
        _professionalCategoryName(merchant.merchantProfessionalCategoryId) ??
            'التخصص غير محدد';
    final profileImage = merchant.merchantProfileImageBase64 ??
        merchant.merchantProfileImageUrl;
    final workSamples = merchant.merchantWorkSampleImagesBase64
        .where((sample) => sample.trim().isNotEmpty)
        .toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: _bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _PageHeader(
              title: labels.productsTitleAr,
              subtitle: _pageSubtitle('professionals', labels),
              searchActive: false,
              onSearchTap: () {},
            ),
            if (serviceIds.length > 1) ...[
              const SizedBox(height: 16),
              _ServiceChipsRow(
                serviceIds: serviceIds,
                activeId: 'professionals',
                onSelected: merchant.setMerchantActiveService,
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: _shadowSoft,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: SizedBox(
                          width: 88,
                          height: 88,
                          child: AppImage(
                            imageData: profileImage,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              storeName,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1C1C1E),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8EAF6),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                professionName,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF3949AB),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              description,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                height: 1.5,
                                color: Color(0xFF636366),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        merchant.isMerchantStoreOpen
                            ? Icons.check_circle_rounded
                            : Icons.pause_circle_rounded,
                        size: 18,
                        color: merchant.isMerchantStoreOpen
                            ? const Color(0xFF34C759)
                            : const Color(0xFFFF9500),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        merchant.isMerchantStoreOpen ? 'متاح للزبائن' : 'غير متاح حالياً',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'نماذج الأعمال',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 10),
            if (workSamples.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: _shadowSoft,
                ),
                child: const Text(
                  'لم تُضف صوراً لنماذج أعمالك بعد. أضف صوراً من تعديل الملف.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    height: 1.5,
                    color: Color(0xFF8E8E93),
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: workSamples.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (context, index) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AppImage(
                      imageData: workSamples[index],
                      fit: BoxFit.cover,
                    ),
                  );
                },
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _openProfessionalProfileEditor,
                style: AppButtonStyles.accentFilled(),
                child: const Text(
                  'تعديل الملف المهني',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MerchantProfileScreen(),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'معاينة الملف كما يراه الزبون',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refreshProductsFromCloud(MerchantService merchant) async {
    if (_isRefreshingProducts) return;
    setState(() => _isRefreshingProducts = true);
    try {
      await merchant.refreshMerchantProductsFromCloud();
    } catch (error) {
      debugPrint('REFRESH_MERCHANT_PRODUCTS_ERROR: $error');
    } finally {
      if (mounted) setState(() => _isRefreshingProducts = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshProductsFromCloud(context.merchantProvider);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _refreshBazaarNoticeState() async {
    final merchant = context.merchantProvider;
    final phone = context.authProvider.authPhone?.trim() ?? '';
    if (phone.isEmpty) {
      if (mounted) setState(() => _showBazaarApprovedNotice = false);
      return;
    }

    if (!merchant.isBazaarApproved) {
      await BazaarApprovalNoticeStore.clearSeen(phone);
      if (mounted) setState(() => _showBazaarApprovedNotice = false);
      return;
    }

    final seen = await BazaarApprovalNoticeStore.hasSeen(phone);
    if (mounted) setState(() => _showBazaarApprovedNotice = !seen);
  }

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    if (_lastBazaarApproved != merchant.isBazaarApproved) {
      _lastBazaarApproved = merchant.isBazaarApproved;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshBazaarNoticeState();
      });
    }
    final serviceId = merchant.merchantActiveServiceId;
    final labels = merchantServiceLabels(serviceId);
    final serviceIds = merchant.merchantServiceIds;
    final query = _searchController.text.trim().toLowerCase();
    final allItems = merchant.merchantItems;
    final items = allItems.where((item) {
      final isLive = item.isAvailable && !item.isOutOfStock;
      final isPending = item.isContentPendingApproval;
      if (_availabilityFilter == 1 && (!isLive || isPending)) return false;
      if (_availabilityFilter == 2 && (isLive || isPending)) return false;
      if (_availabilityFilter == 3 && !isPending) return false;
      if (query.isEmpty) return true;
      return item.nameAr.toLowerCase().contains(query) ||
          item.nameEn.toLowerCase().contains(query);
    }).toList();

    final total = allItems.length;
    final pending =
        allItems.where((e) => e.isContentPendingApproval).length;
    final available = allItems
        .where((e) =>
            e.isAvailable &&
            !e.isOutOfStock &&
            !e.isContentPendingApproval)
        .length;
    final unavailable = allItems
        .where((e) =>
            !(e.isAvailable && !e.isOutOfStock) &&
            !e.isContentPendingApproval)
        .length;

    if (serviceId == 'professionals') {
      return _buildProfessionalProfileTab(
        context,
        merchant,
        labels,
        serviceIds,
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: _bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
          children: [
            _ProductsToolbar(
              title: labels.productsTitleAr,
              isSyncing: _isSyncingCatalog,
              onSync: () => _syncCatalogNow(merchant),
              onAdd: () => _openAddForm(merchant, serviceId),
            ),
            if (serviceIds.length > 1) ...[
              const SizedBox(height: 12),
              const Text(
                'الخدمة النشطة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF8E8E93),
                ),
              ),
              const SizedBox(height: 8),
              _ServiceChipsRow(
                serviceIds: serviceIds,
                activeId: serviceId,
                onSelected: merchant.setMerchantActiveService,
              ),
            ],
            const SizedBox(height: 12),
            _SearchField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: (_) => setState(() {}),
              onClose: () {
                _searchController.clear();
                _searchFocusNode.unfocus();
                setState(() {});
              },
            ),
            const SizedBox(height: 12),
            _StatsFilterRail(
              selectedIndex: _availabilityFilter,
              total: total,
              available: available,
              unavailable: unavailable,
              pending: pending,
              onSelected: (i) => setState(() => _availabilityFilter = i),
            ),
            if (serviceId == 'product' ||
                serviceId == 'restaurant' ||
                serviceId == 'bazar_ghaith') ...[
              const SizedBox(height: 10),
              if (merchant.isBazaarApproved && _showBazaarApprovedNotice)
                _BazaarApprovedBanner(
                  onDisplayed: () {
                    final phone = context.authProvider.authPhone?.trim() ?? '';
                    if (phone.isNotEmpty) {
                      BazaarApprovalNoticeStore.markSeen(phone);
                    }
                  },
                )
              else if (!merchant.isBazaarApproved)
                const _BazaarVisibilityBanner(),
              const SizedBox(height: 10),
              _StoreSectionsBanner(
                isRestaurant: serviceId == 'restaurant',
                sectionCount: merchant.merchantProductSections.length,
                onManage: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MerchantStoreSectionsScreen(),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 12),
            if (items.isEmpty)
              _EmptyProductsCard(
                message: query.isNotEmpty
                    ? 'لا نتائج لهذا البحث'
                    : 'لم تضف ${labels.itemPluralAr} بعد',
                subtitle: query.isNotEmpty
                    ? 'جرّب كلمة أخرى أو امسح البحث لعرض الكل.'
                    : 'ابدأ بإضافة عنصر واحد — سيظهر هنا ويمكنك تعديل توفره لاحقاً.',
                showClearSearch: query.isNotEmpty,
                onClearSearch: query.isNotEmpty
                    ? () {
                        _searchController.clear();
                        _searchFocusNode.unfocus();
                        setState(() {});
                      }
                    : null,
                onAdd: query.isEmpty
                    ? () => _openAddForm(merchant, serviceId)
                    : null,
                addLabel: labels.addItemAr,
              )
            else
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PremiumProductCard(
                    item: item,
                    sectionLabel: (serviceId == 'product' ||
                            serviceId == 'restaurant' ||
                            serviceId == 'bazar_ghaith')
                        ? merchant.merchantProductSectionName(item.sectionId)
                        : null,
                    onToggle: () async {
                      final newValue = !item.isAvailable;
                      try {
                        await merchant.updateProductAvailability(
                          item.id,
                          newValue,
                        );
                      } catch (error) {
                        if (!context.mounted) return;
                        final raw = error.toString();
                        final message = raw.contains('SECTION_REQUIRED')
                            ? 'أضف المنتج إلى قسم أولاً من إدارة الأقسام، ثم أعد المحاولة.'
                            : raw.contains('BAZAAR_APPROVAL_REQUIRED')
                                ? 'يلزم موافقة الإدارة قبل تعديل منتجات البازار.'
                                : 'تعذّر تحديث حالة المنتج. تحقق من الاتصال وحاول مجدداً.';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              message,
                              style: const TextStyle(fontFamily: 'Cairo'),
                            ),
                          ),
                        );
                      }
                    },
                    onEdit: () => _openEditForm(merchant, item, serviceId),
                    onDelete: () => _confirmDelete(merchant, item),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StoreSectionsBanner extends StatelessWidget {
  final bool isRestaurant;
  final int sectionCount;
  final VoidCallback onManage;

  const _StoreSectionsBanner({
    this.isRestaurant = false,
    required this.sectionCount,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final label = sectionCount == 0
        ? (isRestaurant ? 'أنشئ أقسام المنيو' : 'أنشئ أقسام المتجر')
        : '$sectionCount قسم';
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onManage,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [AppColors.primary, AppColors.primaryLight],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.22),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(
                  Icons.category_rounded,
                  color: Colors.white,
                  size: 14,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  sectionCount == 0 ? 'إنشاء' : 'إدارة',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Header & service chips
// ─────────────────────────────────────────────────────────────

class _ProductsToolbar extends StatelessWidget {
  final String title;
  final bool isSyncing;
  final VoidCallback onSync;
  final VoidCallback onAdd;

  const _ProductsToolbar({
    required this.title,
    required this.isSyncing,
    required this.onSync,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final showBack = Navigator.canPop(context);
    return Row(
      children: [
        if (showBack) ...[
          _ScreenBackButton(onTap: () => Navigator.pop(context)),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
            ),
          ),
        ),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: isSyncing ? null : onSync,
            borderRadius: BorderRadius.circular(10),
            child: Ink(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: isSyncing
                  ? const Padding(
                      padding: EdgeInsets.all(8),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.sync_rounded,
                      color: AppColors.primary,
                      size: 18,
                    ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onAdd,
            borderRadius: BorderRadius.circular(999),
            child: Ink(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.accent, AppColors.accentDark],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accent.withValues(alpha: 0.35),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 24),
            ),
          ),
        ),
      ],
    );
  }
}

class _PageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onSearchTap;
  final bool searchActive;

  const _PageHeader({
    required this.title,
    required this.subtitle,
    required this.onSearchTap,
    this.searchActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final showBack = Navigator.canPop(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _ScreenBackButton(onTap: () => Navigator.pop(context)),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1C1C1E),
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: Color(0xFF636366),
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        _SearchIconButton(
          active: searchActive,
          onTap: onSearchTap,
        ),
      ],
    );
  }
}

class _ScreenBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ScreenBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.15),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.primary,
            size: 18,
          ),
        ),
      ),
    );
  }
}

class _SearchIconButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const _SearchIconButton({
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? _brand.withValues(alpha: 0.14) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: _shadowSoft,
            border: active
                ? Border.all(color: _brand.withValues(alpha: 0.45))
                : null,
          ),
          child: Icon(
            Icons.search_rounded,
            color: active ? _brand : const Color(0xFF1C1C1E),
            size: 22,
          ),
        ),
      ),
    );
  }
}

class _ServiceChipsRow extends StatelessWidget {
  final List<String> serviceIds;
  final String activeId;
  final Future<void> Function(String) onSelected;

  const _ServiceChipsRow({
    required this.serviceIds,
    required this.activeId,
    required this.onSelected,
  });

  static _ServiceChipStyle _styleFor(String id) {
    switch (id) {
      case 'restaurant':
        return const _ServiceChipStyle(
          label: 'مطعم',
          icon: Icons.restaurant_rounded,
        );
      case 'product':
        return const _ServiceChipStyle(
          label: 'متجر',
          icon: Icons.storefront_rounded,
        );
      case 'cars':
        return const _ServiceChipStyle(
          label: 'معرض',
          icon: Icons.directions_car_rounded,
        );
      case 'cars_request':
        return const _ServiceChipStyle(
          label: 'طلب سيارة أجرة',
          icon: Icons.airport_shuttle_rounded,
        );
      case 'professionals':
        return const _ServiceChipStyle(
          label: 'مهنيين',
          icon: Icons.work_rounded,
        );
      default:
        final cat = DummyData.categories
            .where((c) => c.id == id)
            .map((c) => c.titleAr)
            .firstOrNull;
        return _ServiceChipStyle(
          label: cat ?? merchantServiceLabels(id).storeLabelAr,
          icon: Icons.storefront_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: serviceIds.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final id = serviceIds[index];
          final style = _styleFor(id);
          final selected = id == activeId;
          return GestureDetector(
            onTap: () => onSelected(id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? AppColors.primary : const Color(0xFFE8EEF0),
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    style.icon,
                    size: 18,
                    color: selected ? Colors.white : const Color(0xFF8E8E93),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    style.label,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : const Color(0xFF1C1C1E),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ServiceChipStyle {
  final String label;
  final IconData icon;

  const _ServiceChipStyle({required this.label, required this.icon});
}

// ─────────────────────────────────────────────────────────────
// Stats & search
// ─────────────────────────────────────────────────────────────

class _StatsFilterRail extends StatelessWidget {
  final int selectedIndex;
  final int total;
  final int available;
  final int unavailable;
  final int pending;
  final ValueChanged<int> onSelected;

  const _StatsFilterRail({
    required this.selectedIndex,
    required this.total,
    required this.available,
    required this.unavailable,
    required this.pending,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final tiles = <({String label, int value, Color activeColor})>[
      (label: 'الكل', value: total, activeColor: AppColors.primaryDark),
      (label: 'متاح', value: available, activeColor: const Color(0xFF1B8A5A)),
      (
        label: 'غير متاح',
        value: unavailable,
        activeColor: const Color(0xFFC23B3B)
      ),
      (label: 'بانتظار', value: pending, activeColor: const Color(0xFFC47A12)),
    ];

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: 0.07),
            AppColors.accent.withValues(alpha: 0.08),
          ],
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Material(
                color: selectedIndex == i ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                elevation: selectedIndex == i ? 2 : 0,
                shadowColor: AppColors.primary.withValues(alpha: 0.14),
                child: InkWell(
                  onTap: () => onSelected(i),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      children: [
                        Text(
                          '${tiles[i].value}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            height: 1.15,
                            color: selectedIndex == i
                                ? tiles[i].activeColor
                                : AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tiles[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF6B7C80),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textDirection: TextDirection.rtl,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        hintText: 'ابحث عن منتج…',
        hintStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFF9AABAF),
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: Color(0xFF8A9CA0),
          size: 20,
        ),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                onPressed: onClose,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Color(0xFF8E8E93),
                  size: 20,
                ),
                tooltip: 'مسح البحث',
              ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.12),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.1),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.28),
            width: 1.5,
          ),
        ),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.82),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Product card
// ─────────────────────────────────────────────────────────────

class _PremiumProductCard extends StatelessWidget {
  final ListItem item;
  final String? sectionLabel;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PremiumProductCard({
    required this.item,
    this.sectionLabel,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  String get _categoryLabel {
    if (sectionLabel != null && sectionLabel!.trim().isNotEmpty) {
      return sectionLabel!.trim();
    }
    if (item.subCategory != null && item.subCategory!.trim().isNotEmpty) {
      return MarketplaceCatalog.shoppingSubCategoryTitle(item.subCategory) ??
          item.subCategory!.trim();
    }
    if (item.categoryLabelAr.trim().isNotEmpty) return item.categoryLabelAr;
    return item.category;
  }

  @override
  Widget build(BuildContext context) {
    final available = item.isAvailable && !item.isOutOfStock;
    final statusLabel = item.isOutOfStock
        ? 'انتهت الكمية'
        : item.isAvailable
            ? 'متاح'
            : 'غير متاح';
    final statusColor = item.isOutOfStock
        ? const Color(0xFFFF9500)
        : item.isAvailable
            ? const Color(0xFF22C55E)
            : const Color(0xFFFF3B30);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE4EAEC)),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (item.isContentRejected) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.contentRejectionMessage.isNotEmpty
                        ? 'مرفوض: ${item.contentRejectionMessage}'
                        : 'مرفوض',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFC62828),
                    ),
                  ),
                ),
              ] else if (item.isContentPendingApproval) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'بانتظار موافقة الإدارة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFE65100),
                    ),
                  ),
                ),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AppImage(
                            imageData: item.imageBase64 != null &&
                                    item.imageBase64!.isNotEmpty
                                ? item.imageBase64
                                : item.image,
                            width: 72,
                            height: 72,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          if (!available)
                            Container(
                              color: Colors.black.withValues(alpha: 0.28),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.nameAr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _categoryLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          MerchantDashboardScreen.moneyLabel(item.price),
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: statusColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Transform.scale(
                        scale: 0.8,
                        child: CupertinoSwitch(
                          value: available,
                          activeTrackColor: const Color(0xFF22C55E),
                          onChanged:
                              item.isOutOfStock ? null : (_) => onToggle(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _CardActionButton(
                    icon: Icons.edit_rounded,
                    label: 'تعديل',
                    color: AppColors.primary,
                    onTap: onEdit,
                  ),
                  const SizedBox(width: 8),
                  _CardActionButton(
                    icon: Icons.delete_outline_rounded,
                    label: 'حذف',
                    color: const Color(0xFFC23B3B),
                    onTap: onDelete,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _CardActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyProductsCard extends StatelessWidget {
  final String message;
  final String subtitle;
  final bool showClearSearch;
  final VoidCallback? onClearSearch;
  final VoidCallback? onAdd;
  final String? addLabel;

  const _EmptyProductsCard({
    required this.message,
    required this.subtitle,
    this.showClearSearch = false,
    this.onClearSearch,
    this.onAdd,
    this.addLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4EAEC)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primary.withValues(alpha: 0.12),
                  AppColors.accent.withValues(alpha: 0.14),
                ],
              ),
            ),
            child: Icon(
              showClearSearch
                  ? Icons.search_off_rounded
                  : Icons.inventory_2_outlined,
              size: 34,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6B7C80),
              height: 1.45,
            ),
          ),
          if (showClearSearch && onClearSearch != null) ...[
            const SizedBox(height: 14),
            TextButton(
              onPressed: onClearSearch,
              child: const Text(
                'مسح البحث',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          if (onAdd != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                addLabel ?? 'إضافة',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BazaarApprovedBanner extends StatefulWidget {
  final VoidCallback onDisplayed;

  const _BazaarApprovedBanner({required this.onDisplayed});

  @override
  State<_BazaarApprovedBanner> createState() => _BazaarApprovedBannerState();
}

class _BazaarApprovedBannerState extends State<_BazaarApprovedBanner> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onDisplayed();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'عضوية البازار مفعّلة. منتجاتك المنشورة في قسمك '
              '(منتجات أو مطاعم) تظهر للزبائن في قسمك وفي '
              '«بازار ومطاعم الغيث» معاً — دون إعادة نشر.',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.5,
                color: Color(0xFF166534),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BazaarVisibilityBanner extends StatelessWidget {
  const _BazaarVisibilityBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDBA74)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: Color(0xFFEA580C), size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'انشر في قسمك (منتجات أو مطاعم) كأي تاجر. عند موافقة '
              'الإدارة على عضوية البازار ستظهر منتجاتك تلقائياً في '
              'قسمك وفي «بازار ومطاعم الغيث» — دون إعادة نشر.',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.5,
                color: Color(0xFF9A3412),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
