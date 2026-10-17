import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' as latlong2;
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;

import '../../../../core/theme/app_colors.dart';
import '../utils/taxi_map_route_utils.dart';

/// مكون خريطة التكسي — Google Maps (Maps SDK) المجاني غير المحدود للموبايل.
///
/// يعرض المسار ونقاط الانطلاق/الوصول وموقع السائق.
class TaxiMapWidget extends StatefulWidget {
  /// استدعاء عند إنشاء الخريطة (يمكن استخدامه للحصول على المتحكم)
  final void Function(gmaps.GoogleMapController controller)? onMapCreated;

  /// موقع الانطلاق
  final latlong2.LatLng? pickupLocation;

  /// موقع الوصول
  final latlong2.LatLng? dropoffLocation;

  /// نقاط المسار بين الانطلاق والوصول
  final List<latlong2.LatLng>? routePoints;

  /// موقع السائق الحالي
  final latlong2.LatLng? driverLocation;

  /// مستوى التكبير الابتدائي
  final double zoom;

  /// إظهار علامة التقاطع (crosshair) في منتصف الخريطة
  final bool showCrosshair;

  /// ارتفاع الخريطة (null = يملأ المساحة المتاحة)
  final double? height;

  /// استدعاء عند النقر العادي على الخريطة (بدون تعيين نقطة)
  final void Function(latlong2.LatLng latlng)? onMapTap;

  /// استدعاء عند الضغط المطوّل على الخريطة لتعيين نقطة الانطلاق/الوصول
  final void Function(latlong2.LatLng latlng)? onMapLongPress;

  /// استدعاء عند اكتمال سحب علامة الانطلاق
  final void Function(latlong2.LatLng latlng)? onPickupDragEnd;

  /// استدعاء عند اكتمال سحب علامة الوصول
  final void Function(latlong2.LatLng latlng)? onDropoffDragEnd;

  /// لون خط المسار (افتراضي ذهبي العلامة التجارية)
  final Color routeColor;

  /// عنوان نافذة معلومة الانطلاق
  final String pickupInfoTitle;

  /// عنوان نافذة معلومة الوصول
  final String dropoffInfoTitle;

  /// السماح بسحب علامة الوصول
  final bool dropoffDraggable;

  /// درجة لون دبوس الانطلاق (Google Maps hue)
  final double pickupMarkerHue;

  /// درجة لون دبوس الوصول (Google Maps hue)
  final double dropoffMarkerHue;

  /// عنوان يظهر على علامة الانطلاق (مثال: «نقطة الانطلاق»)
  final String pickupLabel;

  /// عنوان يظهر على علامة الوصول (مثال: «نقطة الوصول»)
  final String dropoffLabel;

  /// نقاط التوقف الوسيطة — تُعرض كعلامات صغيرة برتقالية.
  final List<latlong2.LatLng> waypoints;

  /// تتبع الكابتن تلقائياً على الخريطة (الكاميرا تتحرك معه).
  final bool followDriver;

  /// النقطة الثانية في إطار التتبع (موقعك أو الوجهة حسب مرحلة الرحلة).
  final latlong2.LatLng? followFocusLocation;

  const TaxiMapWidget({
    super.key,
    this.onMapCreated,
    this.pickupLocation,
    this.dropoffLocation,
    this.waypoints = const [],
    this.routePoints,
    this.driverLocation,
    this.zoom = 14.0,
    this.showCrosshair = false,
    this.height,
    this.onMapTap,
    this.onMapLongPress,
    this.onPickupDragEnd,
    this.onDropoffDragEnd,
    this.routeColor = const Color(0xFFF01008),
    this.pickupInfoTitle = 'نقطة الانطلاق',
    this.dropoffInfoTitle = 'الوجهة',
    this.dropoffDraggable = true,
    this.pickupMarkerHue = gmaps.BitmapDescriptor.hueAzure,
    this.dropoffMarkerHue = gmaps.BitmapDescriptor.hueOrange,
    this.pickupLabel = 'نقطة الانطلاق',
    this.dropoffLabel = 'نقطة الوصول',
    this.followDriver = false,
    this.followFocusLocation,
  });

