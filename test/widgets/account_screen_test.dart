import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mocktail/mocktail.dart';

import 'package:alghaith_app/providers/app_provider.dart';
import 'package:alghaith_app/providers/app_shell_provider.dart';
import 'package:alghaith_app/modules/marketplace/services/customer_service.dart';
import 'package:alghaith_app/modules/common/screens/account_screen.dart';
import 'package:alghaith_app/modules/auth/screens/guest_account_view.dart';
import 'package:alghaith_app/modules/common/screens/customer_account_view.dart';
import 'package:alghaith_app/utils/merchant_service_labels.dart';
import '../mocks/app_shell_provider.dart';
import '../mocks/app_provider.dart';
import '../mocks/customer_service.dart';

void main() {
  late MockAppProvider mock;
  late MockCustomerService customerMock;
  late MockAppShellProvider shellMock;

  setUp(() {
    mock = MockAppProvider();
    customerMock = MockCustomerService();
    shellMock = MockAppShellProvider();
    when(() => shellMock.unreadNotificationCount).thenReturn(0);
  });

  Widget buildWidget() {
    return MaterialApp(
      home: Material(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<AppProvider>.value(value: mock),
            ChangeNotifierProvider<AppShellProvider>.value(value: shellMock),
            ChangeNotifierProvider<CustomerService>.value(value: customerMock),
          ],
          child: const AccountScreen(),
        ),
      ),
    );
  }

  group('AccountScreen', () {
    testWidgets('shows login prompt for guest users', (tester) async {
      when(() => mock.isGuestMode).thenReturn(true);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.byType(GuestAccountView), findsOneWidget);
      expect(find.text('سجل دخولك الآن'), findsOneWidget);
    });

    testWidgets('shows account info for logged in customer', (tester) async {
      when(() => mock.isGuestMode).thenReturn(false);
      when(() => mock.isMerchant).thenReturn(false);
      when(() => mock.authPhone).thenReturn('07700000000');
      when(() => mock.hasAdminAccess).thenReturn(false);
      when(() => mock.resetAll()).thenReturn(null);
      when(() => mock.isLoadingAccountFromServer).thenReturn(false);
      when(() => customerMock.customerName).thenReturn('مستخدم الغيث');
      when(() => customerMock.customerPhone).thenReturn('07700000000');
      when(() => customerMock.customerAvatarBase64).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.byType(CustomerAccountView), findsOneWidget);
      expect(find.text('تبديل بين الحسابات'), findsOneWidget);
    });

    testWidgets('shows role switch button', (tester) async {
      final labels = merchantServiceLabels('product');

      when(() => mock.isGuestMode).thenReturn(false);
      when(() => mock.isMerchant).thenReturn(true);
      when(() => mock.merchantStoreName).thenReturn('متجر الغيث');
      when(() => mock.isMerchantStoreOpen).thenReturn(true);
      when(() => mock.merchantActiveLabels).thenReturn(labels);
      when(() => mock.merchantActiveServiceId).thenReturn('product');
      when(() => mock.merchantProfileImageBase64).thenReturn(null);
      when(() => mock.merchantWorkSampleImagesBase64).thenReturn([]);
      when(() => mock.merchantDescription).thenReturn('');
      when(() => mock.hasAdminAccess).thenReturn(false);
      when(() => mock.totalSales).thenReturn(0);
      when(() => mock.merchantOrdersCount).thenReturn(0);
      when(() => mock.merchantProductCount).thenReturn(0);
      when(() => mock.merchantPhone).thenReturn('');
      when(() => mock.merchantWhatsApp).thenReturn('');
      when(() => mock.merchantAddress).thenReturn('');
      when(() => mock.merchantOpenTime).thenReturn('');
      when(() => mock.merchantCloseTime).thenReturn('');
      when(() => mock.merchantDeliveryFee).thenReturn(0);
      when(() => mock.merchantServiceIds).thenReturn([]);
      when(() => mock.merchantLabels).thenReturn(labels);
      when(() => mock.resetAll()).thenReturn(null);
      when(() => mock.toggleMerchantOpenStatus()).thenAnswer((_) async {});

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.text('تبديل بين الحسابات'), findsOneWidget);
    });
  });
}
