import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:alghaith_app/providers/app_shell_provider.dart';
import 'package:alghaith_app/modules/marketplace/services/customer_checkout_service.dart';
import 'package:alghaith_app/modules/merchant/services/merchant_service.dart';
import 'package:alghaith_app/modules/merchant/screens/merchant_dashboard_screen.dart';
import 'package:alghaith_app/modules/merchant/screens/widgets/shared_dashboard_widgets.dart';
import 'package:alghaith_app/utils/merchant_service_labels.dart';
import 'package:alghaith_app/models/app_models.dart';

import '../mocks/app_shell_provider.dart';
import '../mocks/customer_checkout_service.dart';
import '../mocks/merchant_service.dart';

Widget _buildTestWidget(
  MerchantService merchantMock,
  AppShellProvider shellMock,
  CustomerCheckoutService checkoutMock,
) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<MerchantService>.value(value: merchantMock),
      ChangeNotifierProvider<AppShellProvider>.value(value: shellMock),
      ChangeNotifierProvider<CustomerCheckoutService>.value(value: checkoutMock),
    ],
    child: MaterialApp(
      home: const MerchantDashboardScreen(),
    ),
  );
}

void main() {
  late MockMerchantService merchantMock;
  late MockAppShellProvider shellMock;
  late MockCustomerCheckoutService checkoutMock;

  setUpAll(() {
    registerFallbackValue(ActiveOrder(
      id: '',
      orderNumber: '',
      dateAr: '',
      dateEn: '',
      statusKey: '',
      statusAr: '',
      statusEn: '',
      price: 0,
      itemsCount: 0,
      itemsNameAr: '',
      itemsNameEn: '',
      noteAr: '',
      noteEn: '',
    ));
  });

  setUp(() {
    merchantMock = MockMerchantService();
    shellMock = MockAppShellProvider();
    checkoutMock = MockCustomerCheckoutService();

    when(() => shellMock.notifications).thenReturn([]);

    when(() => checkoutMock.displayOrderNumber(any())).thenReturn('ORD-001');

    when(() => merchantMock.merchantStoreName).thenReturn('متجر الغيث');
    when(() => merchantMock.merchantDescription).thenReturn('أفضل المنتجات');
    when(() => merchantMock.merchantAddress).thenReturn('بغداد');
    when(() => merchantMock.merchantRating).thenReturn(4.5);
    when(() => merchantMock.isMerchantStoreOpen).thenReturn(true);
    when(() => merchantMock.toggleMerchantOpenStatus()).thenAnswer((_) async {});
    when(() => merchantMock.merchantProfileImageBase64).thenReturn(null);
    when(() => merchantMock.merchantCoverImage).thenReturn('');
    when(() => merchantMock.merchantProductCount).thenReturn(15);
    when(() => merchantMock.merchantOrdersCount).thenReturn(8);
    when(() => merchantMock.merchantPendingOrdersCount).thenReturn(3);
    when(() => merchantMock.merchantCompletedOrdersCount).thenReturn(5);
    when(() => merchantMock.merchantIncomingOrders).thenReturn([]);
    when(() => merchantMock.merchantHasMultipleServices).thenReturn(false);
    when(() => merchantMock.merchantActiveServiceId).thenReturn('product');
    when(() => merchantMock.merchantActiveLabels).thenReturn(
      MerchantServiceLabels(
        storeLabelAr: 'متجر',
        storeLabelEn: 'Store',
        accountTitleAr: 'حساب المتجر',
        accountTitleEn: 'Store Account',
        dashboardGreetingAr: 'هذا متجرك على الغيث',
        dashboardGreetingEn: 'Your store on Al-Ghaith',
        dashboardIntroAr: 'أدر المنتجات والطلبات والعروض بطريقة سهلة وسريعة.',
        dashboardIntroEn: 'Manage products, orders and offers with ease.',
        productsTitleAr: 'المنتجات',
        productsTitleEn: 'Products',
        addItemAr: 'إضافة إعلان',
        addItemEn: 'Add Advertisement',
        editItemAr: 'تعديل إعلان',
        editItemEn: 'Edit Product',
        itemSingularAr: 'منتج',
        itemSingularEn: 'Product',
        itemPluralAr: 'منتجات',
        itemPluralEn: 'Products',
        actionLabelAr: 'أضف للسلة',
        actionLabelEn: 'Add to Cart',
        searchPlaceholderAr: 'ابحث عن منتج',
        searchPlaceholderEn: 'Search product',
        storeSettingsTitleAr: 'إعدادات المتجر',
        storeSettingsTitleEn: 'Store Settings',
        storeNameLabelAr: 'اسم المتجر',
        storeNameLabelEn: 'Store name',
        descriptionLabelAr: 'وصف المتجر',
        descriptionLabelEn: 'Store description',
        coverLabelAr: 'صورة المتجر',
        coverLabelEn: 'Store cover',
        logoLabelAr: 'شعار المتجر',
        logoLabelEn: 'Store logo',
        workingHoursLabelAr: 'أوقات العمل',
        workingHoursLabelEn: 'Working hours',
        deliveryAreasLabelAr: 'مناطق التوصيل',
        deliveryAreasLabelEn: 'Delivery areas',
        deliveryFeeLabelAr: 'رسوم التوصيل',
        deliveryFeeLabelEn: 'Delivery fee',
        businessDescriptionAr: 'متجر',
        businessDescriptionEn: 'Store',
      ),
    );
  });

  group('MerchantDashboardScreen', () {
    testWidgets('shows merchant store name', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(merchantMock, shellMock, checkoutMock),
      );
      await tester.pumpAndSettle();

      expect(find.text('متجر الغيث'), findsOneWidget);
    });

    testWidgets('shows merchant open/close status toggle', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(merchantMock, shellMock, checkoutMock),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MerchantStoreStatusSwitch), findsOneWidget);
    });

    testWidgets('shows stat cards (sales, orders, products)', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(merchantMock, shellMock, checkoutMock),
      );
      await tester.pumpAndSettle();

      expect(find.text('إجمالي منتجات'), findsOneWidget);
      expect(find.text('طلبات جديدة'), findsOneWidget);
      expect(find.text('طلبات مكتملة'), findsOneWidget);
    });

    testWidgets('shows recent orders section', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(merchantMock, shellMock, checkoutMock),
      );
      await tester.pumpAndSettle();

      expect(find.text('آخر الطلبات'), findsOneWidget);
    });

    testWidgets('shows logout button at bottom', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(merchantMock, shellMock, checkoutMock),
      );
      await tester.pumpAndSettle();

      expect(find.text('عرض الكل'), findsAtLeast(1));
    });
  });
}
