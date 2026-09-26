import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alghaith_app/widgets/image_remove_button.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 220, height: 160, child: child),
        ),
      ),
    );
  }

  const imageRef = 'https://cdn.example.com/media/1/original.webp';

  group('RemovableImageField', () {
    testWidgets('لا يعرض زر الحذف عند عدم وجود صورة', (tester) async {
      await tester.pumpWidget(
        wrap(
          RemovableImageField(
            imageRef: null,
            onRemove: () {},
            child: const ColoredBox(color: Colors.grey),
          ),
        ),
      );

      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });

    testWidgets('لا يعرض زر الحذف عند تمرير قيمة فارغة', (tester) async {
      await tester.pumpWidget(
        wrap(
          RemovableImageField(
            imageRef: '   ',
            onRemove: () {},
            child: const ColoredBox(color: Colors.grey),
          ),
        ),
      );

      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });

    testWidgets('يحذف الصورة بعد تأكيد المستخدم', (tester) async {
      var removed = 0;

      await tester.pumpWidget(
        wrap(
          RemovableImageField(
            imageRef: imageRef,
            onRemove: () => removed++,
            child: const ColoredBox(color: Colors.grey),
          ),
        ),
      );

      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('حذف الصورة المرفوعة؟'), findsOneWidget);
      expect(removed, 0);

      await tester.tap(find.text('حذف الصورة'));
      await tester.pumpAndSettle();

      expect(removed, 1);
    });

    testWidgets('لا يحذف الصورة عند الإلغاء', (tester) async {
      var removed = 0;

      await tester.pumpWidget(
        wrap(
          RemovableImageField(
            imageRef: imageRef,
            onRemove: () => removed++,
            child: const ColoredBox(color: Colors.grey),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      expect(removed, 0);
      expect(find.text('حذف الصورة المرفوعة؟'), findsNothing);
    });

    testWidgets('نقر زر الحذف لا يفتح حقل الصورة خلفه', (tester) async {
      var picked = 0;
      var removed = 0;

      await tester.pumpWidget(
        wrap(
          RemovableImageField(
            imageRef: imageRef,
            onRemove: () => removed++,
            child: Material(
              color: Colors.white,
              child: InkWell(
                onTap: () => picked++,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(picked, 0);

      await tester.tap(find.text('حذف الصورة'));
      await tester.pumpAndSettle();

      expect(removed, 1);
      expect(picked, 0);
    });
  });

  group('ImageRemoveButton', () {
    testWidgets('يحذف مباشرة عند تعطيل التأكيد', (tester) async {
      var removed = 0;

      await tester.pumpWidget(
        wrap(
          ImageRemoveButton(onRemove: () => removed++, confirm: false),
        ),
      );

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(removed, 1);
      expect(find.text('حذف الصورة المرفوعة؟'), findsNothing);
    });
  });
}
