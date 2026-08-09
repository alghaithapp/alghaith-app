import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../marketplace_router.dart';
import '../widgets/marketplace_category_tile.dart';
import '../widgets/hub_banner_image.dart';
import '../../../widgets/service_navigation_buttons.dart';

class CategoryHubScreen extends StatelessWidget {
  final MarketplaceCategoryDefinition category;
  final List<MarketplaceSubCategory>? subCategories;
  final String? titleAr;
  final String? subtitleAr;
  final bool hideBack;

  const CategoryHubScreen({
    super.key,
    required this.category,
    this.subCategories,
    this.titleAr,
    this.subtitleAr,
    this.hideBack = false,
  });

  List<MarketplaceSubCategory> get _subs {
    if (subCategories != null) return subCategories!;
    if (category.id == 'product') {
      return MarketplaceCatalog.shoppingSubCategories;
    }
    if (category.id == 'cars') {
      return MarketplaceCatalog.carsCustomerSubCategories;
    }
    return category.subCategories;
  }

  @override
  Widget build(BuildContext context) {
    final subs = _subs;
    final hubTitle = titleAr ?? category.hubTitleAr;
    final hubSubtitle = subtitleAr ?? category.hubSubtitleAr;
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: ServiceNavigationBar(
        title: hubTitle,
        hideBack: hideBack,
      ),
      child: SafeArea(
        child: subs.isEmpty
            ? _EmptyHubState(
                title: hubTitle,
                subtitle: hubSubtitle,
              )
            : category.id == 'cars'
                ? _CarsHubBody(
                    subs: subs,
                    hubSubtitle: hubSubtitle,
                    category: category,
                  )
                : category.id == 'beauty'
                    ? _VerticalBannerHubBody(
                        subs: subs,
                        hubSubtitle: hubSubtitle,
                        category: category,
                      )
                : CustomScrollView(
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                          child: Text(
                            hubSubtitle,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              color: CupertinoColors.systemGrey,
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: MarketplaceCategoryTileGrid.hubPadding,
                        sliver: SliverGrid(
                          gridDelegate:
                              MarketplaceCategoryTileGrid.gridDelegate,
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final sub = subs[index];
                              return MarketplaceCategoryTile(
                                imageData: sub.image,
                                onTap: () => MarketplaceRouter.openSubCategory(
                                  context,
                                  category,
                                  sub,
                                ),
                              );
                            },
                            childCount: subs.length,
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

/// كروت مستطيلة بعرض الشاشة — واحد أسفل الآخر (الصحة والجمال).
class _VerticalBannerHubBody extends StatelessWidget {
  const _VerticalBannerHubBody({
    required this.subs,
    required this.hubSubtitle,
    required this.category,
  });

  final List<MarketplaceSubCategory> subs;
  final String hubSubtitle;
  final MarketplaceCategoryDefinition category;

  static const double _cardGap = 14;
  static const double _cardHeight = 150;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Text(
              hubSubtitle,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                color: CupertinoColors.systemGrey,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          sliver: SliverList.separated(
            itemCount: subs.length,
            separatorBuilder: (_, __) => const SizedBox(height: _cardGap),
            itemBuilder: (context, index) {
              final sub = subs[index];
              return SizedBox(
                height: _cardHeight,
                child: _VerticalSubCategoryCard(
                  sub: sub,
                  onTap: () => MarketplaceRouter.openSubCategory(
                    context,
                    category,
                    sub,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CarsHubBody extends StatelessWidget {
  const _CarsHubBody({
    required this.subs,
    required this.hubSubtitle,
    required this.category,
  });

  final List<MarketplaceSubCategory> subs;
  final String hubSubtitle;
  final MarketplaceCategoryDefinition category;

  static const double _cardGap = 14;
  static const double _cardHeight = 155;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Text(
              hubSubtitle,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                color: CupertinoColors.systemGrey,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          sliver: SliverList.separated(
            itemCount: subs.length,
            separatorBuilder: (_, __) => const SizedBox(height: _cardGap),
            itemBuilder: (context, index) {
              final sub = subs[index];
              return SizedBox(
                height: _cardHeight,
                child: _VerticalSubCategoryCard(
                  sub: sub,
                  onTap: () => MarketplaceRouter.openSubCategory(
                    context,
                    category,
                    sub,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _VerticalSubCategoryCard extends StatelessWidget {
  final MarketplaceSubCategory sub;
  final VoidCallback onTap;

  const _VerticalSubCategoryCard({
    required this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: const Color(0xFF1A1A1A),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = constraints.maxWidth;
            final cardHeight = constraints.maxHeight;
            return ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: ColoredBox(
                color: Colors.white,
                child: HubBannerImage(
                  imageData: sub.image,
                  width: cardWidth,
                  height: cardHeight,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _EmptyHubState extends StatelessWidget {
  final String title;
  final String subtitle;

  const _EmptyHubState({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              CupertinoIcons.square_grid_2x2,
              size: 56,
              color: CupertinoColors.systemGrey3,
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: CupertinoColors.systemGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
