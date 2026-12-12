import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../data/traffic_service.dart';
import 'traffic_controller.dart';

/// A single GeoJSON source and layer per MapLibre style. Only the source
/// contents change on refresh. Do not keep a second copy of the response.
class TrafficLayer implements TrafficRenderer {
  TrafficLayer(this.map, this.visible, {required this.routeLayer});
  static const sourceId = 'here-traffic-source', layerId = 'here-traffic-layer';
  static const _empty = {'type': 'FeatureCollection', 'features': <dynamic>[]};
  final ml.MapLibreMapController map;
  final Rect? Function() visible;
  final String routeLayer;
  Future<void>? _installation;
  Future<void> _writes = Future.value();
  bool _sourceAdded = false, _drawn = false;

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

  Future<String> _anchor() async {
    try {
      final style = jsonDecode(await map.getStyle() ?? '{}');
      for (final layer in style['layers'] as List) {
        final id = layer['id'];
        if (id == routeLayer) break;
        if (layer['type'] == 'symbol' && id is String) return id;
      }
    } catch (_) {
      // Some SDK versions only expose layer names.
      final ids = await map.getLayerIds();
      for (final id in ids) {
        if (id == routeLayer) break;
        if (id is String &&
            RegExp('label|poi|place-name', caseSensitive: false).hasMatch(id)) {
          return id;
        }
      }
    }
    return routeLayer;
  }

  Future<void> _install() async {
    final anchor = await _anchor();
    if (!_sourceAdded) {
      await map.addGeoJsonSource(sourceId, _empty);
      _sourceAdded = true;
    }
    await map.addLineLayer(
      sourceId,
      layerId,
      const ml.LineLayerProperties(
        lineColor: ['get', 'trafficColor'],
        lineWidth: [
          'interpolate',
          ['linear'],
          ['zoom'],
          12,
          2,
          15,
          4,
          18,
          7,
        ],
        lineCap: 'round',
        lineJoin: 'round',
        lineOpacity: .92,
      ),
      belowLayerId: anchor,
      minzoom: 12,
      enableInteraction: false,
    );
  }

  @override
  Future<void> display(TrafficJson? collection) {
    final data = collection ?? _empty;
    final features = data['features'] as List;
    for (final feature in features) {
      final props = feature['properties'] as Map;
      props['trafficColor'] = TrafficLevel.from(props).hex;
    }
    // Serialize clearing and writing even when a toggle interrupts installation.
    final operation = _writes.then((_) async {
      if (features.isEmpty && !_drawn) return;
      try {
        await (_installation ??= _install());
      } catch (_) {
        _installation = null;
        rethrow;
      }
      await map.setGeoJsonSource(sourceId, data);
      _drawn = features.isNotEmpty;
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  Future<TrafficJson?> hit(
    math.Point<double> point, {
    required bool choosingRoute,
  }) async {
    if (!_drawn) return null;
    final area = Rect.fromCircle(center: Offset(point.x, point.y), radius: 7);
    try {
      if (choosingRoute &&
          (await map.queryRenderedFeaturesInRect(area, [
            'brag-route-line',
            'brag-muted',
          ], null)).isNotEmpty) {
        return null;
      }
      final hits = await map.queryRenderedFeaturesInRect(area, [layerId], null);
      if (hits.isEmpty) return null;
      return Map<String, dynamic>.from(hits.first['properties'] as Map);
    } catch (_) {
      return null;
    }
  }
}
