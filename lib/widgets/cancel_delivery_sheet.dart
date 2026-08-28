import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

const _muted = Color(0xFF6B7C80);
const _line = Color(0xFFD7E0E3);
const _danger = Color(0xFFC62828);

/// ورقة تأكيد إلغاء التوصيل للمندوب. تعيد سبب الإلغاء عند التأكيد.
Future<String?> showCancelDeliverySheet(
  BuildContext context, {
  required String storeName,
  String? orderLabel,
  String? pickupAddress,
  String? dropoffAddress,
}) async {
  final result = await showModalBottomSheet<String?>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x7A0A161C),
    builder: (ctx) => _CancelDeliverySheet(
      storeName: storeName,
      orderLabel: orderLabel,
      pickupAddress: pickupAddress,
      dropoffAddress: dropoffAddress,
    ),
  );
  return result?.trim().isNotEmpty == true ? result!.trim() : null;
}

class _CancelDeliverySheet extends StatefulWidget {
  const _CancelDeliverySheet({
    required this.storeName,
    this.orderLabel,
    this.pickupAddress,
    this.dropoffAddress,
  });

  final String storeName;
  final String? orderLabel;
  final String? pickupAddress;
  final String? dropoffAddress;

  @override
  State<_CancelDeliverySheet> createState() => _CancelDeliverySheetState();
}

class _CancelDeliverySheetState extends State<_CancelDeliverySheet> {
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  String get storeName => widget.storeName;
  String? get orderLabel => widget.orderLabel;
  String? get pickupAddress => widget.pickupAddress;
  String? get dropoffAddress => widget.dropoffAddress;

  String get _initial {
    final name = storeName.trim();
    if (name.isEmpty) return 'م';
    return String.fromCharCodes(name.runes.take(1));
  }

  @override
  Widget build(BuildContext context) {
    final pickup = (pickupAddress ?? '').trim();
    final dropoff = (dropoffAddress ?? '').trim();
    final showRoute = pickup.isNotEmpty || dropoff.isNotEmpty;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD8DEE2),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _danger.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: _danger,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'إلغاء التوصيل',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: Color(0xFF152024),
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'لن يُلغى طلب الزبون — فقط تتنازل عن هذا التوصيل. '
                              'يُرسل السبب للإدارة للمراجعة (موافقة بلا عقوبة أو رفض مع عقوبة).',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13.5,
                                height: 1.5,
                                color: _muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _reasonController,
                    maxLines: 3,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      labelText: 'سبب الإلغاء',
                      hintText: 'اكتب سبب الإلغاء...',
                      hintStyle: TextStyle(fontFamily: 'Cairo'),
                      border: OutlineInputBorder(),
                    ),
                    style: const TextStyle(fontFamily: 'Cairo'),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F8F9),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _line, width: 1.5),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF1A6D7A),
                                    AppColors.primary,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                _initial,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    storeName.trim().isEmpty
                                        ? 'الطلب'
                                        : storeName,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: Color(0xFF152024),
                                    ),
                                  ),
                                  if (orderLabel != null &&
                                      orderLabel!.trim().isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      orderLabel!,
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: _muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (showRoute) ...[
                          const SizedBox(height: 12),
                          Divider(height: 1, color: Colors.grey.shade300),
                          if (pickup.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _RouteRow(
                              label: 'الاستلام',
                              address: pickup,
                              color: AppColors.primary,
                              glow: AppColors.primary.withValues(alpha: 0.15),
                            ),
                          ],
                          if (dropoff.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _RouteRow(
                              label: 'التسليم',
                              address: dropoff,
                              color: AppColors.accent,
                              glow: AppColors.accent.withValues(alpha: 0.18),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _EffectRow(
                    icon: '!',
                    iconColor: _danger,
                    text: 'لن يصلك هذا الطلب مجدداً بعد التنازل عنه.',
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        flex: 10,
                        child: SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFEEF2F4),
                              foregroundColor: const Color(0xFF152024),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              'تراجع',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 14,
                        child: SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: () {
                              final reason = _reasonController.text.trim();
                              if (reason.length < 3) return;
                              Navigator.of(context).pop(reason);
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: _danger,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              'إلغاء التوصيل',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.label,
    required this.address,
    required this.color,
    required this.glow,
  });

  final String label;
  final String address;
  final Color color;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(color: glow, blurRadius: 0, spreadRadius: 4),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _muted,
                ),
              ),
              Text(
                address,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                  color: Color(0xFF152024),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EffectRow extends StatelessWidget {
  const _EffectRow({
    required this.icon,
    required this.iconColor,
    required this.text,
  });

  final String icon;
  final Color iconColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFBFCFD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: iconColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              icon,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 11,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF152024),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