  @override
  State<TaxiMapWidget> createState() => _TaxiMapWidgetState();
}

class _TaxiMapWidgetState extends State<TaxiMapWidget>
    with SingleTickerProviderStateMixin {
  Set<gmaps.Marker> _staticMarkers = {};
  Set<gmaps.Polyline> _polylines = {};
  gmaps.GoogleMapController? _mapController;
  gmaps.LatLng? _lastPickupCoord;
  gmaps.LatLng? _lastDropoffCoord;
  List<gmaps.LatLng>? _lastRoutePoints;

  gmaps.BitmapDescriptor? _driverCarIcon;
  double _driverHeading = 0;
  latlong2.LatLng? _animatedDriverLocation;
  latlong2.LatLng? _driverAnimFrom;
  latlong2.LatLng? _driverAnimTo;
  late final AnimationController _driverMotionController;
  bool _cameraFollowEnabled = true;
  bool _programmaticCameraMove = false;

  Set<gmaps.Marker> get _allMarkers {
    final out = Set<gmaps.Marker>.from(_staticMarkers);
    final driver = _buildDriverMarker();
    if (driver != null) out.add(driver);
    return out;
  }

  @override
  void initState() {
    super.initState();
    _driverMotionController = AnimationController(vsync: this)
      ..addListener(_onDriverMotionTick);
    _loadCarIcon();
    _rebuildStaticMarkersAndPolylines();
  }

  @override
  void dispose() {
    _driverMotionController.dispose();
    super.dispose();
  }

  latlong2.LatLng? get _targetDriverLocation {
    final raw = widget.driverLocation;
    if (raw == null) return null;
    return TaxiMapRouteUtils.snapDriverToRoute(raw, widget.routePoints);
  }

  latlong2.LatLng? get _displayDriverLocation =>
      _animatedDriverLocation ?? _targetDriverLocation;

  void _onDriverMotionTick() {
    final from = _driverAnimFrom;
    final to = _driverAnimTo;
    if (from == null || to == null) return;
    final t = _driverMotionController.value;
    final at = TaxiMapRouteUtils.lerp(from, to, t);
    setState(() {
      _animatedDriverLocation = at;
      _driverHeading = _resolveHeading(at, fallbackFrom: from);
    });
    _followDriverCamera();
  }

  void _animateDriverTo(latlong2.LatLng target) {
    final current = _displayDriverLocation;
    if (current == null ||
        (current.latitude == target.latitude &&
            current.longitude == target.longitude)) {
      setState(() {
        _animatedDriverLocation = target;
        _driverHeading = _resolveHeading(target);
      });
      _followDriverCamera();
      return;
    }

    _driverAnimFrom = current;
    _driverAnimTo = target;
    const distance = latlong2.Distance();
    final meters =
        distance.as(latlong2.LengthUnit.Meter, current, target).abs();
    final ms = (meters / 12.0 * 1000).round().clamp(900, 2800);
    _driverMotionController
      ..duration = Duration(milliseconds: ms)
      ..forward(from: 0);
  }

  double _resolveHeading(latlong2.LatLng at, {latlong2.LatLng? fallbackFrom}) {
    if (widget.routePoints != null && widget.routePoints!.length >= 2) {
      return TaxiMapRouteUtils.headingOnRoute(at, widget.routePoints);
    }
    if (fallbackFrom != null) {
      return TaxiMapRouteUtils.bearingDegrees(fallbackFrom, at);
    }
    return _driverHeading;
  }

  gmaps.Marker? _buildDriverMarker() {
    final loc = _displayDriverLocation;
    if (loc == null || _driverCarIcon == null) return null;
    return gmaps.Marker(
      markerId: const gmaps.MarkerId('driver_car'),
      position: _toGmaps(loc),
      icon: _driverCarIcon!,
      anchor: const Offset(0.5, 0.5),
      rotation: _driverHeading,
      flat: true,
      zIndex: 2,
      infoWindow: const gmaps.InfoWindow(title: 'الكابتن'),
    );
  }

  Future<void> _loadCarIcon() async {
    gmaps.BitmapDescriptor icon;
    try {
      icon = await _buildCarIconMarker();
    } catch (_) {
      icon = gmaps.BitmapDescriptor.defaultMarkerWithHue(
        gmaps.BitmapDescriptor.hueGreen,
      );
    }
    if (!mounted) return;
    _driverCarIcon = icon;
    final target = _targetDriverLocation;
    if (target != null) {
      _animatedDriverLocation ??= target;
      _driverHeading = _resolveHeading(target);
    }
    setState(() {});
  }

  /// صورة سيارة علوية شفافة — marker على مسار الخريطة.
  Future<gmaps.BitmapDescriptor> _buildCarIconMarker() async {
    const logicalSize = 56.0;
    final dpr = ui.PlatformDispatcher.instance.views.isNotEmpty
        ? ui.PlatformDispatcher.instance.views.first.devicePixelRatio
        : 3.0;
    final targetPx = (logicalSize * dpr).round();
    final data = await rootBundle.load('assets/images/driver_car_map.png');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: targetPx,
    );
    final frame = await codec.getNextFrame();
    final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    final png = bytes?.buffer.asUint8List();
    if (png == null || png.isEmpty) {
      return gmaps.BitmapDescriptor.defaultMarkerWithHue(
        gmaps.BitmapDescriptor.hueGreen,
      );
    }
    return gmaps.BitmapDescriptor.bytes(png, imagePixelRatio: dpr);
  }

  gmaps.LatLng _toGmaps(latlong2.LatLng ll) =>
      gmaps.LatLng(ll.latitude, ll.longitude);

  /// دبوس مخصّص بعنوان (نقطة انطلاق/وصول) + أيقونة — أوضح من الدبوس الافتراضي.
  Future<gmaps.BitmapDescriptor> _buildLabeledPin({
    required Color color,
    required IconData icon,
    required String label,
  }) async {
    const dpr = 3.0;
    const chipHeight = 26.0;
    const badgeRadius = 15.0;
    const triangleHeight = 13.0;
    const totalWidth = 104.0;
    const totalHeight = chipHeight + badgeRadius * 2 + triangleHeight + 6;

    final w = totalWidth * dpr;
    final h = totalHeight * dpr;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final centerX = w / 2;

    // شارة العنوان أعلى الدبوس
    final labelPainter = TextPainter(
      textDirection: TextDirection.rtl,
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12 * dpr,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    )..layout();
    final chipW = labelPainter.width + 16 * dpr;
    final chipRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX - chipW / 2, 0, chipW, chipHeight * dpr),
      Radius.circular(9 * dpr),
    );
    canvas.drawRRect(chipRect, Paint()..color = color);
    labelPainter.paint(
      canvas,
      Offset(centerX - labelPainter.width / 2, (chipHeight * dpr - labelPainter.height) / 2),
    );

    // جسم الدبوس: دائرة + مثلث يصل إلى نقطة التثبيت
    final badgeCenterY = chipHeight * dpr + badgeRadius * dpr + 4 * dpr;
    canvas.drawCircle(
      Offset(centerX, badgeCenterY),
      badgeRadius * dpr,
      Paint()..color = color,
    );
    canvas.drawCircle(
      Offset(centerX, badgeCenterY),
      (badgeRadius - 2.6) * dpr,
      Paint()..color = Colors.white,
    );

    // أيقونة داخل الدائرة
    final iconPainter = TextPainter(textDirection: TextDirection.ltr)
      ..text = TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: 17 * dpr,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: color,
        ),
      )
      ..layout();
    iconPainter.paint(
      canvas,
      Offset(centerX - iconPainter.width / 2, badgeCenterY - iconPainter.height / 2),
    );

    // المثلث السفلي نحو نقطة التثبيت
    final triangleTipY = h;
    final trianglePath = Path()
      ..moveTo(centerX - 8 * dpr, badgeCenterY + (badgeRadius - 2) * dpr)
      ..lineTo(centerX + 8 * dpr, badgeCenterY + (badgeRadius - 2) * dpr)
      ..lineTo(centerX, triangleTipY)
      ..close();
    canvas.drawPath(trianglePath, Paint()..color = color);

    final image = await recorder.endRecording().toImage(w.round(), h.round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final data = bytes?.buffer.asUint8List();
    if (data == null || data.isEmpty) {
      return gmaps.BitmapDescriptor.defaultMarkerWithHue(
        color == AppColors.primary
            ? gmaps.BitmapDescriptor.hueAzure
            : gmaps.BitmapDescriptor.hueOrange,
      );
    }
    return gmaps.BitmapDescriptor.bytes(data, imagePixelRatio: dpr);
  }

  // المركز الأساسي: موقع الانطلاق، أو موقع السائق، أو نقطة افتراضية (الصويرة)
  gmaps.LatLng get _center => widget.pickupLocation != null
      ? _toGmaps(widget.pickupLocation!)
      : widget.driverLocation != null
          ? _toGmaps(widget.driverLocation!)
          : const gmaps.LatLng(32.9256, 44.7766);

  @override
  void didUpdateWidget(TaxiMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pickupChanged = widget.pickupLocation != oldWidget.pickupLocation;
    final dropoffChanged = widget.dropoffLocation != oldWidget.dropoffLocation;
    final routeChanged = widget.routePoints != oldWidget.routePoints ||
        widget.routeColor != oldWidget.routeColor ||
        widget.pickupInfoTitle != oldWidget.pickupInfoTitle ||
        widget.dropoffInfoTitle != oldWidget.dropoffInfoTitle ||
        widget.dropoffDraggable != oldWidget.dropoffDraggable ||
        widget.pickupMarkerHue != oldWidget.pickupMarkerHue ||
        widget.dropoffMarkerHue != oldWidget.dropoffMarkerHue;
    final followChanged = widget.followDriver != oldWidget.followDriver;
    if (followChanged && widget.followDriver) {
      _cameraFollowEnabled = true;
    }
    final focusChanged =
        !_sameLatLng(widget.followFocusLocation, oldWidget.followFocusLocation);
    final driverChanged =
        !_sameLatLng(widget.driverLocation, oldWidget.driverLocation);
    if (driverChanged) {
      final target = _targetDriverLocation;
      if (target == null) {
        _driverMotionController.stop();
        setState(() => _animatedDriverLocation = null);
      } else {
        _animateDriverTo(target);
      }
    }
    if (pickupChanged || dropoffChanged || routeChanged) {
      _rebuildStaticMarkersAndPolylines();
      final target = _targetDriverLocation;
      if (target != null) {
        _animateDriverTo(target);
      }
    } else if ((driverChanged || focusChanged) && _driverCarIcon != null) {
      setState(() {});
      if (driverChanged || focusChanged) _followDriverCamera();
    }
    if (followChanged && widget.followDriver) {
      _followDriverCamera();
    }
  }

  bool _sameLatLng(latlong2.LatLng? a, latlong2.LatLng? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    return a.latitude == b.latitude && a.longitude == b.longitude;
  }

  Future<void> _rebuildStaticMarkersAndPolylines() async {
    final markers = <gmaps.Marker>{};
    final polylines = <gmaps.Polyline>{};
    int markerIdCounter = 0;

    // علامة موقع الانطلاق (دبوس بعنوان واضح)
    if (widget.pickupLocation != null) {
      final g = _toGmaps(widget.pickupLocation!);
      _lastPickupCoord = g;
      final labeledIcon = await _buildLabeledPin(
        color: AppColors.primary,
        icon: Icons.flag_rounded,
        label: widget.pickupLabel,
      );
      markers.add(
        gmaps.Marker(
          markerId: gmaps.MarkerId('pickup_${markerIdCounter++}'),
          position: g,
          icon: labeledIcon,
          anchor: const Offset(0.5, 1.0),
          infoWindow: gmaps.InfoWindow(title: widget.pickupInfoTitle),
          draggable: true,
          onDragEnd: (gmaps.LatLng pos) {
            widget.onPickupDragEnd?.call(
              latlong2.LatLng(pos.latitude, pos.longitude),
            );
          },
        ),
      );
    }

    // علامة موقع الوصول (دبوس بعنوان واضح)
    if (widget.dropoffLocation != null) {
      final g = _toGmaps(widget.dropoffLocation!);
      _lastDropoffCoord = g;
      final labeledIcon = await _buildLabeledPin(
        color: AppColors.accent,
        icon: Icons.place_rounded,
        label: widget.dropoffLabel,
      );
      markers.add(
        gmaps.Marker(
          markerId: gmaps.MarkerId('dropoff_${markerIdCounter++}'),
          position: g,
          icon: labeledIcon,
          anchor: const Offset(0.5, 1.0),
          infoWindow: gmaps.InfoWindow(title: widget.dropoffInfoTitle),
          draggable: widget.dropoffDraggable,
          onDragEnd: widget.dropoffDraggable
              ? (gmaps.LatLng pos) {
                  widget.onDropoffDragEnd?.call(
                    latlong2.LatLng(pos.latitude, pos.longitude),
                  );
                }
              : null,
        ),
      );
    }

    // علامات نقاط التوقف الوسيطة
    if (widget.waypoints.isNotEmpty) {
      for (var i = 0; i < widget.waypoints.length; i++) {
        final wp = widget.waypoints[i];
        final g = gmaps.LatLng(wp.latitude, wp.longitude);
        final labeledIcon = await _buildLabeledPin(
          color: AppColors.accent,
          icon: Icons.flag_rounded,
          label: 'توقف ${i + 1}',
        );
        markers.add(
          gmaps.Marker(
            markerId: gmaps.MarkerId('waypoint_${i}_${markerIdCounter++}'),
            position: g,
            icon: labeledIcon,
            anchor: const Offset(0.5, 1.0),
            infoWindow: gmaps.InfoWindow(title: 'نقطة توقف ${i + 1}'),
          ),
        );
      }
    }

    // علامة التقاطع (crosshair) في المنتصف
    if (widget.showCrosshair) {
      markers.add(
        gmaps.Marker(
          markerId: gmaps.MarkerId('crosshair_${markerIdCounter++}'),
          position: _center,
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueViolet,
          ),
        ),
      );
    }

    // المسار
    if (widget.routePoints != null && widget.routePoints!.length >= 2) {
      _lastRoutePoints = widget.routePoints!.map(_toGmaps).toList();
      polylines.add(
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('route'),
          points: _lastRoutePoints!,
          color: widget.routeColor,
          width: 5,
          geodesic: true,
        ),
      );
    } else {
      _lastRoutePoints = null;
    }

    if (mounted) {
      setState(() {
        _staticMarkers = markers;
        _polylines = polylines;
      });
      if (widget.followDriver && _displayDriverLocation != null) {
        _cameraFollowEnabled = true;
        _followDriverCamera();
      } else {
        _fitCameraToContent();
      }
    }
  }

  Future<void> _animateCameraProgrammatically(
    gmaps.CameraUpdate update,
  ) async {
    final controller = _mapController;
    if (controller == null) return;
    _programmaticCameraMove = true;
    try {
      await controller.animateCamera(update);
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 280));
    _programmaticCameraMove = false;
  }

  /// إطار الكاميرا: الكابتن + موقعك/وجهتك — يتحرك تلقائياً مع الكابتن.
  Future<void> _followDriverCamera() async {
    if (!widget.followDriver || !_cameraFollowEnabled) return;
    final controller = _mapController;
    if (controller == null) return;
    final driver = _displayDriverLocation;
    if (driver == null) return;

    final focus = widget.followFocusLocation ??
        widget.pickupLocation ??
        widget.dropoffLocation;
    if (focus == null) {
      await _animateCameraProgrammatically(
        gmaps.CameraUpdate.newLatLngZoom(_toGmaps(driver), 16.5),
      );
      return;
    }

    final driverG = _toGmaps(driver);
    final focusG = _toGmaps(focus);
    var minLat = math.min(driverG.latitude, focusG.latitude);
    var maxLat = math.max(driverG.latitude, focusG.latitude);
    var minLng = math.min(driverG.longitude, focusG.longitude);
    var maxLng = math.max(driverG.longitude, focusG.longitude);

    const pad = 0.0028;
    minLat -= pad;
    maxLat += pad;
    minLng -= pad;
    maxLng += pad;

    if ((maxLat - minLat).abs() < 0.0012 && (maxLng - minLng).abs() < 0.0012) {
      await _animateCameraProgrammatically(
        gmaps.CameraUpdate.newLatLngZoom(driverG, 16.5),
      );
      return;
    }

    final bounds = gmaps.LatLngBounds(
      southwest: gmaps.LatLng(minLat, minLng),
      northeast: gmaps.LatLng(maxLat, maxLng),
    );
    try {
      await _animateCameraProgrammatically(
        gmaps.CameraUpdate.newLatLngBounds(bounds, 88),
      );
    } catch (_) {
      await _animateCameraProgrammatically(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(
            (driverG.latitude + focusG.latitude) / 2,
            (driverG.longitude + focusG.longitude) / 2,
          ),
          15,
        ),
      );
    }
  }

  void _resumeDriverFollow() {
    setState(() => _cameraFollowEnabled = true);
    _followDriverCamera();
  }

  Future<void> _fitCameraToContent() async {
    final controller = _mapController;
    if (controller == null) return;

    final points = <gmaps.LatLng>[];
    if (widget.pickupLocation != null) {
      points.add(_toGmaps(widget.pickupLocation!));
    }
    if (widget.dropoffLocation != null) {
      points.add(_toGmaps(widget.dropoffLocation!));
    }
    if (widget.routePoints != null && widget.routePoints!.length >= 2) {
      points.addAll(widget.routePoints!.map(_toGmaps));
    }
    final driver = _displayDriverLocation;
    if (driver != null) {
      points.add(_toGmaps(driver));
    }

    if (points.isEmpty) return;

    if (points.length == 1) {
      await controller.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(points.first, widget.zoom),
      );
      return;
    }

    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;

    for (final point in points) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLng) minLng = point.longitude;
      if (point.longitude > maxLng) maxLng = point.longitude;
    }

    if ((maxLat - minLat).abs() < 0.0005 && (maxLng - minLng).abs() < 0.0005) {
      await controller.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(points.first, 16),
      );
      return;
    }

    final bounds = gmaps.LatLngBounds(
      southwest: gmaps.LatLng(minLat, minLng),
      northeast: gmaps.LatLng(maxLat, maxLng),
    );
    try {
      await controller.animateCamera(
        gmaps.CameraUpdate.newLatLngBounds(bounds, 72),
      );
    } catch (_) {
      await controller.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(
            (minLat + maxLat) / 2,
            (minLng + maxLng) / 2,
          ),
          13,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Google Maps ينعكس أفقياً تحت Directionality.rtl فيظهر النقر/العلامة
    // على الجانب المعاكس للطريق — نفرض LTR على الخريطة فقط.
    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            gmaps.GoogleMap(
          initialCameraPosition: gmaps.CameraPosition(
            target: _center,
            zoom: widget.zoom,
          ),
          mapType: gmaps.MapType.normal,
          markers: _allMarkers,
          polylines: _polylines,
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          compassEnabled: true,
          buildingsEnabled: true,
          trafficEnabled: false,
          onCameraMoveStarted: () {
            if (_programmaticCameraMove || !widget.followDriver) return;
            if (_cameraFollowEnabled) {
              setState(() => _cameraFollowEnabled = false);
            }
          },
          onTap: (gmaps.LatLng pos) {
            widget.onMapTap?.call(
              latlong2.LatLng(pos.latitude, pos.longitude),
            );
          },
          onLongPress: (gmaps.LatLng pos) {
            widget.onMapLongPress?.call(
              latlong2.LatLng(pos.latitude, pos.longitude),
            );
          },
          onMapCreated: (gmaps.GoogleMapController controller) {
            _mapController = controller;
            widget.onMapCreated?.call(controller);
            if (widget.followDriver && _displayDriverLocation != null) {
              _followDriverCamera();
            } else {
              _fitCameraToContent();
            }
          },
        ),
            if (widget.followDriver &&
                !_cameraFollowEnabled &&
                _displayDriverLocation != null)
              Positioned(
                top: 12,
                left: 12,
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(14),
                  color: Colors.white,
                  child: InkWell(
                    onTap: _resumeDriverFollow,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.my_location_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'تتبع الكابتن',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
