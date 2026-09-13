import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../models/app_models.dart';
import '../../../utils/dummy_data.dart';
import '../../marketplace/widgets/hub_banner_image.dart';
import '../../../widgets/service_navigation_buttons.dart';
import 'real_estate_form_screen.dart';
import 'real_estate_listings_screen.dart';

/// المستوى الثاني: أنواع العقار بعد اختيار شراء أو بيع أو إيجار.
class RealEstateTypeHubScreen extends StatelessWidget {
  final String dealId;
  final String dealTitleAr;

  const RealEstateTypeHubScreen({
    super.key,
    required this.dealId,
    required this.dealTitleAr,
  });

  String get _subtitle {
    switch (dealId) {
      case 'buy':
        return 'اختر نوع العقار ثم تصفّح الإعلانات مع فلترة حسب المنطقة';
      case 'sell':
        return 'اختر نوع العقار الذي تريد بيعه ثم أكمل بيانات الإعلان';
      case 'rent_publish':
        return 'اختر نوع العقار الذي تريد تأجيره ثم أكمل بيانات الإعلان';
      default:
        return 'اختر نوع العقار';
    }
  }

  void _openType(BuildContext context, ServiceCategory type) {
    if (dealId == 'sell' || dealId == 'rent_publish') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => RealEstateFormScreen(
            mode: dealId == 'rent_publish' ? 'rent' : 'sell',
            initialSubCategoryId: type.id,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => RealEstateListingsScreen(
          subCategoryId: type.id,
          listingMode: dealId == 'rent' ? 'rent' : 'sell',
          titleAr: '${dealTitleAr.trim()} — ${type.titleAr}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final types = DummyData.realEstateSubCategories;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: ServiceNavigationBar(title: dealTitleAr),
      child: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    _subtitle,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      color: CupertinoColors.systemGrey,
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverList.separated(
                itemCount: types.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final type = types[index];
                  return SizedBox(
                    height: 150,
                    child: _TypeCard(
                      type: type,
                      onTap: () => _openType(context, type),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeCard extends StatelessWidget {
  final ServiceCategory type;
  final VoidCallback onTap;

  const _TypeCard({
    required this.type,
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return HubBannerImage(
                imageData: type.image,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
              );
            },
          ),
        ),
      ),
    );
  }
}
