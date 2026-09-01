import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/dummy_data.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/service_navigation_buttons.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../real_estate_publish_flow.dart';
import 'my_customer_real_estate_screen.dart';
import 'real_estate_listings_screen.dart';
import 'real_estate_sale_intent_screen.dart';
import 'real_estate_type_hub_screen.dart';

/// المستوى الأول: شراء / إيجار + نشر مباشر مثل المستعمل.
class RealEstateDealHubScreen extends StatefulWidget {
  final bool hideBack;

  const RealEstateDealHubScreen({
    super.key,
    this.hideBack = false,
    @Deprecated('Merchant real estate publish removed') bool merchantMode = false,
  });

  @override
  State<RealEstateDealHubScreen> createState() =>
      _RealEstateDealHubScreenState();
}

class _RealEstateDealHubScreenState extends State<RealEstateDealHubScreen> {
  bool _hasMyListings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshHasMyListings();
    });
  }

  Future<void> _refreshHasMyListings() async {
    final auth = context.authProvider;
    if (auth.isGuestMode || (auth.authPhone?.trim().isEmpty ?? true)) {
      if (mounted) setState(() => _hasMyListings = false);
      return;
    }
    try {
      final has = await SupabaseService.hasMyCustomerRealEstateListings();
      if (!mounted) return;
      setState(() => _hasMyListings = has);
    } catch (_) {
      if (!mounted) return;
      setState(() => _hasMyListings = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deals = DummyData.realEstateCustomerDealOptions;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: ServiceNavigationBar(
        title: 'العقارات',
        hideBack: widget.hideBack,
      ),
      child: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'شراء وإيجار العقارات — أو انشر إعلانك مباشرة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          color: CupertinoColors.systemGrey,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: ElevatedButton.icon(
                              onPressed: () => _openPublish(context),
                              icon: const Icon(
                                Icons.add_home_work_rounded,
                                size: 20,
                              ),
                              label: const Text(
                                'انشر عقارك',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.accent,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_hasMyListings) ...[
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 46,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                if (!GuestGate.requireAccount(
                                  context,
                                  message: 'سجّل دخولك لإدارة عقاراتك.',
                                )) {
                                  return;
                                }
                                await Navigator.of(context).push(
                                  CupertinoPageRoute(
                                    builder: (_) =>
                                        const MyCustomerRealEstateScreen(),
                                  ),
                                );
                                if (mounted) await _refreshHasMyListings();
                              },
                              icon: const Icon(
                                Icons.inventory_2_outlined,
                                size: 18,
                              ),
                              label: const Text(
                                'عقاراتي',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.88,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final deal = deals[index];
                    return _DealCard(
                      deal: deal,
                      onTap: () => _openDeal(context, deal),
                    );
                  },
                  childCount: deals.length,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPublish(BuildContext context) async {
    await RealEstatePublishFlow.open(context);
    if (mounted) await _refreshHasMyListings();
  }

  void _openDeal(BuildContext context, ServiceCategory deal) {
    if (deal.id == 'sale') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => const RealEstateSaleIntentScreen(),
        ),
      );
      return;
    }
    if (deal.id == 'buy') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => const RealEstateListingsScreen(
            listingMode: 'sell',
            titleAr: 'العقارات',
          ),
        ),
      );
      return;
    }
    if (deal.id == 'rent') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => const RealEstateListingsScreen(
            listingMode: 'rent',
            titleAr: 'العقارات',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => RealEstateTypeHubScreen(
          dealId: deal.id,
          dealTitleAr: deal.titleAr,
        ),
      ),
    );
  }
}

class _DealCard extends StatelessWidget {
  final ServiceCategory deal;
  final VoidCallback onTap;

  const _DealCard({
    required this.deal,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AppImage(
            imageData: deal.image,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
