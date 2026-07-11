import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../widgets/app_image.dart';

/// شبكة كروت الأقسام الموحّدة (الرئيسية، التسوق، الصحة والجمال، …).
class MarketplaceCategoryTileGrid {
  MarketplaceCategoryTileGrid._();

  static const gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    crossAxisSpacing: 7,
    mainAxisSpacing: 7,
    childAspectRatio: 1,
  );

  static const homePadding = EdgeInsets.fromLTRB(8, 0, 8, 100);
  static const hubPadding = EdgeInsets.fromLTRB(8, 8, 8, 24);
}

class MarketplaceCategoryTile extends StatelessWidget {
  const MarketplaceCategoryTile({
    super.key,
    required this.imageData,
    required this.onTap,
    this.highlighted = false,
  });

  final String imageData;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: highlighted ? AppColors.accent : Colors.transparent,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: AppImage(
            imageData: imageData,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
