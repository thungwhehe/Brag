import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../app/providers.dart';
import '../models.dart';
import '../data/goong_service.dart';
import 'theme.dart';

class GoongRideMap extends ConsumerStatefulWidget {
  const GoongRideMap({
    super.key,
    required this.pickup,
    required this.destination,
    this.driver,
    this.passenger,
    this.navigationBearing,
    this.navigationRoute,
    this.onTap,
    this.showRoute = true,
    this.showPickup = true,
    this.showDestination = true,
  });
  final Place pickup, destination;
  final Place? driver, passenger;
  final double? navigationBearing;
  final GoongRoute? navigationRoute;
  final bool showRoute, showPickup, showDestination;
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
    if (widget.navigationBearing != null) {
      if (oldWidget.navigationRoute != widget.navigationRoute ||
          oldWidget.passenger != widget.passenger ||
          oldWidget.driver != widget.driver ||
          oldWidget.navigationBearing != widget.navigationBearing) {
        _draw();
      }
      return;
    }
    if (!same(oldWidget.pickup, widget.pickup) ||
        !same(oldWidget.destination, widget.destination) ||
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
    _routeDebounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final route = await service.route(from, to);
        if (!mounted || version != _routeVersion) return;
        setState(() {
          _route = route.points;
          _routeInfo = route;
          _routeLoading = false;
          _routeError = null;
        });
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

  Future<void> _styleLoaded(int attempt) async {
    final controller = _controller;
    if (controller == null) return;
    try {
      _renderedRoute = null;
      await controller.addSource(
        'brag-route',
        ml.GeojsonSourceProperties(data: routeData([]), tolerance: 0),
      );
      await controller.addLineLayer(
        'brag-route',
        'brag-route-line',
        const ml.LineLayerProperties(
          lineColor: '#087F5B',
          lineWidth: 5,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        enableInteraction: false,
      );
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
    final route = widget.navigationRoute?.points ?? _route;
    final pickup = widget.pickup,
        destination = widget.destination,
        driver = widget.driver,
        passenger = widget.passenger;
    final showPickup = widget.showPickup,
        showDestination = widget.showDestination;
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
            if (driver != null) (driver, '#E9A23B'),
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
          if (widget.navigationBearing case final bearing?) {
            await controller.animateCamera(
              ml.CameraUpdate.newCameraPosition(
                ml.CameraPosition(
                  target: ll(driver ?? pickup),
                  zoom: 17,
                  tilt: 55,
                  bearing: bearing,
                ),
              ),
            );
            return;
          }
          if (fit &&
              mounted &&
              controller == _controller &&
              version == _drawVersion) {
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
    return Stack(
      fit: StackFit.expand,
      children: [
        ml.MapLibreMap(
          key: ValueKey(_attempt),
          styleString: Uri.https(
            'tiles.goong.io',
            '/assets/goong_map_web.json',
            {'api_key': tilesKey},
          ).toString(),
          initialCameraPosition: ml.CameraPosition(
            target: ll(
              widget.navigationBearing == null
                  ? widget.pickup
                  : widget.driver ?? widget.pickup,
            ),
            zoom: widget.navigationBearing == null ? 14 : 17,
            bearing: widget.navigationBearing ?? 0,
            tilt: widget.navigationBearing == null ? 0 : 55,
          ),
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
        Positioned(
          left: 8,
          bottom: 8,
          child: PointerInterceptor(
            child: Material(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  widget.passenger == null
                      ? '© Goong · Vàng: tài xế'
                      : '© Goong · Vàng: tài xế · Lam: hành khách',
                  style: const TextStyle(fontSize: 10, color: ink),
                ),
              ),
            ),
          ),
        ),
        if (widget.showRoute &&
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
                              ? 'Đang tìm lộ trình ô tô…'
                              : 'Lộ trình ô tô · ${(_routeInfo!.distanceMeters / 1000).toStringAsFixed(2)} km · ${(_routeInfo!.durationSeconds / 60).ceil()} phút',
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
            top: 8,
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
                          setState(() {
                            _ready = false;
                            _controller = null;
                            _error = null;
                            _routeError = null;
                            _attempt++;
                          });
                          _watchLoad();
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
