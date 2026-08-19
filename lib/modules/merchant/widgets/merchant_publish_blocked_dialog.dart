import 'package:flutter/material.dart';

import '../screens/merchant_store_sections_screen.dart';
import '../screens/merchant_store_settings_screen.dart';
import '../services/merchant_service.dart';

/// يعرض نواقص حساب المتجر عند فشل النشر بدل زر لا يستجيب.
Future<bool> ensureMerchantCanPublish(
  BuildContext context,
  MerchantService merchant,
  String serviceId,
) async {
  final blockers = merchant.publishBlockersForService(serviceId);
  if (blockers.isEmpty) return true;
  await showMerchantPublishBlockedDialog(
    context,
    blockers: blockers,
    serviceId: serviceId,
  );
  return false;
}

Future<void> showMerchantPublishBlockedDialog(
  BuildContext context, {
  required List<String> blockers,
  required String serviceId,
}) async {
  final needsSections = blockers.any((item) => item.contains('إدارة الأقسام'));
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'لا يمكن النشر الآن',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'أكمل البيانات التالية ثم أعد المحاولة:',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 14),
              ),
              const SizedBox(height: 12),
              ...blockers.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• ', style: TextStyle(fontFamily: 'Cairo')),
                      Expanded(
                        child: Text(
                          item,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo')),
          ),
          if (needsSections)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantStoreSectionsScreen(),
                  ),
                );
              },
              child: const Text(
                'إدارة الأقسام',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
              ),
            ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const MerchantStoreSettingsScreen(),
                ),
              );
            },
            child: const Text(
              'إكمال بيانات المتجر',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
            ),
          ),
        ],
      );
    },
  );
}
