import 'dart:math' as math;

import '../../core/data/goong_service.dart';
import '../../core/models.dart';

class RouteMatch {
  const RouteMatch(this.along, this.offset, this.bearing, this.position);
  final double along, offset, bearing;
  final Place position;
}

/// Distances along the road geometry, including the start of each instruction.
class RouteProgress {
  RouteProgress(this.route) {
    for (var i = 1; i < route.points.length; i++) {
      final (x, y) = _meters(route.points[i - 1], route.points[i]);
      cumulative.add(cumulative.last + math.sqrt(x * x + y * y));
    }
    var minimum = 0.0;
    for (final turn in route.turns) {
      final along = match(
        turn.start,
        previous: minimum,
        minimum: minimum,
      ).along;
      turns.add((along, turn));
      minimum = along;
    }
  }
  final GoongRoute route;
  final cumulative = <double>[0];
  final turns = <(double, GoongTurn)>[];

  static (double, double) _meters(Place a, Place b) => (
    (b.lng - a.lng) * 111195 * math.cos((a.lat + b.lat) * math.pi / 360),
    (b.lat - a.lat) * 111195,
  );

  RouteMatch match(Place fix, {double? previous, double minimum = 0}) {
    var best = RouteMatch(0, double.infinity, 0, fix);
    for (var i = 1; i < route.points.length; i++) {
      if (cumulative[i] < minimum) continue;
      final a = route.points[i - 1], b = route.points[i];
      final (x, y) = _meters(a, b);
      final (px, py) = _meters(a, fix);
      final length = cumulative[i] - cumulative[i - 1];
      if (length == 0) continue;
      final lower = ((minimum - cumulative[i - 1]) / length).clamp(0.0, 1.0);
      final t = ((px * x + py * y) / (length * length)).clamp(lower, 1.0);
      final dx = px - t * x, dy = py - t * y;
      final offset = math.sqrt(dx * dx + dy * dy);
      final along = cumulative[i - 1] + t * length;
      // At intersections favour continuity when both segments fit the GPS fix.
      if (previous != null && (offset - best.offset).abs() < 3) {
        if ((along - previous).abs() >= (best.along - previous).abs()) continue;
      } else if (offset >= best.offset) {
        continue;
      }
      best = RouteMatch(
        along,
        offset,
        math.atan2(x, y) * 180 / math.pi,
        Place(
          'Vị trí tài xế',
          a.lat + t * (b.lat - a.lat),
          a.lng + t * (b.lng - a.lng),
        ),
      );
    }
    return best;
  }

  List<Place> remainingPoints(double along) {
    if (along <= 0) return route.points;
    final next = cumulative.indexWhere((distance) => distance > along);
    if (next == -1) return const [];
    final start = route.points[next - 1], end = route.points[next];
    final fraction =
        (along - cumulative[next - 1]) /
        (cumulative[next] - cumulative[next - 1]);
    return [
      Place(
        '',
        start.lat + (end.lat - start.lat) * fraction,
        start.lng + (end.lng - start.lng) * fraction,
      ),
      ...route.points.skip(next),
    ];
  }

  (double, GoongTurn)? nextTurn(double along) {
    for (final (at, turn) in turns) {
      if (at > along + 4) return (at - along, turn);
    }
    return null;
  }
}
