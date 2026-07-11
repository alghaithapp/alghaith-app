import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../utils/extensions.dart';

class DeliveryTopCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const DeliveryTopCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.black, Colors.grey.shade900],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'Cairo',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontFamily: 'Cairo',
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DeliveryStatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const DeliveryStatBox({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(
                  fontSize: 11, color: Colors.grey, fontFamily: 'Cairo')),
        ],
      ),
    );
  }
}

class DeliverySectionTitle extends StatelessWidget {
  final String title;

  const DeliverySectionTitle({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          fontFamily: 'Cairo',
          color: Color(0xFF1A1A1A),
        ),
      ),
    );
  }
}

class DeliveryEmptyCard extends StatelessWidget {
  final String text;

  const DeliveryEmptyCard({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.grey,
            fontFamily: 'Cairo',
          ),
        ),
      ),
    );
  }
}

class DeliveryMapInfoLine extends StatelessWidget {
  final Color color;
  final String label;
  final String value;

  const DeliveryMapInfoLine({
    super.key,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$label: $value',
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
          ),
        ),
      ],
    );
  }
}

/// تفصيل مبالغ الطلب للمندوب: سعر المنتجات + أجور التوصيل + إجمالي التحصيل.
class CourierOrderAmountsBreakdown extends StatelessWidget {
  final int itemsPrice;
  final int deliveryFee;
  final int collectTotal;
  final bool emphasizeDeliveryFee;

  const CourierOrderAmountsBreakdown({
    super.key,
    required this.itemsPrice,
    required this.deliveryFee,
    required this.collectTotal,
    this.emphasizeDeliveryFee = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          _amountRow(
            label: 'سعر الطلب (المنتجات)',
            value: itemsPrice,
            valueColor: Colors.black87,
          ),
          const SizedBox(height: 8),
          _amountRow(
            label: 'أجور التوصيل',
            value: deliveryFee,
            valueColor: emphasizeDeliveryFee
                ? AppColors.accent
                : Colors.black87,
            valueWeight: FontWeight.w900,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: Colors.grey.shade300),
          ),
          _amountRow(
            label: 'إجمالي التحصيل من الزبون',
            value: collectTotal,
            valueColor: Colors.green.shade700,
            valueWeight: FontWeight.w900,
            labelWeight: FontWeight.w800,
          ),
        ],
      ),
    );
  }

  Widget _amountRow({
    required String label,
    required int value,
    required Color valueColor,
    FontWeight valueWeight = FontWeight.w800,
    FontWeight labelWeight = FontWeight.w600,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              color: Colors.grey.shade700,
              fontWeight: labelWeight,
            ),
          ),
        ),
        Text(
          '${value.toPrice()} د.ع',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 15,
            fontWeight: valueWeight,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
