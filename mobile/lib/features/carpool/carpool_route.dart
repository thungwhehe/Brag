import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/data/goong_service.dart';
import '../../core/models.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/theme.dart';
import '../driver/route_progress.dart';
import 'carpool_repository.dart';

/// Directed travel times with fixed start and end. The result indexes the matrix.
/// The booking limit of eight keeps this O(n² 2ⁿ) search bounded.
List<int>? pickupOrder(List<List<double>> times) {
  final end = times.length - 1;
  if (end < 1 || end > 9 || times.any((row) => row.length != times.length)) {
    return null;
  }
  final cache = <(int, int), double>{};
  final next = <(int, int), int>{};
  double cost(int at, int left) {
    if (left == 0) return times[at][end];
    final key = (at, left);
    if (cache.containsKey(key)) return cache[key]!;
    var best = double.infinity;
    for (var i = 1; i < end; i++) {
      if (left & (1 << i) == 0) continue;
      final candidate = times[at][i] + cost(i, left ^ (1 << i));
      if (candidate < best) {
        best = candidate;
        next[key] = i;
      }
    }
    return cache[key] = best;
  }

  var left = (1 << end) - 2, at = 0;
  if (!cost(at, left).isFinite) return null;
  final order = <int>[];
  while (left != 0) {
    at = next[(at, left)]!;
    order.add(at);
    left ^= 1 << at;
  }
  return order;
}

typedef PickupStop = ({String name, Place place});

class PoolPlan {
  PoolPlan(
    this.direct,
    this.route,
    this.stops,
    this.byPosition, {
    this.startsWithPickup = false,
  });
  final bool startsWithPickup;
  int secondsTo(int index) => route.legSeconds
      .take(index + (startsWithPickup ? 0 : 1))
      .fold(0, (a, b) => a + b);
  final GoongRoute direct, route;
  final List<PickupStop> stops;
  final bool byPosition;

  static Future<PoolPlan> load(
    GoongService service,
    CarpoolTrip trip,
    List<PickupStop> stops,
  ) async {
    final start = trip.origin, end = trip.destination;
    final direct = await service.route(start, end);
    if (direct.points.length < 2) throw const AppFailure('Chưa có đường đi.');
    if (stops.isEmpty) return PoolPlan(direct, direct, [], false);
    // Several passengers may share a pickup. A zero-length leg is not
    // consistently returned by Directions, so visit each coordinate once.
    final grouped = <(double, double), PickupStop>{};
    for (final stop in stops) {
      final key = (stop.place.lat, stop.place.lng);
      final prior = grouped[key];
      grouped[key] = prior == null
          ? stop
          : (name: '${prior.name}, ${stop.name}', place: stop.place);
    }
    final atStart = grouped.remove((start.lat, start.lng));
    final atEnd = grouped.remove((end.lat, end.lng));
    final via = grouped.values.toList();
    final ordered = [...via];
    var byPosition = false;
    if (via.length > 1) {
      List<int>? order;
      try {
        order = pickupOrder(
          await service.matrix([start, ...via.map((s) => s.place), end]),
        );
      } catch (_) {
        // Fall back to distance along the road when the matrix is unavailable.
      }
      if (order == null) {
        final progress = RouteProgress(direct);
        byPosition = true;
        ordered.sort(
          (a, b) => progress
              .match(a.place)
              .along
              .compareTo(progress.match(b.place).along),
        );
      } else {
        for (final (i, index) in order.indexed) {
          ordered[i] = via[index - 1];
        }
      }
    }
    final route = ordered.isEmpty
        ? direct
        : await service.itinerary([start, ...ordered.map((s) => s.place), end]);
    return PoolPlan(
      direct,
      route,
      [?atStart, ...ordered, ?atEnd],
      byPosition,
      startsWithPickup: atStart != null,
    );
  }
}

class CarpoolItinerary extends ConsumerStatefulWidget {
  const CarpoolItinerary({
    super.key,
    required this.trip,
    required this.stops,
    required this.owner,
  });
  final CarpoolTrip trip;
  final List<PickupStop> stops;
  final bool owner;
  @override
  ConsumerState<CarpoolItinerary> createState() => _CarpoolItineraryState();
}

class _CarpoolItineraryState extends ConsumerState<CarpoolItinerary> {
  late Future<PoolPlan> plan = load();
  Future<PoolPlan> load() =>
      PoolPlan.load(ref.read(goongProvider), widget.trip, widget.stops);
  String km(double meters) =>
      '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  String arrival(int seconds) {
    final time = widget.trip.departure.add(
      Duration(minutes: (seconds / 60).ceil()),
    );
    final nextDay = time.day != widget.trip.departure.day;
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}${nextDay ? ' (+1 ngày)' : ''}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PoolPlan>(
    future: plan,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton.icon(
          onPressed: () => setState(() => plan = load()),
          icon: const Icon(Icons.refresh),
          label: const Text('Chưa có lộ trình · Thử lại'),
        );
      }
      final data = snapshot.data;
      if (data == null) return const LinearProgressIndicator();
      final route = data.route;
      final progress = RouteProgress(data.direct);
      final extra = route.distanceMeters - data.direct.distanceMeters;
      final delay = route.durationSeconds - data.direct.durationSeconds;
      Widget map(bool full) => RideMap(
        pickup: widget.trip.origin,
        destination: widget.trip.destination,
        showRouteEstimate: false,
        scene: MapScene(
          plan: route,
          controls: full,
          carpool: true,
          stops: [for (final stop in data.stops) stop.place],
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(radiusCard),
            child: SizedBox(
              height: 255,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  map(false),
                  Positioned(
                    right: 10,
                    top: 10,
                    child: IconButton.filledTonal(
                      tooltip: 'Xem toàn tuyến',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: ink,
                      ),
                      icon: const Icon(Icons.fullscreen),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: const Text('Lộ trình xe ghép'),
                            ),
                            body: map(true),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${km(route.distanceMeters)}  ·  ${(route.durationSeconds / 60).ceil()} phút  ·  Đến khoảng ${arrival(route.durationSeconds.ceil())}',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: brandGreen,
            ),
          ),
          if (data.stops.isNotEmpty) ...[
            Text(
              'Đón khách thêm ${km(extra.clamp(0.0, double.infinity))} · ${(delay.clamp(0.0, double.infinity) / 60).ceil()} phút',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 12),
            Text(
              widget.owner ? 'Thứ tự đón gợi ý' : 'Điểm đón của bạn',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            for (final (i, stop) in data.stops.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 15,
                  backgroundColor: brandGreen,
                  foregroundColor: Colors.white,
                  child: Text('${i + 1}'),
                ),
                title: Text(stop.name),
                subtitle: Text(
                  stop.place.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  arrival(data.secondsTo(i)),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            for (final (i, s) in data.stops.indexed)
              if (progress.match(s.place).offset > 500)
                Text(
                  'Điểm ${i + 1} cách tuyến chính ${km(progress.match(s.place).offset)}. Hãy kiểm tra lại điểm hẹn.',
                  style: const TextStyle(color: danger),
                ),
            Text(
              data.byPosition
                  ? 'Xếp theo vị trí dọc tuyến do thiếu thời gian giữa các điểm.'
                  : widget.owner
                  ? 'Giờ dự kiến tính từ lúc khởi hành theo lịch.'
                  : 'Giờ dự kiến theo lịch, chưa tính các điểm đón khác.',
              style: const TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ],
      );
    },
  );
}
