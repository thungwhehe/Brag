import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../data/traffic_service.dart';
import '../data/route_traffic.dart';
import '../models.dart';
import 'traffic_controller.dart';

/// The only traffic geometry sent to MapLibre is the active Goong path.
/// Other HERE links are used for matching and alternative route summaries only.
class TrafficLayer implements TrafficRenderer {
  TrafficLayer(this.map, this.visible, {required this.belowLayer});
  static const sourceId = 'here-traffic-source', layerId = 'here-traffic-layer';
  static const _empty = {'type': 'FeatureCollection', 'features': <dynamic>[]};
  final ml.MapLibreMapController map;
  final Rect? Function() visible;
  final String belowLayer;
  Future<void> _writes = Future.value();
  int _version = 0;
  bool _sourceAdded = false,
      _borderAdded = false,
      _installed = false,
      _drawn = false;
  List<Place> _path = const [];
  RouteTrafficIndex? _flow;
  bool get hasPath => _path.length >= 2;

  Future<void> setPath(List<Place> path) {
    _path = path;
    return display(hasPath ? _flow : null);
  }

  @override
  Future<TrafficViewport?> viewport() async {
    final rect = visible(), zoom = map.cameraPosition?.zoom;
    if (rect == null || rect.isEmpty || zoom == null || !zoom.isFinite) {
      return null;
    }
    if (zoom < 12) return (zoom: zoom, bounds: const TrafficBounds(0, 0, 0, 0));
    // Unproject all corners, including rotated/tilted maps, without the sheet.
    final points = await Future.wait([
      for (final p in [
        rect.topLeft,
        rect.topRight,
        rect.bottomRight,
        rect.bottomLeft,
      ])
        map.toLatLng(math.Point<double>(p.dx, p.dy)),
    ]);
    final lng = points.map((p) => p.longitude),
        lat = points.map((p) => p.latitude);
    return (
      zoom: zoom,
      bounds: TrafficBounds(
        lng.reduce(math.min),
        lat.reduce(math.min),
        lng.reduce(math.max),
        lat.reduce(math.max),
      ),
    );
  }

  Future<void> _install() async {
    if (!_sourceAdded) {
      await map.addSource(
        sourceId,
        const ml.GeojsonSourceProperties(data: _empty, tolerance: 0),
      );
      _sourceAdded = true;
    }
    if (!_borderAdded) {
      await map.addLineLayer(
        sourceId,
        '$layerId-border',
        const ml.LineLayerProperties(
          lineColor: '#143B35',
          lineWidth: 10,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        belowLayerId: belowLayer,
        minzoom: 12,
        enableInteraction: false,
      );
      _borderAdded = true;
    }
    await map.addLineLayer(
      sourceId,
      layerId,
      const ml.LineLayerProperties(
        lineColor: ['get', 'trafficColor'],
        lineWidth: 6,
        lineJoin: 'round',
        lineCap: 'round',
      ),
      belowLayerId: belowLayer,
      minzoom: 12,
      enableInteraction: false,
    );
    _installed = true;
  }

  @override
  Future<void> display(RouteTrafficIndex? flow) {
    _flow = flow;
    final version = ++_version;
    final operation = _writes.then((_) async {
      if (version != _version) return;
      if (flow == null || !hasPath) {
        if (_drawn) await map.setGeoJsonSource(sourceId, _empty);
        _drawn = false;
        return;
      }
      if (!_installed) await _install();
      if (version != _version) return;
      final parts = flow.matchPath(_path).stretches;
      await map.setGeoJsonSource(sourceId, {
        'type': 'FeatureCollection',
        'features': [
          for (final part in parts)
            {
              'type': 'Feature',
              'properties': {
                'trafficColor': part.level.hex,
                if (part.street != null) 'description': part.street,
                if (part.speedKmh != null) 'speedKmh': part.speedKmh,
                if (part.freeFlowKmh != null) 'freeFlowKmh': part.freeFlowKmh,
              },
              'geometry': {
                'type': 'LineString',
                'coordinates': part.coordinates,
              },
            },
        ],
      });
      _drawn = parts.isNotEmpty;
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  Future<TrafficJson?> hit(math.Point<double> point) async {
    if (!_drawn || !hasPath) return null;
    final version = _version;
    final area = Rect.fromCircle(center: Offset(point.x, point.y), radius: 7);
    try {
      final hits = await map.queryRenderedFeaturesInRect(area, [layerId], null);
      if (hits.isEmpty || version != _version) return null;
      return Map<String, dynamic>.from(hits.first['properties'] as Map);
    } catch (_) {
      return null;
    }
  }
}
