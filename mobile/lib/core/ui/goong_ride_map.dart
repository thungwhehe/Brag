import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../app/providers.dart';
import '../models.dart';
import '../data/goong_service.dart';
import 'theme.dart';

enum GoongMapStyle {
  streets('Đường phố', 'goong_map_web'),
  satellite('Vệ tinh', 'goong_satellite'),
  minimal('Ít biểu tượng', 'goong_map_highlight'),
  dark('Đường phố tối', 'goong_map_dark'),
  navigationDay('Dẫn đường ban ngày', 'navigation_day'),
  navigationNight('Dẫn đường ban đêm', 'navigation_night');

  /// Light and clean, so routes and markers stand out.
  static const defaultStyle = navigationDay;

  /// The navigation style for the time of day: day 6:00–18:00, night after.
  static GoongMapStyle forTime(DateTime time) =>
      time.hour >= 6 && time.hour < 18 ? navigationDay : navigationNight;

  const GoongMapStyle(this.label, this.asset);
  final String label, asset;
}

/// How much of the map other widgets cover (a bottom sheet, floating
/// buttons), so the camera keeps markers and the center pin in view.
class MapViewport extends InheritedWidget {
  const MapViewport({super.key, required this.insets, required super.child});
  final EdgeInsets insets;
  static EdgeInsets of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MapViewport>()?.insets ??
      EdgeInsets.zero;
  @override
  bool updateShouldNotify(MapViewport oldWidget) => insets != oldWidget.insets;
}

enum _RideMarker {
  car('Tài xế', Icons.directions_car_outlined),
  motorbike('Tài xế', Icons.two_wheeler_rounded),
  passenger('Hành khách', Icons.person_outline_rounded);

  const _RideMarker(this.label, this.icon);
  final String label;
  final IconData icon;

  String get imageId => 'brag-marker-$name';
  bool get belowPoint => this == passenger;
}

class GoongRideMap extends ConsumerStatefulWidget {
  const GoongRideMap({
    super.key,
    required this.pickup,
    required this.destination,
    this.driver,
    this.passenger,
    this.showDriverFocus = false,
    this.navigationBearing,
    this.navigationPoints,
    this.navigationTilt = 55,
    this.navigationOverview = false,
    this.navigationPositionStale = false,
    this.mapStyle = GoongMapStyle.defaultStyle,
    this.showScale = false,
    this.onTap,
    this.vehicleType = VehicleType.car4,
    this.showRoute = true,
    this.showRouteEstimate = true,
    this.onRouteLoaded,
    this.showPickup = true,
    this.showDestination = true,
    this.onCenterPicked,
    this.focus,
    this.centerPinLabel,
  });
  final Place pickup, destination;
  final VehicleType vehicleType;
  final Place? driver, passenger;
  final bool showDriverFocus;

  /// Center-pin mode: a pin stays in the middle of the visible map and the
  /// place under it is reported each time the user stops moving the map.
  final ValueChanged<Place>? onCenterPicked;

  /// In center-pin mode, where to move the camera (e.g. a search result).
  final Place? focus;
  final String? centerPinLabel;
  final double? navigationBearing;
  final List<Place>? navigationPoints;
  final double navigationTilt;
  final bool navigationOverview, navigationPositionStale, showScale;
  final GoongMapStyle mapStyle;
  final bool showRoute, showRouteEstimate, showPickup, showDestination;
  final ValueChanged<GoongRoute>? onRouteLoaded;
  final void Function(Place)? onTap;
  @override
  ConsumerState<GoongRideMap> createState() => _GoongRideMapState();
}

