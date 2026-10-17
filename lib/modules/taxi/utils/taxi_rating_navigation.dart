import 'package:flutter/material.dart';

import '../models/taxi_request.dart';
import '../screens/customer/taxi_rating_screen.dart';

/// فتح شاشة التقييم مرة واحدة لكل رحلة.
class TaxiRatingNavigation {
  static String? _openForRequestId;
  static Future<void>? _openFuture;

  static Future<void> openIfNeeded(
    BuildContext context,
    TaxiRequest request,
  ) async {
    final id = request.id.trim();
    if (id.isEmpty) return;
    if (_openForRequestId == id) {
      await _openFuture;
      return;
    }
    _openForRequestId = id;

    try {
      _openFuture = Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => TaxiRatingScreen(request: request),
          fullscreenDialog: true,
        ),
      );
      await _openFuture;
    } finally {
      if (_openForRequestId == id) {
        _openForRequestId = null;
        _openFuture = null;
      }
    }
  }
}
