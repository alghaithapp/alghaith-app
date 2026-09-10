import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// خيارات إلغاء مخصّصة لكل نوع خدمة.
abstract final class CancelReasonPresets {
  static const taxi = <String>[
    'انتظرت طويلاً ولم يصل الكابتن',
    'تغيّرت وجهتي / لم أعد أحتاج الرحلة',
    'خطأ في موقع الانطلاق أو الوصول',
    'سبب آخر',
  ];

  static const restaurant = <String>[
    'انتظرت طويلاً ولم يُجهَّز الطلب',
    'أريد تعديل الطلب أو تغيير الأصناف',
    'طلبت بالخطأ',
    'سبب آخر',
  ];

  static const store = <String>[
    'انتظرت طويلاً ولم يُشحن / لم يُسلَّم الطلب',
    'أريد تعديل المنتجات أو الكمية',
    'طلبت بالخطأ',
    'سبب آخر',
  ];
}

const _brand = Color(0xFF68C828);
const _danger = Color(0xFFC62828);
const _muted = Color(0xFF6B7C80);
const _line = Color(0xFFD7E0E3);

/// يعرض ورقة أسباب إلغاء جاهزة. يعيد النص النهائي أو `null` عند الرجوع.
Future<String?> showCancelReasonPickerDialog(
  BuildContext context, {
  required String title,
  required List<String> options,
  String subtitle = 'اختر سبب الإلغاء للمتابعة. سيتم إلغاء الطلب مباشرة.',
}) async {
  assert(options.isNotEmpty);
  final otherLabel = options.lastWhere(
    (o) => o.contains('سبب آخر'),
    orElse: () => options.last,
  );
  final controller = TextEditingController();
  String? selected = options.first;
  var otherError = false;

  try {
    return await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x7A0A161C),
      builder: (ctx) {
        final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: StatefulBuilder(
              builder: (ctx, setLocal) {
                final isOther = selected == otherLabel;
                final canConfirm = selected != null &&
                    (!isOther || controller.text.trim().length >= 3);

                return Align(
                  alignment: Alignment.bottomCenter,
                  child: Material(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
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
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 18,
                                          color: Color(0xFF152024),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        style: const TextStyle(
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
                            ...options.map((option) {
                              final isSelected = selected == option;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _CancelOptionTile(
                                  label: option,
                                  selected: isSelected,
                                  onTap: () {
                                    setLocal(() {
                                      selected = option;
                                      otherError = false;
                                    });
                                  },
                                ),
                              );
                            }),
                            if (isOther) ...[
                              Text(
                                'اكتب سبب الإلغاء',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: controller,
                                autofocus: true,
                                maxLines: 3,
                                maxLength: 300,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                ),
                                onChanged: (_) {
                                  setLocal(() {
                                    if (otherError) otherError = false;
                                  });
                                },
                                decoration: InputDecoration(
                                  hintText:
                                      'مثال: تغيّر ظرفي ولم أعد أحتاج الطلب',
                                  hintStyle: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12.5,
                                    color: Colors.grey.shade500,
                                  ),
                                  errorText: otherError
                                      ? 'اكتب سبب الإلغاء (3 أحرف على الأقل)'
                                      : null,
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFB),
                                  contentPadding: const EdgeInsets.all(12),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide:
                                        const BorderSide(color: _line, width: 1.5),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: _brand,
                                      width: 1.5,
                                    ),
                                  ),
                                  errorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: _danger,
                                      width: 1.5,
                                    ),
                                  ),
                                  focusedErrorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: _danger,
                                      width: 1.5,
                                    ),
                                  ),
                                  counterStyle: const TextStyle(
                                    fontFamily: 'Cairo',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  flex: 10,
                                  child: SizedBox(
                                    height: 50,
                                    child: FilledButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(null),
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFFEEF2F4),
                                        foregroundColor:
                                            const Color(0xFF152024),
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      child: const Text(
                                        'رجوع',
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
                                      onPressed: !canConfirm
                                          ? null
                                          : () {
                                              final choice = selected;
                                              if (choice == null ||
                                                  choice.isEmpty) {
                                                return;
                                              }
                                              if (choice == otherLabel) {
                                                final custom =
                                                    controller.text.trim();
                                                if (custom.length < 3) {
                                                  setLocal(
                                                      () => otherError = true);
                                                  return;
                                                }
                                                Navigator.of(ctx).pop(custom);
                                                return;
                                              }
                                              Navigator.of(ctx).pop(choice);
                                            },
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _danger,
                                        disabledBackgroundColor:
                                            _danger.withValues(alpha: 0.45),
                                        foregroundColor: Colors.white,
                                        disabledForegroundColor: Colors.white70,
                                        elevation: 0,
                                        shadowColor:
                                            _danger.withValues(alpha: 0.28),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      child: const Text(
                                        'نعم، إلغاء',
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
                );
              },
            ),
          ),
        );
      },
    );
  } finally {
    controller.dispose();
  }
}

class _CancelOptionTile extends StatelessWidget {
  const _CancelOptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.10)
          : const Color(0xFFFBFCFD),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        splashColor: _brand.withValues(alpha: 0.12),
        highlightColor: _brand.withValues(alpha: 0.06),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? _brand : _line,
              width: 1.5,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _brand.withValues(alpha: 0.12),
                      blurRadius: 0,
                      spreadRadius: 3,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              _RadioDot(selected: selected),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                    color: Color(0xFF152024),
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _brand.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'مختار',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _brand,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? _brand : Colors.transparent,
        border: Border.all(
          color: selected ? _brand : const Color(0xFFB7C4C8),
          width: 2,
        ),
      ),
      alignment: Alignment.center,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 150),
        scale: selected ? 1 : 0.4,
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? Colors.white : Colors.transparent,
          ),
        ),
      ),
    );
  }
}
