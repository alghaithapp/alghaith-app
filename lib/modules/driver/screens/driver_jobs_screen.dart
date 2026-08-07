import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../../courier/screens/delivery_active_screen.dart';
import '../../courier/screens/delivery_completed_screen.dart';
import '../../taxi/providers/taxi_provider.dart';
import '../../taxi/screens/driver/driver_trip_screen.dart';

/// صفحة رحلاتي — تبويب واحد واضح بدل شريطين فوق بعض.
class DriverJobsScreen extends StatefulWidget {
  const DriverJobsScreen({super.key});

  @override
  State<DriverJobsScreen> createState() => _DriverJobsScreenState();
}

class _DriverJobsScreenState extends State<DriverJobsScreen> {
  _JobsSection _section = _JobsSection.taxi;
  int _taxiFilter = 0; // 0 نشطة / 1 مكتملة / 2 ملغاة
  int _deliveryFilter = 0; // 0 نشط / 1 مكتمل

  @override
  Widget build(BuildContext context) {
    final taxi = context.watch<TaxiProvider>();
    final courier = context.watchCourierProvider();

    final taxiActive = taxi.visibleTaxiActiveRequests.length;
    final taxiCompleted = taxi.visibleTaxiCompletedRequests.length;
    final taxiCancelled = taxi.visibleTaxiCancelledRequests.length;
    final deliveryActive = courier.deliveryActiveOrders.length;
    final deliveryCompleted = courier.deliveryCompletedOrders.length;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text(
          'رحلاتي',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Column(
              children: [
                _JobsPrimarySwitch(
                  section: _section,
                  onChanged: (value) => setState(() => _section = value),
                ),
                const SizedBox(height: 14),
                if (_section == _JobsSection.taxi)
                  _JobsFilterChips(
                    items: [
                      _FilterChipData(label: 'نشطة', count: taxiActive),
                      _FilterChipData(label: 'مكتملة', count: taxiCompleted),
                      _FilterChipData(label: 'ملغاة', count: taxiCancelled),
                    ],
                    selectedIndex: _taxiFilter,
                    onSelected: (index) => setState(() => _taxiFilter = index),
                  )
                else
                  _JobsFilterChips(
                    items: [
                      _FilterChipData(label: 'نشط', count: deliveryActive),
                      _FilterChipData(label: 'مكتمل', count: deliveryCompleted),
                    ],
                    selectedIndex: _deliveryFilter,
                    onSelected: (index) =>
                        setState(() => _deliveryFilter = index),
                  ),
              ],
            ),
          ),
          Container(
            height: 10,
            color: AppColors.scaffold,
          ),
          Expanded(
            child: _section == _JobsSection.taxi
                ? DriverTripScreen(
                    embedded: true,
                    filterIndex: _taxiFilter,
                  )
                : _deliveryFilter == 0
                    ? const DeliveryActiveScreen(embedded: true)
                    : const DeliveryCompletedScreen(embedded: true),
          ),
        ],
      ),
    );
  }
}

enum _JobsSection { taxi, delivery }

class _FilterChipData {
  final String label;
  final int count;
  const _FilterChipData({required this.label, required this.count});
}

class _JobsPrimarySwitch extends StatelessWidget {
  final _JobsSection section;
  final ValueChanged<_JobsSection> onChanged;

  const _JobsPrimarySwitch({
    required this.section,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _PrimarySegment(
              label: 'تكسي',
              icon: Icons.local_taxi_rounded,
              selected: section == _JobsSection.taxi,
              onTap: () => onChanged(_JobsSection.taxi),
            ),
          ),
          Expanded(
            child: _PrimarySegment(
              label: 'توصيل',
              icon: Icons.delivery_dining_rounded,
              selected: section == _JobsSection.delivery,
              onTap: () => onChanged(_JobsSection.delivery),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimarySegment extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PrimarySegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 48,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.07),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? AppColors.primary : Colors.grey.shade600,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.primary : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobsFilterChips extends StatelessWidget {
  final List<_FilterChipData> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _JobsFilterChips({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _FilterChipButton(
              label: items[i].label,
              count: items[i].count,
              selected: selectedIndex == i,
              onTap: () => onSelected(i),
            ),
          ),
        ],
      ],
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipButton({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.12)
                : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.accent : const Color(0xFFE4E7EC),
              width: selected ? 1.6 : 1.2,
            ),
          ),
          child: Text(
            '$label ($count)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.accentDark : Colors.grey.shade600,
            ),
          ),
        ),
      ),
    );
  }
}
