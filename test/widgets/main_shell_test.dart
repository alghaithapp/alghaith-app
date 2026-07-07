import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:alghaith_app/modules/admin/services/admin_service.dart';
import 'package:alghaith_app/modules/auth/services/auth_service.dart';
import 'package:alghaith_app/providers/app_provider.dart';
import 'package:alghaith_app/providers/app_shell_provider.dart';
import 'package:alghaith_app/modules/marketplace/services/customer_checkout_service.dart';
import 'package:alghaith_app/modules/marketplace/services/customer_service.dart';
import 'package:alghaith_app/modules/merchant/services/merchant_service.dart';
import 'package:alghaith_app/widgets/main_shell.dart';

import '../mocks/admin_service.dart';
import '../mocks/app_provider.dart';
import '../mocks/app_shell_provider.dart';
import '../mocks/auth_service.dart';
import '../mocks/customer_checkout_service.dart';
import '../mocks/merchant_service.dart';
import '../mocks/customer_service.dart';

Widget _buildTestWidget(
  AppProvider mock,
  AppShellProvider shellMock,
  CustomerService customerMock,
  AuthService authMock,
  CustomerCheckoutService checkoutMock,
  AdminService adminMock,
  MerchantService merchantMock,
) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthService>.value(value: authMock),
      ChangeNotifierProvider<AppProvider>.value(value: mock),
      ChangeNotifierProvider<AppShellProvider>.value(value: shellMock),
      ChangeNotifierProvider<CustomerService>.value(value: customerMock),
      ChangeNotifierProvider<CustomerCheckoutService>.value(value: checkoutMock),
      ChangeNotifierProvider<AdminService>.value(value: adminMock),
      ChangeNotifierProvider<MerchantService>.value(value: merchantMock),
    ],
    child: MaterialApp(
      home: const MainShell(),
    ),
  );
}

void main() {
  late MockAppProvider mock;
  late MockAppShellProvider shellMock;
  late MockCustomerService customerMock;
  late MockAuthService authMock;
  late MockCustomerCheckoutService checkoutMock;
  late MockAdminService adminMock;
  late MockMerchantService merchantMock;

  setUp(() {
    mock = MockAppProvider();
    shellMock = MockAppShellProvider();
    customerMock = MockCustomerService();
    authMock = MockAuthService();
    checkoutMock = MockCustomerCheckoutService();
    adminMock = MockAdminService();
    merchantMock = MockMerchantService();

    when(() => shellMock.inAppAlertsEnabled).thenReturn(false);
    when(() => shellMock.unreadNotificationCount).thenReturn(0);
    when(() => shellMock.takePendingMainTab()).thenReturn(null);
    when(() => shellMock.takePendingOrderId(any())).thenReturn(null);
    when(() => shellMock.markNotificationsReadForOrder(
          any(), any(),
        )).thenReturn(null);
    when(() => shellMock.addListener(any())).thenReturn(null);
    when(() => shellMock.removeListener(any())).thenReturn(null);

    when(() => checkoutMock.cartCount).thenReturn(0);
    when(() => checkoutMock.cart).thenReturn([]);
    when(() => checkoutMock.cartTotal).thenReturn(0);
    when(() => checkoutMock.cartPromoDiscountIqd).thenReturn(0);
    when(() => checkoutMock.cartHasMultipleMerchants).thenReturn(false);
    when(() => checkoutMock.appliedCartPromo).thenReturn(null);
    when(() => checkoutMock.customerActiveOrdersCount).thenReturn(0);
    when(() => checkoutMock.orders).thenReturn([]);
    when(() => checkoutMock.refreshOrders()).thenAnswer((_) async {});
    when(() => checkoutMock.tickNotificationTimers()).thenReturn(null);
    when(() => checkoutMock.resetHomeCategory()).thenReturn(null);

    when(() => adminMock.visibleHomeCategories).thenReturn([]);
    when(() => adminMock.refreshHomeCategoriesConfig()).thenAnswer((_) async {});

    when(() => merchantMock.isMerchant).thenReturn(false);

    when(() => authMock.authPhone).thenReturn(null);
    when(() => authMock.isLoggingIn).thenReturn(false);
    when(() => authMock.isGuestMode).thenReturn(true);
    when(() => customerMock.isCustomer).thenReturn(true);
    when(() => customerMock.refreshCustomerCatalog()).thenAnswer((_) async {});
    when(() => customerMock.refreshMarketplaceStats()).thenAnswer((_) async {});
    when(() => mock.items).thenReturn([]);
    when(() => authMock.hasPhoneSession).thenReturn(false);
    when(() => mock.setGuestMode()).thenReturn(null);
  });

  group('MainShell', () {
    testWidgets('shows 5 bottom navigation tabs', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(
          mock, shellMock, customerMock, authMock, checkoutMock, adminMock,
          merchantMock,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('الرئيسية'), findsOneWidget);
      expect(find.text('المفضلة'), findsOneWidget);
      expect(find.text('طلباتي'), findsOneWidget);
      expect(find.text('حسابي'), findsOneWidget);

      expect(find.byIcon(CupertinoIcons.shopping_cart), findsAny);
    });

    testWidgets('highlights home tab by default', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(
          mock, shellMock, customerMock, authMock, checkoutMock, adminMock,
          merchantMock,
        ),
      );
      await tester.pumpAndSettle();

      final homeText = tester.widget<Text>(find.text('الرئيسية'));
      expect(homeText.style?.fontWeight, FontWeight.bold);
    });

    testWidgets('switches content on tab tap', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(
          mock, shellMock, customerMock, authMock, checkoutMock, adminMock,
          merchantMock,
        ),
      );
      await tester.pumpAndSettle();

      final homeText = tester.widget<Text>(find.text('الرئيسية'));
      expect(homeText.style?.fontWeight, FontWeight.bold);

      await tester.tap(find.text('المفضلة'));
      await tester.pumpAndSettle();

      final homeTextAfter = tester.widget<Text>(find.text('الرئيسية'));
      expect(homeTextAfter.style?.fontWeight, equals(FontWeight.normal));
    });

    testWidgets('shows cart badge when cart has items', (tester) async {
      when(() => checkoutMock.cartCount).thenReturn(3);

      await tester.pumpWidget(
        _buildTestWidget(
          mock, shellMock, customerMock, authMock, checkoutMock, adminMock,
          merchantMock,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('shows orders badge when there are active orders',
        (tester) async {
      when(() => checkoutMock.customerActiveOrdersCount).thenReturn(2);

      await tester.pumpWidget(
        _buildTestWidget(
          mock, shellMock, customerMock, authMock, checkoutMock, adminMock,
          merchantMock,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2'), findsOneWidget);
    });
  });
}
