import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../models.dart';
import 'goong_service.dart';
import 'traffic_service.dart';

/// An approximate stretch along the Goong polyline, in travel order.
class TrafficStretch {
  const TrafficStretch(
    this.level,
    this.meters,
    this.street,
    this.speedKmh,
    this.freeFlowKmh,
    this.coordinates,
  );

  /// Goong vertices with interpolated boundaries, in GeoJSON order.
  final List<List<double>> coordinates;
  final TrafficLevel level;
  final double meters;
  final String? street;
  final double? speedKmh, freeFlowKmh;
}

class RouteTraffic {
  RouteTraffic(this.stretches);
  final List<TrafficStretch> stretches;

  late final double total = stretches.fold<double>(0, (s, p) => s + p.meters);
  late final double unknown = distanceAt(TrafficLevel.unknown);
  double distanceAt(TrafficLevel level) => stretches
      .where((s) => s.level == level)
      .fold<double>(0, (s, p) => s + p.meters);

  // Report the worst observed level, never silently average away a closure.
  late final TrafficLevel worst = stretches.fold(TrafficLevel.unknown, (
    level,
    p,
  ) {
    if (p.level == TrafficLevel.unknown) return level;
    return level == TrafficLevel.unknown || p.level.index > level.index
        ? p.level
        : level;
  });

  int get coverage => total == 0 || worst == TrafficLevel.unknown
      ? 0
      : unknown == 0
      ? 100
      : (100 * (1 - unknown / total)).round().clamp(1, 99);
}

class _Link {
  _Link(
    this.start,
    this.vector,
    this.level,
    this.street,
    this.speed,
    this.freeFlow,
  );
  final Offset start, vector;
  final TrafficLevel level;
  final String? street;
  final double? speed, freeFlow;
  late final double length = vector.distance;
  late final Offset direction = vector / length;
}

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

/// Only the current, successfully rendered viewport. Never persists flow data.
class RouteTrafficIndex {
  RouteTrafficIndex(TrafficJson flow, TrafficBounds area)
    : _origin = Offset(area.west, area.south),
      _longitude =
          111195 * math.cos((area.south + area.north) * math.pi / 360) {
    _extent = _project(area.east, area.north);
    for (final feature in flow['features'] as List) {
      if (feature is! Map) continue;
      final props = feature['properties'], geometry = feature['geometry'];
      if (props is! Map ||
          geometry is! Map ||
          geometry['type'] != 'LineString') {
        continue;
      }
      final points = geometry['coordinates'];
      if (points is! List) continue;
      final level = TrafficLevel.from(props);
      final name = props['description']?.toString().trim();
      final speed = props['speedKmh'], freeFlow = props['freeFlowKmh'];
      Offset? previous;
      for (final point in points) {
        final start = previous;
        previous = null;
        if (point is! List ||
            point.length < 2 ||
            point[0] is! num ||
            point[1] is! num) {
          continue;
        }
        final end = _project(point[0], point[1]);
        if (!end.isFinite) continue;
        previous = end;
        if (start == null || start == end) continue;
        final link = _Link(
          start,
          end - start,
          level,
          name == null || name.isEmpty ? null : name,
          speed is num && speed.isFinite && speed >= 0
              ? speed.toDouble()
              : null,
          freeFlow is num && freeFlow.isFinite && freeFlow >= 0
              ? freeFlow.toDouble()
              : null,
        );
        // Index at most every half cell so the 3x3 search covers long links too.
        if (link.length > 60000) continue;
        final steps = (link.length / (_cell / 2)).ceil();
        for (var j = 0; j <= steps; j++) {
          final p = start + link.vector * (j / steps);
          final key = ((p.dx / _cell).floor(), (p.dy / _cell).floor());
          final bucket = _grid[key] ??= [];
          if (bucket.lastOrNull != link) bucket.add(link);
        }
      }
    }
  }

  static const _cell = 48.0;
  final _grid = <(int, int), List<_Link>>{};
  final Offset _origin;
  final double _longitude;
  late final Offset _extent;

  Offset _project(num lng, num lat) =>
      Offset((lng - _origin.dx) * _longitude, (lat - _origin.dy) * 111195);

  _Link? _nearest(Offset p, Offset direction) {
    if (p.dx < 0 || p.dy < 0 || p.dx > _extent.dx || p.dy > _extent.dy) {
      return null;
    }
    final x = (p.dx / _cell).floor(), y = (p.dy / _cell).floor();
    _Link? best;
    var score = 12.0;
    for (var i = x - 1; i <= x + 1; i++) {
      for (var j = y - 1; j <= y + 1; j++) {
        final bucket = _grid[(i, j)];
        if (bucket == null) continue;
        for (final link in bucket) {
          final alignment = _dot(direction, link.direction);
          if (alignment < .84) continue; // Opposite lane or crossing street.
          final from = p - link.start;
          final along = _dot(from, link.direction);
          if (along < -1 || along > link.length + 1) continue;
          final offset = (from - link.direction * along).distance;
          final candidate = offset + 12 * (1 - alignment);
          if (candidate < score ||
              (best != null &&
                  candidate == score &&
                  link.level == TrafficLevel.closed)) {
            score = candidate;
            best = link;
          }
        }
      }
    }
    return best;
  }

  RouteTraffic summarize(GoongRoute route) => matchPath(route.points);

  RouteTraffic matchPath(List<Place> points) {
    final parts = <TrafficStretch>[];
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final start = _project(a.lng, a.lat), end = _project(b.lng, b.lat);
      if (start == end) continue;
      final vector = end - start;
      final length = vector.distance;
      final direction = vector / length;
      // Sample physical distance, not vertex count. A sample contributes once,
      // even where multiple HERE links overlap.
      final steps = (length / 10).ceil().clamp(1, 6000);
      final meters = length / steps;
      for (var j = 0; j < steps; j++) {
        final hit = _nearest(
          start + direction * ((j + .5) * meters),
          direction,
        );
        final level = hit?.level ?? TrafficLevel.unknown;
        final street = level == TrafficLevel.unknown ? null : hit?.street;
        final speed = level == TrafficLevel.unknown ? null : hit?.speed;
        final freeFlow = level == TrafficLevel.unknown ? null : hit?.freeFlow;
        final last = parts.lastOrNull;
        if (last != null &&
            last.level == level &&
            last.street == street &&
            last.speedKmh == speed &&
            last.freeFlowKmh == freeFlow) {
          parts.last = TrafficStretch(
            level,
            last.meters + meters,
            street,
            speed,
            freeFlow,
            last.coordinates,
          );
        } else {
          // Adjacent runs share the same boundary. Keep bends from the original
          // Goong line, without adding a vertex for every 10 m sample.
          final boundary = j == 0
              ? [a.lng, a.lat]
              : [
                  a.lng + (b.lng - a.lng) * j / steps,
                  a.lat + (b.lat - a.lat) * j / steps,
                ];
          if (last != null && j > 0) last.coordinates.add(boundary);
          parts.add(
            TrafficStretch(level, meters, street, speed, freeFlow, [boundary]),
          );
        }
      }
      parts.last.coordinates.add([b.lng, b.lat]);
    }
    return RouteTraffic(parts);
  }
}
