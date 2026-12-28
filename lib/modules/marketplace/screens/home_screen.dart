import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../auth/widgets/guest_login_nudge_bar.dart';
import '../../admin/providers/admin_provider_context.dart';
import '../providers/customer_checkout_context.dart';
import 'category_items_screen.dart';
import '../widgets/marketplace_category_tile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../services/supabase_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _marketVisible = false;
  bool _checkingMarket = false;
  Timer? _marketRefreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // الرئيسية تحتاج أقسام الصفحة فقط — الكتالوج الكامل وإحصائيات السوق
      // تُحمَّل عند فتح البحث/القسم الذي يحتاجها (لا عاصفة طلبات عند الإقلاع).
      context.adminProvider.refreshHomeCategoriesConfig();
      unawaited(_refreshMarketVisibility());
    });
    _marketRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        unawaited(_refreshMarketVisibility());
      }
    });
  }

  Future<void> _refreshMarketVisibility() async {
    if (_checkingMarket || !SupabaseService.isConfigured) return;
    _checkingMarket = true;
    try {
      final visible = await SupabaseService.loadGroceryMarketVisibility();
      if (mounted && visible != _marketVisible) {
        setState(() => _marketVisible = visible);
      }
    } catch (error) {
      debugPrint('MARKET_VISIBILITY_ERROR: $error');
    } finally {
      _checkingMarket = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshMarketVisibility());
    }
  }

  @override
  void dispose() {
    _marketRefreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watchAdminProvider();
    final checkout = context.watchCheckoutProvider();
    final categories = admin.visibleHomeCategories
        .where((category) =>
            category.id != MarketplaceCatalog.alghaithMarketCategoryId ||
            _marketVisible)
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(child: GuestLoginNudgeBar()),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: GestureDetector(
                onTap: () {
                  final cat = MarketplaceCatalog.find('bazar_ghaith');
                  if (cat != null) {
                    checkout.setCategory(cat.id);
                    Navigator.of(context).push(
                      CupertinoPageRoute(
                        builder: (context) =>
                            CategoryItemsScreen(
                          category: cat.asServiceCategory,
                          hideBack: false,
                        ),
                      ),
                    );
                  }
                },
                child: Container(
                  width: double.infinity,
                  height: 200, // تم تقليل الارتفاع بطلب من المستخدم
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Image.asset(
                      'assets/images/bazar_ghaith_banner.png',
                      fit: BoxFit.fill, // تم التغيير من cover إلى fill لمنع قص الجوانب
                      errorBuilder: (context, error, stackTrace) => Container(
                        color: AppColors.primary,
                        alignment: Alignment.center,
                        child: const Text(
                          'بازار ومطاعم الغيث',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: MarketplaceCategoryTileGrid.homePadding,
            sliver: SliverGrid(
              gridDelegate: MarketplaceCategoryTileGrid.gridDelegate,
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final cat = categories[index];
                  final isActive = checkout.selectedCategory == cat.id;
                  return MarketplaceCategoryTile(
                    imageData: cat.image,
                    highlighted: isActive,
                    onTap: () {
                      checkout.setCategory(cat.id);
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (context) => CategoryItemsScreen(
                            category: cat,
                            hideBack: false,
                          ),
                        ),
                      );
                    },
                  );
                },
                childCount: categories.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
