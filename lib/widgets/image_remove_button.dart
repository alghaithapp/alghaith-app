import 'package:flutter/material.dart';

/// زر حذف صورة مرفوعة — يظهر فوق معاينة الصورة في كل حقول رفع الصور.
///
/// يعرض مربع حوار تأكيد قبل الحذف حتى لا يُحذف الرفع بالخطأ.
class ImageRemoveButton extends StatelessWidget {
  const ImageRemoveButton({
    super.key,
    required this.onRemove,
    this.title = 'حذف الصورة المرفوعة؟',
    this.message = 'سيتم إزالة الصورة الحالية ويمكنك اختيار صورة أخرى.',
    this.iconSize = 16,
    this.padding = 6,
    this.confirm = true,
  });

  /// يُنفَّذ بعد تأكيد المستخدم الحذف.
  final VoidCallback onRemove;

  /// عنوان نافذة التأكيد.
  final String title;

  /// نص نافذة التأكيد.
  final String message;

  final double iconSize;
  final double padding;

  /// عند التعطيل يُحذف مباشرة دون نافذة تأكيد.
  final bool confirm;

  Future<void> _handleTap(BuildContext context) async {
    if (!confirm) {
      onRemove();
      return;
    }
    final confirmed = await confirmImageRemoval(
      context,
      title: title,
      message: message,
    );
    if (confirmed) onRemove();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _handleTap(context),
        customBorder: const CircleBorder(),
        child: Semantics(
          button: true,
          label: 'حذف الصورة',
          child: Container(
            padding: EdgeInsets.all(padding),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.62),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.92),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 6,
                ),
              ],
            ),
            child: Icon(
              Icons.close_rounded,
              color: Colors.white,
              size: iconSize,
            ),
          ),
        ),
      ),
    );
  }
}

/// يلتف حول أي حقل صورة ويضيف زر حذف فوقه عند وجود صورة مرفوعة.
///
/// يفيد الحقول الجاهزة (Picker) التي لا نريد تعديل بنيتها الداخلية.
class RemovableImageField extends StatelessWidget {
  const RemovableImageField({
    super.key,
    required this.imageRef,
    required this.onRemove,
    required this.child,
    this.alignment = Alignment.topLeft,
    this.title = 'حذف الصورة المرفوعة؟',
    this.message = 'سيتم إزالة الصورة الحالية ويمكنك اختيار صورة أخرى.',
    this.iconSize = 16,
    this.inset = 8,
    this.confirm = true,
  });

  /// مرجع الصورة الحالي — يظهر الزر فقط عند وجود قيمة فعلية.
  final String? imageRef;

  final VoidCallback onRemove;
  final Widget child;
  final Alignment alignment;
  final String title;
  final String message;
  final double iconSize;
  final double inset;
  final bool confirm;

  bool get _hasImage => (imageRef?.trim().isNotEmpty ?? false);

  @override
  Widget build(BuildContext context) {
    if (!_hasImage) return child;

    final isTop = alignment.y < 0;
    final isLeft = alignment.x < 0;

    return Stack(
      children: [
        child,
        Positioned(
          top: isTop ? inset : null,
          bottom: isTop ? null : inset,
          left: isLeft ? inset : null,
          right: isLeft ? null : inset,
          child: ImageRemoveButton(
            onRemove: onRemove,
            title: title,
            message: message,
            iconSize: iconSize,
            confirm: confirm,
          ),
        ),
      ],
    );
  }
}

/// نافذة تأكيد حذف الصورة — ترجع [true] عند تأكيد الحذف.
Future<bool> confirmImageRemoval(
  BuildContext context, {
  String title = 'حذف الصورة المرفوعة؟',
  String message = 'سيتم إزالة الصورة الحالية ويمكنك اختيار صورة أخرى.',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(
        title,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w800,
          fontSize: 17,
        ),
      ),
      content: Text(
        message,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 14,
          height: 1.5,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text(
            'إلغاء',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
              color: Colors.grey,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text(
            'حذف الصورة',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              color: Color(0xFFC62828),
            ),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
