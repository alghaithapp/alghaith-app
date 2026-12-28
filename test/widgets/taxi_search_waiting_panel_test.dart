import 'package:alghaith_app/modules/taxi/models/taxi_request.dart';
import 'package:alghaith_app/modules/taxi/widgets/taxi_search_waiting_panel.dart';
import 'package:alghaith_app/services/feature_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('waiting panel shows the count for the current search radius',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'feature_flags_cache_v2': '{"expanding_taxi_search_enabled":true}',
      'feature_flags_cached_at_v2': DateTime.now().millisecondsSinceEpoch,
    });
    await FeatureConfig().load();

    Future<void> showPanel(int elapsedSeconds) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TaxiSearchWaitingPanel(
            headline: 'البحث عن كابتن',
            subtitle: 'جارٍ البحث',
            fare: 5000,
            bumpCount: 0,
            bumpStep: 1000,
            nearbyCounts: const {2: 2, 4: 4, 6: 5, 8: 6, 10: 7},
            secondsLeft: 300 - elapsedSeconds,
            searchTimeoutSeconds: 300,
            progressColor: Colors.green,
            timerLabel: '05:00',
            pickup: '',
            dropoff: '',
            isOpenTrip: false,
            createdAt: DateTime.now().subtract(Duration(seconds: elapsedSeconds)),
            taxiType: TaxiType.economic,
          ),
        ),
      ));
    }

    await showPanel(1);
    expect(find.text('تم العثور على 2 كابتن قريب'), findsOneWidget);
    expect(find.textContaining('نطاق 2 كم'), findsOneWidget);

    await showPanel(20);
    expect(find.text('تم العثور على 4 كابتن قريب'), findsOneWidget);
    expect(find.textContaining('نطاق 4 كم'), findsOneWidget);

    await showPanel(65);
    expect(find.text('تم العثور على 7 كابتن قريب'), findsOneWidget);
    expect(find.textContaining('نطاق 10 كم'), findsOneWidget);
  });
}
