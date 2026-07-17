import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../courier/screens/delivery_active_screen.dart';
import '../../courier/screens/delivery_completed_screen.dart';
import '../../taxi/screens/driver/driver_trip_screen.dart';

/// يجمع مهام الكابتن: رحلات التكسي وطلبات توصيل المتاجر المقبولة.
class DriverJobsScreen extends StatelessWidget {
  const DriverJobsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          title: const Text(
            'مهام الكابتن',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
          ),
          centerTitle: true,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          bottom: const TabBar(
            indicatorColor: AppColors.accent,
            labelColor: AppColors.accent,
            unselectedLabelColor: Colors.grey,
            labelStyle: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
            tabs: [
              Tab(text: 'رحلات التكسي'),
              Tab(text: 'توصيل نشط'),
              Tab(text: 'توصيل مكتمل'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            DriverTripScreen(),
            DeliveryActiveScreen(),
            DeliveryCompletedScreen(),
          ],
        ),
      ),
    );
  }
}
