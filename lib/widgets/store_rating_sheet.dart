import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

const _muted = Color(0xFF6B7C80);
const _line = Color(0xFFD7E0E3);
const _star = Color(0xFFF5A01D);

/// نتيجة ورقة تقييم المتجر.
class StoreRatingResult {
  const StoreRatingResult({required this.stars, required this.comment});

  final int stars;
  final String comment;
}

/// يعرض ورقة تقييم المتجر. يعيد النتيجة أو `null` عند «لاحقاً».
Future<StoreRatingResult?> showStoreRatingSheet(
  BuildContext context, {
  required String storeName,
  String? orderLabel,
  String title = 'تقييم المتجر',
  String subtitle = 'رأيك يساعدنا على تحسين الخدمة للمتسوقين القادمين.',
  String commentHint = 'مثال: التوصيل سريع والمنتجات كما في الصور',
  IconData headerIcon = Icons.star_rounded,
}) {
  return showModalBottomSheet<StoreRatingResult>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x7A0A161C),
    builder: (ctx) => _StoreRatingSheet(
      storeName: storeName,
      orderLabel: orderLabel,
      title: title,
      subtitle: subtitle,
      commentHint: commentHint,
      headerIcon: headerIcon,
    ),
  );
}

class _StoreRatingSheet extends StatefulWidget {
  const _StoreRatingSheet({
    required this.storeName,
    this.orderLabel,
    this.title = 'تقييم المتجر',
    this.subtitle = 'رأيك يساعدنا على تحسين الخدمة للمتسوقين القادمين.',
    this.commentHint = 'مثال: التوصيل سريع والمنتجات كما في الصور',
    this.headerIcon = Icons.star_rounded,
  });

  final String storeName;
  final String? orderLabel;
  final String title;
  final String subtitle;
  final String commentHint;
  final IconData headerIcon;

  @override
  State<_StoreRatingSheet> createState() => _StoreRatingSheetState();
}

class _StoreRatingSheetState extends State<_StoreRatingSheet> {
  static const _labels = <int, String>{
    1: 'سيء جداً',
    2: 'غير مرضٍ',
    3: 'مقبول',
    4: 'جيد',
    5: 'ممتاز',
  };

  final _commentController = TextEditingController();
  int _stars = 5;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  String get _initial {
    final name = widget.storeName.trim();
    if (name.isEmpty) return 'م';
    return String.fromCharCodes(name.runes.take(1));
  }

  void _submit() {
    Navigator.of(context).pop(
      StoreRatingResult(
        stars: _stars,
        comment: _commentController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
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
                            color: _star.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            widget.headerIcon,
                            color: _star,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  color: Color(0xFF152024),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.subtitle,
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F8F9),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _line, width: 1.5),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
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
                                fontSize: 17,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.storeName.trim().isEmpty
                                      ? 'المتجر'
                                      : widget.storeName,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: Color(0xFF152024),
                                  ),
                                ),
                                if (widget.orderLabel != null &&
                                    widget.orderLabel!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.orderLabel!,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12.5,
                                      color: _muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'كم تقيّم تجربتك؟',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      textDirection: TextDirection.ltr,
                      children: List.generate(5, (index) {
                        final value = index + 1;
                        final on = value <= _stars;
                        return IconButton(
                          onPressed: () => setState(() => _stars = value),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: Icon(
                            on ? Icons.star_rounded : Icons.star_outline_rounded,
                            size: 36,
                            color: on ? _star : const Color(0xFFD0D7DB),
                          ),
                        );
                      }),
                    ),
                    Text(
                      _labels[_stars] ?? '',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'تعليقك (اختياري)',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _commentController,
                      maxLines: 3,
                      maxLength: 300,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        hintText: widget.commentHint,
                        hintStyle: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          color: Colors.grey.shade500,
                        ),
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
                            color: AppColors.primary,
                            width: 1.5,
                          ),
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: _line, width: 1.5),
                        ),
                        counterStyle: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          flex: 10,
                          child: SizedBox(
                            height: 50,
                            child: FilledButton(
                              onPressed: () => Navigator.of(context).pop(null),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFEEF2F4),
                                foregroundColor: const Color(0xFF152024),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text(
                                'لاحقاً',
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
                              onPressed: _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text(
                                'إرسال التقييم',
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
      ),
    );
  }
}
