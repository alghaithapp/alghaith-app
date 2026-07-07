import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:alghaith_app/providers/app_provider.dart';
import 'package:alghaith_app/modules/taxi/models/taxi_request.dart';
import 'package:alghaith_app/modules/taxi/providers/taxi_provider.dart';
import 'package:alghaith_app/modules/taxi/screens/driver/driver_home_screen.dart';
import 'package:alghaith_app/modules/taxi/widgets/taxi_map_widget.dart';

import '../mocks/app_provider.dart';

// Platform channel mock for google_maps_flutter
final _mockGoogleMapsChannel =
    MethodChannel('plugins.flutter.io/google_maps_android');

Widget _buildTestWidget({
  required AppProvider app,
  required TaxiProvider taxi,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppProvider>.value(value: app),
      ChangeNotifierProvider<TaxiProvider>.value(value: taxi),
    ],
    child: MaterialApp(
      home: const DriverHomeScreen(),
    ),
  );
}

TaxiRequest _sampleRequest({int fare = 5000, String statusKey = 'pending'}) {
  return TaxiRequest(
    id: 'req-1',
    requestNumber: 'TX-000001',
    customerName: 'أحمد',
    customerPhone: '07701234567',
    pickupAddress: 'شارع الربيع',
    dropoffAddress: 'شارع النخيل',
    pickupLat: 33.3,
    pickupLng: 44.4,
    dropoffLat: 33.4,
    dropoffLng: 44.5,
    distanceKm: 5.0,
    taxiType: TaxiType.economic,
    fareEconomic: fare,
    fareSuper: fare + 2000,
    fare: fare,
    statusKey: statusKey,
    statusAr: 'قيد الانتظار',
  );
}

void main() {
  late MockAppProvider mockApp;
  late MockTaxiProvider mockTaxi;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_mockGoogleMapsChannel, (call) async {
      return <dynamic, dynamic>{};
    });
  });

  setUp(() {
    mockApp = MockAppProvider();
    mockTaxi = MockTaxiProvider();
    when(() => mockApp.lang).thenReturn('ar');
    when(() => mockApp.hasSelectedLanguage).thenReturn(true);
    when(() => mockApp.isLoggingIn).thenReturn(false);
    when(() => mockApp.setGuestMode()).thenReturn(null);
    when(() => mockApp.driverProfile).thenReturn(const {'name': 'علي'});
    when(() => mockApp.driverRating).thenReturn(0.0);
    when(() => mockApp.driverRatingCount).thenReturn(0);
    when(() => mockTaxi.incomingRequests).thenReturn([]);
    when(() => mockTaxi.requests).thenReturn([]);
    when(() => mockTaxi.todayEarnings).thenReturn(0);
    when(() => mockTaxi.todayDistanceKm).thenReturn(0.0);
    when(() => mockTaxi.loadDriverHistory()).thenAnswer((_) async {});
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_mockGoogleMapsChannel, null);
  });

  group('DriverHomeScreen', () {
    testWidgets('shows driver name in app bar', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(app: mockApp, taxi: mockTaxi),
      );
      await tester.pumpAndSettle();

      expect(find.text('مرحباً، علي'), findsOneWidget);
    });

    testWidgets('shows stats card (trips + earnings)', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(app: mockApp, taxi: mockTaxi),
      );
      await tester.pumpAndSettle();

      expect(find.text('رحلات اليوم'), findsOneWidget);
      expect(find.text('أرباح اليوم'), findsOneWidget);
    });

    testWidgets('shows map widget', (tester) async {
      await tester.pumpWidget(
        _buildTestWidget(app: mockApp, taxi: mockTaxi),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TaxiMapWidget), findsOneWidget);
    });

    testWidgets(
        'shows incoming request card when pending requests exist',
        (tester) async {
      when(() => mockTaxi.incomingRequests).thenReturn([_sampleRequest()]);

      await tester.pumpWidget(
        _buildTestWidget(app: mockApp, taxi: mockTaxi),
      );
      await tester.pumpAndSettle();

      expect(find.text('طلب جديد'), findsOneWidget);
    });

    testWidgets(
        'does NOT show request card when no pending requests',
        (tester) async {
      when(() => mockTaxi.incomingRequests).thenReturn([]);

      await tester.pumpWidget(
        _buildTestWidget(app: mockApp, taxi: mockTaxi),
      );
      await tester.pumpAndSettle();

      expect(find.text('طلب جديد'), findsNothing);
    });
  });
}
