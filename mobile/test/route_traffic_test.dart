import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/data/route_traffic.dart';
import 'package:bragapp/core/data/traffic_service.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/traffic_layer.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:flutter_test/flutter_test.dart';

const bounds = TrafficBounds(105.83, 20.99, 105.86, 21.02);
const a = Place('A', 21, 105.84), b = Place('B', 21, 105.85);
const mid = Place('M', 21, 105.845);

GoongRoute road(List<Place> points) =>
    GoongRoute(points: points, distanceMeters: 1040, durationSeconds: 300);

TrafficJson link(Place start, Place end, double? jam, {bool closed = false}) =>
    {
      'properties': {
        'jamFactor': jam,
        'closed': closed,
        'description': 'Đại Cồ Việt',
        'speedKmh': 17.5,
      },
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          [start.lng, start.lat],
          [end.lng, end.lat],
        ],
      },
    };

RouteTrafficIndex index(
  List<TrafficJson> links, [
  TrafficBounds area = bounds,
]) => RouteTrafficIndex({'features': links}, area);

class _Map extends Fake implements ml.MapLibreMapController {
  int sources = 0;
  final layers = <String, String?>{};
  final frames = <List>[];

  @override
  Future<void> addSource(
    String sourceid,
    ml.SourceProperties properties,
  ) async {
    expect(sourceid, TrafficLayer.sourceId);
    sources++;
  }

  @override
  Future<void> addLineLayer(
    String sourceId,
    String layerId,
    ml.LineLayerProperties properties, {
    String? belowLayerId,
    String? sourceLayer,
    double? minzoom,
    double? maxzoom,
    dynamic filter,
    bool enableInteraction = true,
  }) async {
    expect(enableInteraction, isFalse);
    expect(minzoom, 12);
    expect(layers.containsKey(layerId), isFalse);
    layers[layerId] = belowLayerId;
  }

  @override
  Future<void> setGeoJsonSource(String sourceId, TrafficJson geojson) async {
    expect(sourceId, TrafficLayer.sourceId);
    frames.add(geojson['features'] as List);
  }
}

void main() {
  test('splits inside edges and retains Goong bends with no gaps', () {
    const turn = Place('C', 21.002, 105.85);
    final flow = index([link(a, mid, 2), link(mid, b, 9), link(b, turn, 9)]);
    final parts = flow.summarize(road([a, a, b, turn])).stretches;
    expect(parts, hasLength(2));
    expect(parts.first.coordinates.first, [a.lng, a.lat]);
    expect(parts.first.coordinates.last.first, closeTo(mid.lng, .0001));
    expect(parts.first.coordinates.last, parts.last.coordinates.first);
    expect(parts.last.coordinates[1], [b.lng, b.lat]);
    expect(parts.last.coordinates.last, [turn.lng, turn.lat]);
    expect(parts.last.coordinates, hasLength(3));
    final unknown = index([]).summarize(road([a, b, turn])).stretches.single;
    expect(unknown.coordinates, [
      [a.lng, a.lat],
      [b.lng, b.lat],
      [turn.lng, turn.lat],
    ]);
    expect(unknown.level, TrafficLevel.unknown);
  });

  test(
    'only the current path reaches MapLibre, including after switching',
    () async {
      final map = _Map();
      final layer = TrafficLayer(map, () => null, belowLayer: 'brag-direction');
      const c = Place('C', 21.002, 105.84), d = Place('D', 21.002, 105.85);
      final flow = index([
        link(a, mid, 1),
        link(mid, b, 9),
        link(c, d, 6),
        link(c, a, 8),
      ]);
      await layer.display(flow);
      expect(map.sources, 0);
      await layer.setPath([a, b]);
      expect(map.layers[TrafficLayer.layerId], 'brag-direction');
      expect(map.frames.last.map((f) => f['properties']['trafficColor']), [
        TrafficLevel.clear.hex,
        TrafficLevel.heavy.hex,
      ]);
      for (final feature in map.frames.last) {
        for (final coord in feature['geometry']['coordinates']) {
          expect(coord[1], a.lat);
        }
      }
      await layer.setPath([c, d]);
      final only = map.frames.last.single;
      expect(only['properties']['trafficColor'], TrafficLevel.slow.hex);
      expect(only['geometry']['coordinates'], [
        [c.lng, c.lat],
        [d.lng, d.lat],
      ]);
      expect(only['properties']['speedKmh'], 17.5);
      await Future.wait([
        layer.setPath([a, b]),
        layer.display(null),
      ]);
      expect(map.frames.last, isEmpty);
      await layer.display(flow);
      expect(map.frames.last, hasLength(2));
      await layer.setPath([]);
      expect(map.frames.last, isEmpty);
      expect(map.layers, hasLength(2));
      expect(map.sources, 1);
    },
  );

  test(
    'matches direction, not crossing, opposite or nearby parallel roads',
    () {
      final flow = index([
        link(b, a, 10),
        link(
          const Place('', 20.999, 105.845),
          const Place('', 21.001, 105.845),
          9,
        ),
        link(
          const Place('', 21.0003, 105.84),
          const Place('', 21.0003, 105.85),
          8,
        ),
      ]);
      expect(flow.summarize(road([a, b])).coverage, 0);
      expect(flow.summarize(road([b, a])).worst, TrafficLevel.severe);
      final both = index([link(b, a, 10), link(a, b, 2)]);
      expect(both.summarize(road([a, b])).worst, TrafficLevel.clear);
      expect(both.summarize(road([b, a])).worst, TrafficLevel.severe);
    },
  );

  test('weights by length, keeps order and counts overlapping links once', () {
    final flow = index([link(a, mid, 1), link(a, mid, 1), link(mid, b, 8)]);
    final result = flow.summarize(
      road([a, a, const Place('', 21, 105.841), b]),
    );
    expect(result.coverage, 100);
    expect(result.stretches.map((e) => e.level), [
      TrafficLevel.clear,
      TrafficLevel.heavy,
    ]);
    expect(result.worst, TrafficLevel.heavy);
    expect(result.distanceAt(TrafficLevel.heavy), closeTo(520, 10));
    expect(result.total, closeTo(1040, 5));
    expect(result.stretches.last.street, 'Đại Cồ Việt');
    expect(result.stretches.last.speedKmh, 17.5);
  });

  test('unknown, invalid and out-of-view samples do not become clear', () {
    final route = road([a, b]);
    for (final flow in [
      index([]),
      index([link(a, b, null)]),
      index([
        {'geometry': {}, 'properties': {}},
      ]),
      index([
        {
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [a.lng, a.lat],
              null,
              [b.lng, b.lat],
            ],
          },
          'properties': {'jamFactor': 2},
        },
      ]),
    ]) {
      final result = flow.summarize(route);
      expect(result.coverage, 0);
      expect(result.worst, TrafficLevel.unknown);
    }
    final partial = index([
      link(a, b, 0),
    ], const TrafficBounds(105.83, 20.99, 105.845, 21.02)).summarize(route);
    expect(partial.coverage, closeTo(50, 1));
    expect(partial.unknown, closeTo(520, 10));
    expect(partial.stretches.last.level, TrafficLevel.unknown);
    expect(index([]).summarize(road([])).coverage, 0);
  });

  test('closures take precedence even when the rest of the route is clear', () {
    final result = index([
      link(a, mid, 1),
      link(a, mid, null, closed: true),
      link(mid, b, 1),
    ]).summarize(road([a, b]));
    expect(result.worst, TrafficLevel.closed);
    expect(result.coverage, 100);
  });
}