class _GoongRideMapState extends ConsumerState<GoongRideMap> {
  static const tilesKey = String.fromEnvironment('GOONG_MAPTILES_KEY');
  ml.MapLibreMapController? _controller;
  Timer? _timeout, _routeDebounce;
  bool _ready = false;
  bool _driverFocused = false;
  String? _error, _routeError;
  int _attempt = 0, _routeVersion = 0, _drawVersion = 0;
  List<Place> _route = [];
  List<Place>? _renderedRoute;
  static Future<Uint8List>? _arrowImage;
  static final _markerImages = <_RideMarker, Future<Uint8List>>{};
  bool get navigating => widget.navigationBearing != null;
  bool get pinMode => widget.onCenterPicked != null && !navigating;
  EdgeInsets _insets = EdgeInsets.zero;

  /// The camera target of the last move the app made itself; a camera stop
  /// there is not a user's choice.
  Place? _programmaticTarget;
  bool _cameraMoving = false;

  static const _arrowScale = 4;
  static const _markerScale = 3;

  static Future<Uint8List> _drawRideMarker(_RideMarker marker) async {
    const badgeHeight = 26.0, tail = 5.0, gutter = 4.0;
    const padding = 8.0, gap = 5.0, iconSize = 16.0;
    final label = TextPainter(
      text: TextSpan(
        text: marker.label,
        style: const TextStyle(
          color: ink,
          fontFamily: 'BeVietnamPro',
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final icon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(marker.icon.codePoint),
        style: TextStyle(
          color: ink,
          fontFamily: marker.icon.fontFamily,
          package: marker.icon.fontPackage,
          fontSize: iconSize,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = (2 * (gutter + padding) + iconSize + gap + label.width)
        .ceilToDouble();
    const height = badgeHeight + tail + gutter + 1;
    final top = marker.belowPoint ? tail + 1 : gutter;
    final center = width / 2;
    final base = marker.belowPoint ? top : top + badgeHeight;
    final tip = marker.belowPoint ? 1.0 : height - 1;
    final shape = Path.combine(
      PathOperation.union,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(gutter, top, width - 2 * gutter, badgeHeight),
          const Radius.circular(10),
        ),
      ),
      Path()
        ..moveTo(center - tail, base)
        ..lineTo(center, tip)
        ..lineTo(center + tail, base)
        ..close(),
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_markerScale.toDouble());
    canvas.drawShadow(shape, const Color(0x99000000), 2, false);
    canvas.drawPath(shape, Paint()..color = Colors.white);
    canvas.drawPath(
      shape,
      Paint()
        ..color = const Color(0xFFABB6B2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    icon.paint(
      canvas,
      Offset(gutter + padding, top + (badgeHeight - icon.height) / 2),
    );
    label.paint(
      canvas,
      Offset(
        gutter + padding + iconSize + gap,
        top + (badgeHeight - label.height) / 2,
      ),
    );
    icon.dispose();
    label.dispose();
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (width * _markerScale).round(),
      (height * _markerScale).round(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return bytes!.buffer.asUint8List();
  }

  static Future<Uint8List> _drawDriverArrow() async {
    const size = 48;
    final recorder = ui.PictureRecorder();
    final marker = Canvas(recorder)..scale(_arrowScale.toDouble());
    final arrow = Path()
      ..moveTo(24, 7)
      ..lineTo(38, 38)
      ..lineTo(24, 32)
      ..lineTo(10, 38)
      ..close();
    marker.drawShadow(arrow, const Color(0xFF082B26), 3, true);
    marker.drawPath(
      arrow,
      Paint()
        ..color = const Color(0xFF083C34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round,
    );
    marker.drawPath(arrow, Paint()..color = const Color(0xFF05785F));
    marker.drawPath(
      Path()
        ..moveTo(24, 7)
        ..lineTo(24, 32)
        ..lineTo(38, 38)
        ..close(),
      Paint()..color = const Color(0xFF0EA886),
    );
    marker.drawPath(
      arrow,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(size * _arrowScale, size * _arrowScale);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return bytes!.buffer.asUint8List();
  }

  ml.CameraPosition _navigationCamera(
    Place center,
    double heading,
    double tilt,
  ) {
    final radians = heading * math.pi / 180;
    final lookAhead = tilt == 0 ? 0 : 38;
    return ml.CameraPosition(
      target: ml.LatLng(
        center.lat + lookAhead * math.cos(radians) / 111195,
        center.lng +
            lookAhead *
                math.sin(radians) /
                (111195 * math.max(.01, math.cos(center.lat * math.pi / 180))),
      ),
      zoom: tilt == 0 ? 16.7 : 17.6,
      tilt: tilt,
      bearing: tilt == 0 ? 0 : heading,
    );
  }

  GoongRoute? _routeInfo;
  bool _routeLoading = false;
  Future<void> _drawing = Future.value();
  ml.LatLng ll(Place p) => ml.LatLng(p.lat, p.lng);
  bool same(Place a, Place b) => a.lat == b.lat && a.lng == b.lng;

  @override
  void initState() {
    super.initState();
    _programmaticTarget = widget.focus ?? widget.pickup;
    _watchLoad();
    _loadRoute();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final insets = MapViewport.of(context);
    if (insets == _insets) return;
    _insets = insets;
    if (_ready) unawaited(_applyInsets());
  }

  Future<void> _applyInsets() async {
    try {
      await _controller?.updateContentInsets(_insets);
    } catch (_) {
      // Older platforms ignore insets; the map still works without them.
    }
  }

  void _moveTo(Place place) {
    _programmaticTarget = place;
    unawaited(
      _controller
          ?.animateCamera(ml.CameraUpdate.newLatLngZoom(ll(place), 16.5))
          .catchError((Object _) => false),
    );
  }

  void _cameraChanged() {
    final moving = _controller?.isCameraMoving ?? false;
    if (mounted && moving != _cameraMoving && pinMode) {
      setState(() => _cameraMoving = moving);
    }
  }

  void _cameraIdle() {
    if (!pinMode || !_ready) return;
    final target = _controller?.cameraPosition?.target;
    if (target == null) return;
    final expected = _programmaticTarget;
    if (expected != null &&
        (expected.lat - target.latitude).abs() < 2e-5 &&
        (expected.lng - target.longitude).abs() < 2e-5) {
      return;
    }
    _programmaticTarget = Place('', target.latitude, target.longitude);
    widget.onCenterPicked?.call(
      Place('Vị trí trên bản đồ', target.latitude, target.longitude),
    );
  }

  void _resetStyle() {
    _ready = false;
    _controller = null;
    _error = null;
    _routeError = null;
    _attempt++;
    _drawVersion++;
    _watchLoad();
  }

  void _watchLoad() {
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 25), () {
      if (mounted && !_ready) {
        setState(
          () => _error =
              'Không tải được bản đồ Goong. Kiểm tra mạng và Maptiles Key.',
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant GoongRideMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.showDriverFocus) _driverFocused = false;
    if (oldWidget.mapStyle != widget.mapStyle) {
      _resetStyle();
      return;
    }
    if (navigating) {
      if (oldWidget.navigationPoints != widget.navigationPoints ||
          oldWidget.passenger != widget.passenger ||
          oldWidget.driver != widget.driver ||
          oldWidget.navigationBearing != widget.navigationBearing ||
          oldWidget.navigationTilt != widget.navigationTilt ||
          oldWidget.navigationOverview != widget.navigationOverview ||
          oldWidget.navigationPositionStale != widget.navigationPositionStale) {
        _draw();
      }
      return;
    }
    final focus = widget.focus;
    if (pinMode &&
        focus != null &&
        (oldWidget.focus == null || !same(oldWidget.focus!, focus)) &&
        !(_programmaticTarget != null && same(_programmaticTarget!, focus))) {
      _moveTo(focus);
    }
    if (!same(oldWidget.pickup, widget.pickup) ||
        !same(oldWidget.destination, widget.destination) ||
        oldWidget.vehicleType != widget.vehicleType ||
        oldWidget.showRoute != widget.showRoute ||
        oldWidget.showPickup != widget.showPickup ||
        oldWidget.showDestination != widget.showDestination ||
        (oldWidget.onCenterPicked == null) != (widget.onCenterPicked == null)) {
      _route = [];
      _routeInfo = null;
      _routeError = null;
      _loadRoute();
      _draw(fit: true);
    } else if (oldWidget.passenger != widget.passenger ||
        oldWidget.driver != widget.driver) {
      _draw(
        fit:
            (oldWidget.driver == null && widget.driver != null) ||
            (oldWidget.passenger == null && widget.passenger != null),
      );
    }
  }

  void _loadRoute() {
    final version = ++_routeVersion;
    _routeDebounce?.cancel();
    _routeLoading = false;
    if (!widget.showRoute || widget.navigationBearing != null) return;
    final service = ref.read(goongProvider);
    if (!service.configured) {
      _routeError = 'Chưa cấu hình Goong API Key để tải tuyến đường.';
      return;
    }
    _routeLoading = true;
    final from = widget.pickup, to = widget.destination;
    final vehicleType = widget.vehicleType;
    _routeDebounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final route = await service.route(from, to, vehicleType: vehicleType);
        if (!mounted || version != _routeVersion) return;
        setState(() {
          _route = route.points;
          _routeInfo = route;
          _routeLoading = false;
          _routeError = null;
        });
        widget.onRouteLoaded?.call(route);
        _draw(fit: true);
      } catch (e) {
        if (mounted && version == _routeVersion) {
          _routeLoading = false;
          setState(
            () => _routeError = e is AppFailure
                ? e.message
                : 'Không đọc được tuyến đường Goong.',
          );
        }
      }
    });
  }

  Map<String, dynamic> routeData(List<Place> route) => {
    'type': 'FeatureCollection',
    'features': [
      if (route.length > 1)
        {
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': {
            'type': 'LineString',
            'coordinates': route.map((p) => [p.lng, p.lat]).toList(),
          },
        },
    ],
  };

  Map<String, dynamic> _arrowData(
    Place? driver,
    double rotation, {
    bool stale = false,
  }) => {
    'type': 'FeatureCollection',
    'features': [
      if (driver != null)
        {
          'type': 'Feature',
          'properties': {'rotation': rotation, 'opacity': stale ? .68 : 1.0},
          'geometry': {
            'type': 'Point',
            'coordinates': [driver.lng, driver.lat],
          },
        },
    ],
  };

  Map<String, dynamic> _rideMarkerData(List<(Place, _RideMarker)> markers) => {
    'type': 'FeatureCollection',
    'features': [
      for (final (place, marker) in markers)
        {
          'type': 'Feature',
          'properties': {
            'image': marker.imageId,
            'anchor': marker.belowPoint ? 'top' : 'bottom',
          },
          'geometry': {
            'type': 'Point',
            'coordinates': [place.lng, place.lat],
          },
        },
    ],
  };

  Future<void> _styleLoaded(int attempt) async {
    final controller = _controller;
    if (controller == null) return;
    try {
      _renderedRoute = null;
      await controller.addSource(
        'brag-route',
        ml.GeojsonSourceProperties(data: routeData([]), tolerance: 0),
      );
      if (navigating) {
        await controller.addImage(
          'brag-driver-arrow',
          await (_arrowImage ??= _drawDriverArrow()),
        );
        await controller.addLineLayer(
          'brag-route',
          'brag-route-outline',
          const ml.LineLayerProperties(
            lineColor: '#023C36',
            lineWidth: 10,
            lineCap: 'round',
            lineJoin: 'round',
          ),
          enableInteraction: false,
        );
      }
      await controller.addLineLayer(
        'brag-route',
        'brag-route-line',
        ml.LineLayerProperties(
          lineColor: navigating ? '#21BA91' : '#087F5B',
          lineWidth: navigating ? 6 : 5,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        enableInteraction: false,
      );
      if (navigating) {
        await controller.addSource(
          'brag-navigation-position',
          ml.GeojsonSourceProperties(data: _arrowData(null, 0)),
        );
        await controller.addSymbolLayer(
          'brag-navigation-position',
          'brag-navigation-arrow',
          const ml.SymbolLayerProperties(
            iconImage: 'brag-driver-arrow',
            iconSize: 1 / _arrowScale,
            iconAllowOverlap: true,
            iconIgnorePlacement: true,
            iconRotationAlignment: 'viewport',
            iconPitchAlignment: 'viewport',
            iconRotate: ['get', 'rotation'],
            iconOpacity: ['get', 'opacity'],
          ),
          enableInteraction: false,
        );
      }
      for (final marker in _RideMarker.values) {
        await controller.addImage(
          marker.imageId,
          await _markerImages.putIfAbsent(
            marker,
            () => _drawRideMarker(marker),
          ),
        );
      }
      await controller.addSource(
        'brag-ride-markers',
        ml.GeojsonSourceProperties(data: _rideMarkerData([])),
      );
      await controller.addSymbolLayer(
        'brag-ride-markers',
        'brag-ride-marker-icons',
        const ml.SymbolLayerProperties(
          iconImage: ['get', 'image'],
          iconAnchor: ['get', 'anchor'],
          iconSize: 1 / _markerScale,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          iconRotationAlignment: 'viewport',
          iconPitchAlignment: 'viewport',
        ),
        enableInteraction: false,
      );
      if (!mounted || attempt != _attempt || controller != _controller) return;
      _timeout?.cancel();
      setState(() {
        _ready = true;
        _error = null;
      });
      await _applyInsets();
      if (!mounted || attempt != _attempt || controller != _controller) return;
      if (pinMode) {
        _moveTo(widget.focus ?? widget.pickup);
        _draw();
      } else {
        _draw(fit: true);
      }
    } catch (_) {
      if (mounted && attempt == _attempt) {
        setState(
          () => _error = 'Không khởi tạo được tuyến đường. Hãy thử lại.',
        );
      }
    }
  }

  void _draw({bool fit = false}) {
    final controller = _controller;
    if (!_ready || controller == null) return;
    final version = ++_drawVersion;
    final route = widget.navigationPoints ?? _route;
    final pickup = widget.pickup,
        destination = widget.destination,
        driver = widget.driver,
        passenger = widget.passenger;
    final showPickup = widget.showPickup,
        showDestination = widget.showDestination;
    final showRouteEstimate = widget.showRoute && widget.showRouteEstimate;
    final heading = widget.navigationBearing, tilt = widget.navigationTilt;
    final overview = widget.navigationOverview;
    final stale = widget.navigationPositionStale;
    final driverMarker = widget.vehicleType == VehicleType.motorbike
        ? _RideMarker.motorbike
        : _RideMarker.car;
    // Each update uses one immutable snapshot; skip superseded redraws.
    _drawing = _drawing
        .then((_) async {
          if (!mounted ||
              controller != _controller ||
              version != _drawVersion) {
            return;
          }
          final points = [
            if (showPickup) pickup,
            if (showDestination) destination,
            ...route,
            if ((heading == null || overview) && driver != null) driver,
            if ((heading == null || overview) && passenger != null) passenger,
          ];
          if (points.isEmpty) points.add(pickup);
          if (!identical(_renderedRoute, route)) {
            await controller.setGeoJsonSource('brag-route', routeData(route));
            _renderedRoute = route;
          }
          if (!mounted ||
              controller != _controller ||
              version != _drawVersion) {
            return;
          }
          await controller.clearCircles();
          for (final entry in [
            if (showPickup) (pickup, '#087F5B'),
            if (showDestination) (destination, '#172B26'),
          ]) {
            await controller.addCircle(
              ml.CircleOptions(
                geometry: ll(entry.$1),
                circleRadius: 9,
                circleColor: entry.$2,
                circleStrokeColor: '#FFFFFF',
                circleStrokeWidth: 3,
              ),
            );
          }
          await controller.setGeoJsonSource(
            'brag-ride-markers',
            _rideMarkerData([
              if (heading == null && driver != null) (driver, driverMarker),
              if (passenger != null) (passenger, _RideMarker.passenger),
            ]),
          );
          if (!mounted ||
              controller != _controller ||
              version != _drawVersion) {
            return;
          }
          if (heading != null) {
            await controller.setGeoJsonSource(
              'brag-navigation-position',
              _arrowData(
                driver,
                overview || tilt == 0 ? heading : 0,
                stale: stale,
              ),
            );
            if (!mounted ||
                controller != _controller ||
                version != _drawVersion) {
              return;
            }
            if (!overview) {
              await controller.animateCamera(
                ml.CameraUpdate.newCameraPosition(
                  _navigationCamera(
                    driver ?? route.firstOrNull ?? pickup,
                    heading,
                    tilt,
                  ),
                ),
                duration: const Duration(milliseconds: 420),
              );
              return;
            }
            await controller.moveCamera(
              ml.CameraUpdate.newCameraPosition(
                ml.CameraPosition(target: ll(driver ?? pickup), zoom: 16),
              ),
            );
          }
          if (!mounted) return;
          if (((fit && !_driverFocused) || overview) && !pinMode) {
            final south = points.map((p) => p.lat).reduce(math.min),
                north = points.map((p) => p.lat).reduce(math.max);
            final west = points.map((p) => p.lng).reduce(math.min),
                east = points.map((p) => p.lng).reduce(math.max);
            final hasDriverBadge = heading == null && driver != null;
            final mapHeight = context.size?.height ?? 300.0;
            // Leave room above the GPS point for the badge and route summary.
            final topPadding = hasDriverBadge && showRouteEstimate
                ? math.min(88.0, mapHeight * .6)
                : 48.0;
            final bottomPadding = math.min(48.0, mapHeight * .2);
            await controller.animateCamera(
              south == north && west == east
                  ? ml.CameraUpdate.newLatLngZoom(ll(points.first), 14)
                  : ml.CameraUpdate.newLatLngBounds(
                      ml.LatLngBounds(
                        southwest: ml.LatLng(south, west),
                        northeast: ml.LatLng(north, east),
                      ),
                      left: 48,
                      right: 48,
                      top: topPadding,
                      bottom: bottomPadding,
                    ),
            );
          }
        })
        .catchError((Object _) {
          if (mounted && controller == _controller) {
            setState(
              () => _error = 'Không cập nhật được bản đồ. Hãy thử tải lại.',
            );
          }
        });
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _routeDebounce?.cancel();
    // MapLibreMap owns and disposes its controller.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    if (tilesKey.trim().isEmpty) {
      return const ColoredBox(
        color: Color(0xFFE8F0EE),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Chưa cấu hình Goong Maptiles Key.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final liveMarkers = [
      if (widget.driver != null) 'Vị trí tài xế',
      if (widget.passenger != null) 'Vị trí hành khách',
    ];
    final map = Stack(
      fit: StackFit.expand,
      children: [
        ml.MapLibreMap(
          key: ValueKey(_attempt),
          styleString: Uri.https(
            'tiles.goong.io',
            '/assets/${widget.mapStyle.asset}.json',
            {'api_key': tilesKey},
          ).toString(),
          initialCameraPosition: navigating
              ? _navigationCamera(
                  widget.driver ?? widget.pickup,
                  widget.navigationBearing!,
                  widget.navigationTilt,
                )
              : ml.CameraPosition(
                  target: ll(widget.focus ?? widget.pickup),
                  zoom: pinMode ? 16.5 : 14,
                ),
          trackCameraPosition: pinMode,
          onCameraIdle: _cameraIdle,
          compassEnabled: !navigating,
          scaleControlEnabled: widget.showScale,
          scaleControlPosition: ml.ScaleControlPosition.bottomLeft,
          tiltGesturesEnabled: !navigating,
          rotateGesturesEnabled: !navigating,
          onMapCreated: (controller) {
            if (attempt != _attempt) return;
            _controller = controller;
            controller.addListener(_cameraChanged);
          },
          onStyleLoadedCallback: () => unawaited(_styleLoaded(attempt)),
          onMapClick: (_, point) => widget.onTap?.call(
            Place(
              'Điểm đã chọn (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)})',
              point.latitude,
              point.longitude,
            ),
          ),
          myLocationEnabled: false,
        ),
        if (pinMode)
          Positioned.fill(
            child: Padding(
              padding: _insets,
              child: IgnorePointer(
                child: _CenterPin(
                  label: widget.centerPinLabel,
                  lifted: _cameraMoving,
                ),
              ),
            ),
          ),
        if (!kIsWeb)
          Positioned(
            left: 8,
            bottom: _insets.bottom + (widget.showScale ? 28 : 8),
            child: PointerInterceptor(
              child: const Material(
                color: Colors.white,
                child: Padding(
                  padding: EdgeInsets.all(4),
                  child: Text(
                    '© Goong',
                    style: TextStyle(fontSize: 10, color: ink),
                  ),
                ),
              ),
            ),
          ),
        if (widget.showDriverFocus && widget.driver != null)
          Positioned(
            right: 12,
            bottom: _insets.bottom + 16,
            child: PointerInterceptor(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
                icon: const Icon(Icons.my_location_rounded, size: 18),
                label: const Text('Xem vị trí tài xế'),
                onPressed: !_ready
                    ? null
                    : () {
                        final driver = widget.driver;
                        if (driver == null) return;
                        _driverFocused = true;
                        unawaited(
                          _controller?.animateCamera(
                            ml.CameraUpdate.newLatLngZoom(ll(driver), 16),
                          ),
                        );
                      },
              ),
            ),
          ),
        if (widget.showRoute &&
            widget.showRouteEstimate &&
            _error == null &&
            _routeError == null &&
            (_routeLoading || _routeInfo != null))
          Positioned(
            top: _insets.top + 4,
            left: 12,
            right: 12,
            child: PointerInterceptor(
              child: Material(
                color: Colors.white,
                elevation: 2,
                borderRadius: BorderRadius.circular(radiusControl),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      if (_routeLoading)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(Icons.route, color: brandGreen, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _routeLoading
                              ? 'Đang tìm lộ trình…'
                              : '${(_routeInfo!.durationSeconds / 60).ceil()} phút · ${(_routeInfo!.distanceMeters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_error != null || _routeError != null)
          Positioned(
            top: navigating ? null : _insets.top + 4,
            bottom: navigating ? 36 : null,
            left: 12,
            right: 12,
            child: PointerInterceptor(
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _error ?? _routeError!,
                          style: const TextStyle(fontSize: 12, color: danger),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Thử lại',
                        icon: const Icon(Icons.refresh),
                        onPressed: () {
                          setState(_resetStyle);
                          _loadRoute();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return Semantics(
      label: liveMarkers.isEmpty ? null : liveMarkers.join('. '),
      child: map,
    );
  }
}

/// The pin in the middle of the map in center-pin mode. Its tip marks the
/// chosen point; it lifts while the map moves.
class _CenterPin extends StatelessWidget {
  const _CenterPin({this.label, this.lifted = false});
  final String? label;
  final bool lifted;
  @override
  Widget build(BuildContext context) => Center(
    child: Transform.translate(
      // Put the pin's tip, not its middle, on the center point.
      offset: Offset(0, label == null ? -21 : -37),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label case final text?)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: ink,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          AnimatedSlide(
            duration: const Duration(milliseconds: 150),
            offset: Offset(0, lifted ? -.25 : 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: brandGreen,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 4),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 6),
                    ],
                  ),
                ),
                Container(width: 3, height: 16, color: ink),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
