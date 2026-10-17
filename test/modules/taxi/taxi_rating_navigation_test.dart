import 'package:alghaith_app/modules/taxi/models/taxi_request.dart';
import 'package:alghaith_app/modules/taxi/screens/customer/taxi_rating_screen.dart';
import 'package:alghaith_app/modules/taxi/utils/taxi_rating_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('duplicate rating prompts wait until the rating route closes',
      (tester) async {
    late BuildContext homeContext;
    late BuildContext trackingContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            homeContext = context;
            return const Scaffold(body: Text('Taxi home'));
          },
        ),
      ),
    );
    Navigator.of(homeContext).push<void>(
      MaterialPageRoute<void>(
        builder: (context) {
          trackingContext = context;
          return const Scaffold(body: Text('Waiting for captain'));
        },
      ),
    );
    await tester.pumpAndSettle();

    const request = TaxiRequest(
      id: 'completed-trip',
      requestNumber: 'TX-1',
      pickupAddress: 'Pickup',
      dropoffAddress: 'Dropoff',
      statusKey: 'completed',
    );
    var firstReturned = false;
    var secondReturned = false;
    var trackingRouteCurrentAfterRating = false;
    final first = TaxiRatingNavigation.openIfNeeded(homeContext, request)
        .then((_) => firstReturned = true);
    await tester.pumpAndSettle();
    expect(find.byType(TaxiRatingScreen), findsOneWidget);

    final second = TaxiRatingNavigation.openIfNeeded(trackingContext, request)
        .then((_) async {
      secondReturned = true;
      trackingRouteCurrentAfterRating =
          ModalRoute.of(trackingContext)?.isCurrent == true;
      if (trackingRouteCurrentAfterRating) {
        await Navigator.of(trackingContext).maybePop();
      }
    });
    await tester.pump();
    expect(firstReturned, isFalse);
    expect(secondReturned, isFalse);

    Navigator.of(homeContext).pop();
    await tester.pumpAndSettle();
    await Future.wait([first, second]);
    expect(firstReturned, isTrue);
    expect(secondReturned, isTrue);
    expect(trackingRouteCurrentAfterRating, isTrue);
    expect(find.byType(TaxiRatingScreen), findsNothing);
    expect(find.text('Taxi home'), findsOneWidget);
  });
}
