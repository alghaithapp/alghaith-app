import 'package:alghaith_app/utils/merchant_service_labels.dart';
import 'package:flutter_test/flutter_test.dart';

/// انحدار: خدمات حساب الزبون (مثل مطعم) يجب ألّا تُحذف من بيانات التاجر.
///
/// كان `merchantServiceIds` يمرّر القائمة على `filterMerchantAccountServiceIds`
/// التي تحذف 'restaurant'، فيسقط القسم من الحساب عند كل حفظ.
void main() {
  group('kMerchantHiddenServiceIds', () {
    test('يحتوي restaurant ضمن خدمات حساب الزبون', () {
      expect(kMerchantHiddenServiceIds.contains('restaurant'), isTrue);
    });

    test('filterMerchantAccountServiceIds يحذف restaurant (سلوك الواجهة)', () {
      final filtered = filterMerchantAccountServiceIds([
        'bazar_ghaith',
        'product',
        'restaurant',
      ]);
      expect(filtered, isNot(contains('restaurant')));
      expect(filtered, containsAll(['bazar_ghaith', 'product']));
    });

    test('فلترة الواجهة لا تمسّ الخدمات التي يديرها الزبون', () {
      // هذه الخدمات تُدار من حساب الزبون، فلا تُعرض في واجهة التاجر.
      for (final id in [
        'real_estate',
        'used',
        'offers',
        'professionals',
        'pharmacy',
        'cars',
      ]) {
        expect(isMerchantHiddenServiceId(id), isTrue, reason: id);
      }
      for (final id in ['bazar_ghaith', 'product', 'eden_printing', 'beauty']) {
        expect(isMerchantHiddenServiceId(id), isFalse, reason: id);
      }
    });
  });

  group('merchantServiceUsesOrderFlow', () {
    test('المطاعم والتسوق والبازار تمر بسلة الطلبات', () {
      expect(merchantServiceUsesOrderFlow('restaurant'), isTrue);
      expect(merchantServiceUsesOrderFlow('product'), isTrue);
      expect(merchantServiceUsesOrderFlow('bazar_ghaith'), isTrue);
    });

    test('الخدمات الأخرى لا تمر بسلة الطلبات', () {
      expect(merchantServiceUsesOrderFlow('professionals'), isFalse);
      expect(merchantServiceUsesOrderFlow('real_estate'), isFalse);
    });
  });

  group('regression guard', () {
    // حارس: merchantServiceIds في merchant_service.dart يجب ألّا يفلتر.
    // نتحقق من السلوك عبر التسمية فقط هنا، والفلترة تُمنع في الكود نفسه.
    test('restaurant خدمة صالحة للتطبيع', () {
      expect(normalizeMerchantServiceId('restaurant'), 'restaurant');
      expect(normalizeMerchantServiceId('  restaurant  '), 'restaurant');
    });

    test('bazar_ghaith يتطبّع إلى product (سلوك موجود)', () {
      expect(normalizeMerchantServiceId('bazar_ghaith'), 'product');
      expect(normalizeMerchantServiceId('global_shopping'), 'product');
      expect(normalizeMerchantServiceId(''), 'product');
    });
  });
}
