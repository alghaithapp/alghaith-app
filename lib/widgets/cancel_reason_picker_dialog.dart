import 'package:flutter/material.dart';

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

/// يعرض قائمة أسباب إلغاء جاهزة. يعيد النص النهائي أو `null` عند الرجوع.
Future<String?> showCancelReasonPickerDialog(
  BuildContext context, {
  required String title,
  required List<String> options,
  String subtitle = 'اختر سبب الإلغاء للمتابعة.',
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
    return await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (ctx, setLocal) {
              final isOther = selected == otherLabel;
              return AlertDialog(
                title: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        subtitle,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                      ),
                      const SizedBox(height: 10),
                      ...options.map((option) {
                        return RadioListTile<String>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            option,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13.5,
                            ),
                          ),
                          value: option,
                          groupValue: selected,
                          onChanged: (value) {
                            if (value == null) return;
                            setLocal(() {
                              selected = value;
                              otherError = false;
                            });
                          },
                        );
                      }),
                      if (isOther) ...[
                        const SizedBox(height: 8),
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
                            if (otherError) {
                              setLocal(() => otherError = false);
                            }
                          },
                          decoration: InputDecoration(
                            hintText: 'اكتب سبب الإلغاء هنا',
                            hintStyle: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: Colors.grey.shade500,
                            ),
                            errorText: otherError
                                ? 'اكتب سبب الإلغاء (3 أحرف على الأقل)'
                                : null,
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            counterStyle: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(null),
                    child: const Text(
                      'رجوع',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final choice = selected;
                      if (choice == null || choice.isEmpty) return;
                      if (choice == otherLabel) {
                        final custom = controller.text.trim();
                        if (custom.length < 3) {
                          setLocal(() => otherError = true);
                          return;
                        }
                        Navigator.of(ctx).pop(custom);
                        return;
                      }
                      Navigator.of(ctx).pop(choice);
                    },
                    child: const Text(
                      'نعم، إلغاء',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.red,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  } finally {
    controller.dispose();
  }
}
