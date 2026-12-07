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

  const GoongMapStyle(this.label, this.asset);
  final String label, asset;
}

class GoongRideMap extends ConsumerStatefulWidget {
  const GoongRideMap({
    super.key,
    required this.pickup,
    required this.destination,
    this.driver,
    this.passenger,
    this.navigationBearing,
    this.navigationPoints,
    this.navigationTilt = 55,
    this.navigationOverview = false,
    this.navigationPositionStale = false,
    this.mapStyle = GoongMapStyle.streets,
    this.showScale = false,
    this.onTap,
    this.vehicleType = VehicleType.car4,
    this.showRoute = true,
    this.showRouteEstimate = true,
    this.onRouteLoaded,
    this.showPickup = true,
    this.showDestination = true,
  });
  final Place pickup, destination;
  final VehicleType vehicleType;
  final Place? driver, passenger;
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
  String? _error, _routeError;
  int _attempt = 0, _routeVersion = 0, _drawVersion = 0;
  List<Place> _route = [];
  List<Place>? _renderedRoute;
  static Future<Uint8List>? _arrowImage;
  bool get navigating => widget.navigationBearing != null;

  static const _arrowScale = 4;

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
    _watchLoad();
    _loadRoute();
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
    if (!same(oldWidget.pickup, widget.pickup) ||
        !same(oldWidget.destination, widget.destination) ||
        oldWidget.vehicleType != widget.vehicleType ||
        oldWidget.showRoute != widget.showRoute ||
        oldWidget.showPickup != widget.showPickup ||
        oldWidget.showDestination != widget.showDestination) {
      _route = [];
      _routeInfo = null;
      _routeError = null;
      _loadRoute();
      _draw(fit: true);
    } else if (oldWidget.passenger != widget.passenger ||
        oldWidget.driver != widget.driver) {
      _draw();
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
      if (!mounted || attempt != _attempt || controller != _controller) return;
      _timeout?.cancel();
      setState(() {
        _ready = true;
        _error = null;
      });
      _draw(fit: true);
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
    final heading = widget.navigationBearing, tilt = widget.navigationTilt;
    final overview = widget.navigationOverview;
    final stale = widget.navigationPositionStale;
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
            if (overview && driver != null) driver,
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
            if (heading == null && driver != null) (driver, '#E9A23B'),
            if (passenger != null) (passenger, '#3268C9'),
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
          if (fit || overview) {
            final south = points.map((p) => p.lat).reduce(math.min),
                north = points.map((p) => p.lat).reduce(math.max);
            final west = points.map((p) => p.lng).reduce(math.min),
                east = points.map((p) => p.lng).reduce(math.max);
            await controller.animateCamera(
              south == north && west == east
                  ? ml.CameraUpdate.newLatLngZoom(ll(widget.pickup), 14)
                  : ml.CameraUpdate.newLatLngBounds(
                      ml.LatLngBounds(
                        southwest: ml.LatLng(south, west),
                        northeast: ml.LatLng(north, east),
                      ),
                      left: 48,
                      right: 48,
                      top: 48,
                      bottom: 48,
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
    final legend = [
      if (!kIsWeb) '© Goong',
      if (!navigating && widget.driver != null) 'Vàng: tài xế',
      if (widget.passenger != null) 'Lam: hành khách',
    ].join(' · ');
    return Stack(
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
              : ml.CameraPosition(target: ll(widget.pickup), zoom: 14),
          compassEnabled: !navigating,
          scaleControlEnabled: widget.showScale,
          scaleControlPosition: ml.ScaleControlPosition.bottomLeft,
          tiltGesturesEnabled: !navigating,
          rotateGesturesEnabled: !navigating,
          onMapCreated: (controller) {
            if (attempt == _attempt) _controller = controller;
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
        if (legend.isNotEmpty)
          Positioned(
            left: 8,
            bottom: widget.showScale ? 28 : 8,
            child: PointerInterceptor(
              child: Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(
                    legend,
                    style: const TextStyle(fontSize: 10, color: ink),
                  ),
                ),
              ),
            ),
          ),
        if (widget.showRoute &&
            widget.showRouteEstimate &&
            _error == null &&
            _routeError == null &&
            (_routeLoading || _routeInfo != null))
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: PointerInterceptor(
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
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
                              : 'Lộ trình · ${(_routeInfo!.distanceMeters / 1000).toStringAsFixed(2)} km · ${(_routeInfo!.durationSeconds / 60).ceil()} phút',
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
            top: navigating ? null : 8,
            bottom: navigating ? 36 : null,
            left: 8,
            right: 8,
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
  }
}
