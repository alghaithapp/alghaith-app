import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../widgets/service_navigation_buttons.dart';
import 'real_estate_type_hub_screen.dart';

/// صفحة نشر عقارات مستقلة — نفس تجربة «خدمة العقارات» في حساب التاجر
/// دون فتح واجهة التاجر أو باقي الخدمات.
class RealEstateStandalonePublishScreen extends StatelessWidget {
  const RealEstateStandalonePublishScreen({super.key});

  void _openMode(BuildContext context, {required bool rent}) {
    Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => RealEstateTypeHubScreen(
          dealId: rent ? 'rent_publish' : 'sell',
          dealTitleAr: rent ? 'تأجير عقار' : 'بيع عقار',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: const ServiceNavigationBar(title: 'نشر عقار'),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اختر نوع الإعلان',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1C1C1E),
                ),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 16),
              _ModeTile(
                icon: Icons.sell_rounded,
                title: 'بيع عقار',
                subtitle: 'عرض عقار للبيع مع تفاصيله وصورته',
                color: AppColors.primary,
                onTap: () => _openMode(context, rent: false),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.key_rounded,
                title: 'إيجار عقار',
                subtitle: 'عرض عقار للإيجار مع تفاصيله وصورته',
                color: AppColors.accent,
                onTap: () => _openMode(context, rent: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ModeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      shadowColor: Colors.black.withValues(alpha: 0.06),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.12)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        height: 1.4,
                        color: CupertinoColors.systemGrey,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: color.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
