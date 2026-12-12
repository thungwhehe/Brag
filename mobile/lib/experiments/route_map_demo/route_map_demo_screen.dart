import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'route_map_demo_data.dart';
import 'route_map_demo_widgets.dart';

class RouteMapDemoScreen extends StatefulWidget {
  const RouteMapDemoScreen({super.key});

  static const path = '/experiments/route-map-demo';

  @override
  State<RouteMapDemoScreen> createState() => _RouteMapDemoScreenState();
}

class _RouteMapDemoScreenState extends State<RouteMapDemoScreen>
    with SingleTickerProviderStateMixin {
  static const _routeSource = 'trial-route';
  static const _motionSource = 'trial-motion';
  static const _stopsSource = 'trial-stops';
  static const _courierImage = 'trial-courier-bike';
  static const _minZoom = 3.0, _maxZoom = 19.0;
  static const _pointFilter = [
    '==',
    ['geometry-type'],
    'Point',
  ];

  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
  )..addListener(_renderProgress);

  ml.MapLibreMapController? _map;
  Timer? _loadTimeout;
  int _attempt = 0;
  bool _ready = false, _reducedMotion = false, _updating = false;
  double? _lastProgress;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (RouteDemoData.tilesKey.isNotEmpty) _watchMapLoad();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _syncAnimation();
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    _progress.dispose();
    // MapLibreMap disposes its controller.
    super.dispose();
  }

  void _watchMapLoad() {
    _loadTimeout?.cancel();
    _loadTimeout = Timer(const Duration(seconds: 25), () {
      if (mounted && !_ready) {
        setState(() => _error = 'Chưa tải được nền Goong. Hãy thử tải lại.');
      }
    });
  }

  void _retry() {
    setState(() {
      _error = null;
      _ready = false;
      _map = null;
      _lastProgress = null;
      _attempt++;
    });
    _progress.reset();
    _watchMapLoad();
  }

  void _syncAnimation() {
    if (!_ready) return;
    if (_reducedMotion) {
      _progress.stop();
      _progress.value = 0.42;
    } else if (!_progress.isAnimating) {
      _progress.repeat();
    }
  }

  Map<String, dynamic> _collection(List<Map<String, dynamic>> features) => {
    'type': 'FeatureCollection',
    'features': features,
  };

  Map<String, dynamic> _line(List<ml.LatLng> points) => {
    'type': 'Feature',
    'properties': <String, dynamic>{},
    'geometry': {
      'type': 'LineString',
      'coordinates': [
        for (final p in points) [p.longitude, p.latitude],
      ],
    },
  };

  Map<String, dynamic> _point(ml.LatLng point, {String? label}) => {
    'type': 'Feature',
    'properties': {'label': ?label},
    'geometry': {
      'type': 'Point',
      'coordinates': [point.longitude, point.latitude],
    },
  };

  Map<String, dynamic> _motionData(double progress) {
    final completed = RouteDemoData.completedPath(progress);
    return _collection([
      if (completed.length > 1) _line(completed),
      _point(completed.last),
    ]);
  }

  Future<void> _loadLayers(
    int attempt,
    EdgeInsets padding,
    Color primary,
  ) async {
    final map = _map;
    if (!mounted || map == null || attempt != _attempt) return;
    final route = RouteDemoData.waypoints;
    final rgb = (primary.toARGB32() & 0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0');
    try {
      await map.addSource(
        _routeSource,
        ml.GeojsonSourceProperties(
          data: _collection([_line(route)]),
          tolerance: 0,
        ),
      );
      await map.addSource(
        _motionSource,
        ml.GeojsonSourceProperties(
          data: _motionData(_progress.value),
          tolerance: 0,
        ),
      );
      await map.addSource(
        _stopsSource,
        ml.GeojsonSourceProperties(
          data: _collection([
            _point(route.first, label: RouteDemoData.startLabel),
            _point(route.last, label: RouteDemoData.endLabel),
          ]),
        ),
      );
      await map.addLineLayer(
        _routeSource,
        'trial-route-dots',
        const ml.LineLayerProperties(
          lineColor: '#C3D1CC',
          lineWidth: 4,
          lineDasharray: [0.1, 2],
          lineCap: 'round',
          lineJoin: 'round',
        ),
        enableInteraction: false,
      );
      await map.addLineLayer(
        _motionSource,
        'trial-route-completed',
        ml.LineLayerProperties(
          lineColor: '#$rgb',
          lineWidth: 5,
          lineCap: 'round',
          lineJoin: 'round',
        ),
        filter: const [
          '==',
          ['geometry-type'],
          'LineString',
        ],
        enableInteraction: false,
      );
      await map.addCircleLayer(
        _stopsSource,
        'trial-route-stop-dots',
        const ml.CircleLayerProperties(
          circleColor: '#172321',
          circleRadius: 7,
          circleStrokeColor: '#F3FBF8',
          circleStrokeWidth: 2,
        ),
        enableInteraction: false,
      );
      await map.addSymbolLayer(
        _stopsSource,
        'trial-route-stop-labels',
        const ml.SymbolLayerProperties(
          textField: ['get', 'label'],
          textFont: ['Roboto Medium'],
          textAnchor: 'bottom',
          textOffset: [0, -1],
          textSize: 13,
          textColor: '#F3FBF8',
          textHaloColor: '#14201C',
          textHaloWidth: 2,
          textAllowOverlap: true,
        ),
        enableInteraction: false,
      );
      final image = await routeDemoCourierImage();
      if (!mounted || attempt != _attempt) return;
      await map.addImage(_courierImage, image);
      await map.addSymbolLayer(
        _motionSource,
        'trial-route-courier',
        const ml.SymbolLayerProperties(
          iconImage: _courierImage,
          iconSize: 1 / 3,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
        filter: _pointFilter,
        enableInteraction: false,
      );
      await map.moveCamera(
        ml.CameraUpdate.newLatLngBounds(
          ml.LatLngBounds(
            southwest: ml.LatLng(
              route.map((p) => p.latitude).reduce(math.min),
              route.map((p) => p.longitude).reduce(math.min),
            ),
            northeast: ml.LatLng(
              route.map((p) => p.latitude).reduce(math.max),
              route.map((p) => p.longitude).reduce(math.max),
            ),
          ),
          left: padding.left,
          top: padding.top,
          right: padding.right,
          bottom: padding.bottom,
        ),
      );
      if (!mounted || attempt != _attempt) return;
      _loadTimeout?.cancel();
      setState(() {
        _ready = true;
        _error = null;
      });
      _syncAnimation();
    } catch (_) {
      if (mounted && attempt == _attempt) {
        _loadTimeout?.cancel();
        setState(
          () => _error = 'Chưa khởi tạo được bản đồ Goong. Hãy thử tải lại.',
        );
      }
    }
  }

  Future<void> _renderProgress() async {
    final map = _map;
    if (map == null || !_ready || _updating || _error != null) return;
    final value = _progress.value;
    final last = _lastProgress;
    if (last != null && (last - value).abs() < 0.0015 && !_reducedMotion) {
      return;
    }

    _updating = true;
    try {
      await map.setGeoJsonSource(_motionSource, _motionData(value));
      if (identical(_map, map)) _lastProgress = value;
    } catch (_) {
      if (mounted && identical(_map, map)) {
        _progress.stop();
        setState(() => _error = 'Chưa cập nhật được tuyến. Hãy thử tải lại.');
      }
    } finally {
      _updating = false;
      // Reduced-motion mode may change the frame while an update is pending.
      if (mounted &&
          identical(_map, map) &&
          _reducedMotion &&
          value != _progress.value) {
        unawaited(_renderProgress());
      }
    }
  }

  void _zoomBy(double step) {
    final map = _map;
    final camera = map?.cameraPosition;
    if (map == null || camera == null) return;
    final zoom = (camera.zoom + step).clamp(_minZoom, _maxZoom);
    unawaited(map.moveCamera(ml.CameraUpdate.zoomTo(zoom)));
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    final primary = Theme.of(context).colorScheme.primary;
    return Scaffold(
      backgroundColor: const Color(0xFF131918),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final safeArea = MediaQuery.paddingOf(context);
          final side = math.min(64.0, constraints.maxWidth * 0.18);
          final top = constraints.maxHeight < 450 ? 124.0 : 172.0;
          final padding = EdgeInsets.fromLTRB(
            side + safeArea.left,
            top + safeArea.top,
            side + safeArea.right,
            86 + safeArea.bottom,
          );

          return Stack(
            fit: StackFit.expand,
            children: [
              if (RouteDemoData.tilesKey.isNotEmpty)
                ml.MapLibreMap(
                  key: ValueKey(attempt),
                  styleString: RouteDemoData.basemapUrl,
                  initialCameraPosition: const ml.CameraPosition(
                    target: ml.LatLng(21.024, 105.846),
                    zoom: 14,
                  ),
                  minMaxZoomPreference: const ml.MinMaxZoomPreference(
                    _minZoom,
                    _maxZoom,
                  ),
                  rotateGesturesEnabled: false,
                  tiltGesturesEnabled: false,
                  compassEnabled: false,
                  attributionButtonPosition:
                      ml.AttributionButtonPosition.bottomLeft,
                  onMapCreated: (map) => _map = map,
                  onStyleLoadedCallback: () =>
                      unawaited(_loadLayers(attempt, padding, primary)),
                ),
              SafeArea(
                minimum: const EdgeInsets.all(16),
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.min(
                            332,
                            constraints.maxWidth - safeArea.horizontal - 32,
                          ),
                        ),
                        child: PointerInterceptor(
                          child: const RouteDemoOrderCard(),
                        ),
                      ),
                    ),
                    if (_ready)
                      Positioned(
                        right: 0,
                        bottom: 26,
                        child: PointerInterceptor(
                          child: RouteDemoZoomControls(onZoom: _zoomBy),
                        ),
                      ),
                    if (RouteDemoData.tilesKey.isEmpty)
                      const Center(
                        child: Text(
                          'Chưa cấu hình GOONG_MAPTILES_KEY.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white),
                        ),
                      )
                    else if (_error case final error?)
                      Center(
                        child: PointerInterceptor(
                          child: Material(
                            color: const Color(0xFF203530),
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    error,
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  FilledButton(
                                    onPressed: _retry,
                                    child: const Text('Thử lại'),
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
            ],
          );
        },
      ),
    );
  }
}
