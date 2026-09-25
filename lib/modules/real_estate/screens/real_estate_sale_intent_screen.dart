import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../models/app_models.dart';
import '../../../utils/dummy_data.dart';
import '../../marketplace/widgets/hub_banner_image.dart';
import '../../../widgets/service_navigation_buttons.dart';
import 'real_estate_type_hub_screen.dart';

/// اختيار شراء أو بيع قبل نوع العقار.
class RealEstateSaleIntentScreen extends StatelessWidget {
  const RealEstateSaleIntentScreen({super.key});

  void _openIntent(BuildContext context, ServiceCategory option) {
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => RealEstateTypeHubScreen(
          dealId: option.id,
          dealTitleAr: option.titleAr,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final options = DummyData.realEstateSaleIntentOptions;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: const ServiceNavigationBar(
        title: 'بيع وشراء العقارات',
      ),
      child: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'اختر شراء (تصفّح الإعلانات) أو بيع (نشر إعلان)',
                    style: TextStyle(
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
                itemCount: options.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final option = options[index];
                  return SizedBox(
                    height: 150,
                    child: _IntentImageCard(
                      option: option,
                      onTap: () => _openIntent(context, option),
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

class _IntentImageCard extends StatelessWidget {
  final ServiceCategory option;
  final VoidCallback onTap;

  const _IntentImageCard({
    required this.option,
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
                imageData: option.image,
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
