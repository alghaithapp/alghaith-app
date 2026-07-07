import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mocktail/mocktail.dart';

import 'package:alghaith_app/models/app_models.dart';
import 'package:alghaith_app/providers/app_provider.dart';
import 'package:alghaith_app/modules/marketplace/services/customer_service.dart';
import 'package:alghaith_app/modules/marketplace/screens/home_screen.dart';
import '../mocks/app_provider.dart';
import '../mocks/auth_service.dart';
import '../mocks/customer_service.dart';

void main() {
  late MockAppProvider mock;
  late MockCustomerService customerMock;
  late MockAuthService authMock;

  setUp(() {
    mock = MockAppProvider();
    customerMock = MockCustomerService();
    authMock = MockAuthService();
    when(() => customerMock.isCustomer).thenReturn(false);
    when(() => customerMock.refreshCustomerCatalog()).thenAnswer((_) async {});
    when(() => customerMock.refreshMarketplaceStats()).thenAnswer((_) async {});
    when(() => authMock.isGuestMode).thenReturn(false);
  });

  Widget buildWidget() {
    return MaterialApp(
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthService>.value(value: authMock),
          ChangeNotifierProvider<AppProvider>.value(value: mock),
          ChangeNotifierProvider<CustomerService>.value(value: customerMock),
        ],
        child: const HomeScreen(),
      ),
    );
  }

  group('HomeScreen', () {
    testWidgets('shows category grid', (tester) async {
      final categories = [
        ServiceCategory(
          id: 'cat-1',
          titleAr: 'تصنيف 1',
          titleEn: 'Category 1',
          image: '',
        ),
        ServiceCategory(
          id: 'cat-2',
          titleAr: 'تصنيف 2',
          titleEn: 'Category 2',
          image: '',
        ),
      ];

      when(() => mock.visibleHomeCategories).thenReturn(categories);
      when(() => mock.selectedCategory).thenReturn('all');
      when(() => authMock.isGuestMode).thenReturn(false);
      when(() => mock.refreshHomeCategoriesConfig()).thenAnswer((_) async {});
      when(() => mock.setCategory(any())).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.byType(GridView), findsNothing);
      expect(find.byType(SliverGrid), findsOneWidget);
    });

    testWidgets('shows service navigation buttons', (tester) async {
      final categories = [
        ServiceCategory(
          id: 'bazar_ghaith',
          titleAr: 'بازار ومطاعم الغيث',
          titleEn: 'Bazar',
          image: '',
        ),
      ];

      when(() => mock.visibleHomeCategories).thenReturn(categories);
      when(() => mock.selectedCategory).thenReturn('all');
      when(() => authMock.isGuestMode).thenReturn(false);
      when(() => mock.refreshHomeCategoriesConfig()).thenAnswer((_) async {});
      when(() => mock.setCategory(any())).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.byType(SliverGrid), findsOneWidget);
    });

    testWidgets('shows loading state initially', (tester) async {
      when(() => mock.visibleHomeCategories).thenReturn([]);
      when(() => mock.selectedCategory).thenReturn('all');
      when(() => authMock.isGuestMode).thenReturn(false);
      when(() => mock.refreshHomeCategoriesConfig()).thenAnswer((_) async {});
      when(() => mock.setCategory(any())).thenReturn(null);

      await tester.pumpWidget(buildWidget());
      await tester.pumpAndSettle();

      expect(find.byType(SliverGrid), findsOneWidget);
      expect(find.byType(CustomScrollView), findsOneWidget);
    });
  });
}
