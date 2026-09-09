import 'package:latlong2/latlong.dart';

/// نتيجة تحليل رابط موقع (geo / خرائط Google / Apple).
class SharedLocationParseResult {
  final double lat;
  final double lng;
  final String? label;

  const SharedLocationParseResult({
    required this.lat,
    required this.lng,
    this.label,
  });

  LatLng get coord => LatLng(lat, lng);

  bool get isValid =>
      lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180 &&
      !(lat == 0 && lng == 0);
}

/// يحلّل روابط الموقع الشائعة من واتساب والخرائط.
class SharedLocationUriParser {
  const SharedLocationUriParser._();

  static final _coordPair = RegExp(
    r'(-?\d{1,3}(?:\.\d+)?)\s*,\s*(-?\d{1,3}(?:\.\d+)?)',
  );
  static final _atCoord = RegExp(
    r'@(-?\d{1,3}(?:\.\d+)?),(-?\d{1,3}(?:\.\d+)?)',
  );
  static final _llQuery = RegExp(
    r'[?&]ll=(-?\d{1,3}(?:\.\d+)?),(-?\d{1,3}(?:\.\d+)?)',
    caseSensitive: false,
  );
  static final _qQuery = RegExp(
    r'[?&](?:q|query|destination)=([^&]+)',
    caseSensitive: false,
  );

  static SharedLocationParseResult? parse(String? raw) {
    if (raw == null) return null;
    final input = raw.trim();
    if (input.isEmpty) return null;

    final geo = _parseGeo(input);
    if (geo != null) return geo;

    final at = _atCoord.firstMatch(input);
    if (at != null) {
      return _fromPair(at.group(1), at.group(2));
    }

    final ll = _llQuery.firstMatch(input);
    if (ll != null) {
      return _fromPair(ll.group(1), ll.group(2));
    }

    final q = _qQuery.firstMatch(input);
    if (q != null) {
      final decoded = Uri.decodeComponent(q.group(1) ?? '').replaceAll('+', ' ');
      final fromQ = _parseCoordText(decoded);
      if (fromQ != null) return fromQ;
    }

    return _parseCoordText(input);
  }

  static SharedLocationParseResult? _parseGeo(String input) {
    if (!input.toLowerCase().startsWith('geo:')) return null;
    final withoutScheme = input.substring(4);
    final parts = withoutScheme.split('?');
    final body = parts.first.trim();
    String? label;

    if (parts.length > 1) {
      final query = parts.sublist(1).join('?');
      final qMatch = RegExp(r'(?:^|&)q=([^&]*)', caseSensitive: false)
          .firstMatch(query);
      if (qMatch != null) {
        final qVal = Uri.decodeComponent(qMatch.group(1) ?? '').trim();
        final labeled = RegExp(r'^(.*)\((.+)\)\s*$').firstMatch(qVal);
        if (labeled != null) {
          final coordsPart = labeled.group(1)?.trim() ?? '';
          label = labeled.group(2)?.trim();
          final fromLabelQ = _parseCoordText(coordsPart);
          if (fromLabelQ != null) {
            return SharedLocationParseResult(
              lat: fromLabelQ.lat,
              lng: fromLabelQ.lng,
              label: label,
            );
          }
        }
        final fromQ = _parseCoordText(qVal);
        if (fromQ != null) {
          return SharedLocationParseResult(
            lat: fromQ.lat,
            lng: fromQ.lng,
            label: label,
          );
        }
        if (qVal.isNotEmpty && !_coordPair.hasMatch(qVal)) {
          label = qVal;
        }
      }
    }

    final bodyCoords = _parseCoordText(body);
    if (bodyCoords != null) {
      return SharedLocationParseResult(
        lat: bodyCoords.lat,
        lng: bodyCoords.lng,
        label: label,
      );
    }
    return null;
  }

  static SharedLocationParseResult? _parseCoordText(String text) {
    final match = _coordPair.firstMatch(text);
    if (match == null) return null;
    return _fromPair(match.group(1), match.group(2));
  }

  static SharedLocationParseResult? _fromPair(String? a, String? b) {
    final lat = double.tryParse(a ?? '');
    final lng = double.tryParse(b ?? '');
    if (lat == null || lng == null) return null;
    final result = SharedLocationParseResult(lat: lat, lng: lng);
    return result.isValid ? result : null;
  }
}
