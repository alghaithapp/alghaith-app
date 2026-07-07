import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mocktail/mocktail.dart';

import 'package:alghaith_app/models/app_models.dart';
import 'package:alghaith_app/providers/app_provider.dart';
import 'package:alghaith_app/modules/marketplace/services/customer_checkout_service.dart';
import 'package:alghaith_app/modules/marketplace/services/customer_service.dart';
import 'package:alghaith_app/modules/marketplace/screens/cart_screen.dart';
import 'package:alghaith_app/utils/extensions.dart';
import '../mocks/app_provider.dart';
import '../mocks/customer_checkout_service.dart';
import '../mocks/customer_service.dart';

void main() {
  late MockAppProvider mock;
  late MockCustomerCheckoutService checkoutMock;
  late MockCustomerService customerMock;

  setUp(() {
    mock = MockAppProvider();
    checkoutMock = MockCustomerCheckoutService();
    customerMock = MockCustomerService();
  });

  Widget buildWidget() {
    return MaterialApp(
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: mock),
          ChangeNotifierProvider<CustomerCheckoutService>.value(
            value: checkoutMock,
          ),
          ChangeNotifierProvider<CustomerService>.value(value: customerMock),
        ],
        child: const CartScreen(),
      ),
    );
  }

  void stubCustomerDefaults() {
    when(() => customerMock.customerAddress).thenReturn('');
    when(() => customerMock.customerLatitude).thenReturn(null);
    when(() => customerMock.customerLongitude).thenReturn(null);
    when(() => customerMock.isFavoriteId(any())).thenReturn(false);
  }

  group('CartScreen', () {
    testWidgets('shows empty cart message when no items', (tester) async {
      when(() => checkoutMock.cart).thenReturn([]);
      when(() => checkoutMock.cartTotal).thenReturn(0);
      when(() => checkoutMock.cartPromoDiscountIqd).thenReturn(0);
      stubCustomerDefaults();
      when(() => mock.goToCustomerHomeTab()).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('سلتك فارغة حالياً'), findsOneWidget);
    });

    testWidgets('shows cart items when items exist', (tester) async {
      final cartItem = CartItem(
        id: '1',
        nameAr: 'منتج اختبار',
        nameEn: 'Test Item',
        price: 5000,
        count: 2,
        image: '',
        category: 'product',
      );

      when(() => checkoutMock.cart).thenReturn([cartItem]);
      when(() => checkoutMock.cartTotal).thenReturn(10000);
      when(() => checkoutMock.cartPromoDiscountIqd).thenReturn(0);
      stubCustomerDefaults();
      when(() => checkoutMock.cartHasMultipleMerchants).thenReturn(false);
      when(() => mock.goToCustomerHomeTab()).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('سلة المشتريات'), findsOneWidget);
      expect(find.text('منتج اختبار'), findsOneWidget);
    });

    testWidgets('shows total price', (tester) async {
      final cartItem = CartItem(
        id: '1',
        nameAr: 'منتج اختبار',
        nameEn: 'Test Item',
        price: 5000,
        count: 2,
        image: '',
        category: 'product',
      );

      when(() => checkoutMock.cart).thenReturn([cartItem]);
      when(() => checkoutMock.cartTotal).thenReturn(10000);
      when(() => checkoutMock.cartPromoDiscountIqd).thenReturn(0);
      stubCustomerDefaults();
      when(() => checkoutMock.cartHasMultipleMerchants).thenReturn(false);
      when(() => mock.goToCustomerHomeTab()).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.textContaining('د.ع'), findsWidgets);
    });

    testWidgets('shows checkout button', (tester) async {
      final cartItem = CartItem(
        id: '1',
        nameAr: 'منتج اختبار',
        nameEn: 'Test Item',
        price: 5000,
        count: 2,
        image: '',
        category: 'product',
      );

      when(() => checkoutMock.cart).thenReturn([cartItem]);
      when(() => checkoutMock.cartTotal).thenReturn(10000);
      when(() => checkoutMock.cartPromoDiscountIqd).thenReturn(0);
      stubCustomerDefaults();
      when(() => checkoutMock.cartHasMultipleMerchants).thenReturn(false);
      when(() => mock.goToCustomerHomeTab()).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('إتمام الطلب'), findsOneWidget);
    });
  });
}
