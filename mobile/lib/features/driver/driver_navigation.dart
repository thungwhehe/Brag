import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/goong_ride_map.dart';
import '../../core/ui/theme.dart';
import 'route_progress.dart';

class DriverNavigation extends ConsumerStatefulWidget {
  const DriverNavigation({
    super.key,
    required this.ride,
    this.fix,
    this.gpsError,
    this.retryGps,
  });
  final Ride ride;
  final Position? fix;
  final String? gpsError;
  final VoidCallback? retryGps;

  @override
  ConsumerState<DriverNavigation> createState() => _DriverNavigationState();
}

class _DriverNavigationState extends ConsumerState<DriverNavigation> {
  RouteProgress? progress;
  RouteMatch? match;
  bool loading = false;
  int deviations = 0;
  double furthest = 0;
  String? routeError;
  DateTime? requested;
  int version = 0;
  Timer? rerouteTimer;
  bool get toPickup => widget.ride.status == RideStatus.accepted;
  Place get target => toPickup ? widget.ride.pickup : widget.ride.destination;
  Place get position {
    final p = widget.fix;
    if (p != null) return Place('Vị trí tài xế', p.latitude, p.longitude);
    return toPickup
        ? widget.ride.driverPosition ?? widget.ride.pickup
        : widget.ride.pickup;
  }

  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void didUpdateWidget(covariant DriverNavigation old) {
    super.didUpdateWidget(old);
    if (old.fix == widget.fix) return;
    if (old.fix == null && widget.fix != null) {
      _request(); // Replace a preview route with the actual GPS origin.
    } else if (widget.fix != null) {
      _updateProgress();
    }
  }

  Future<void> _request() async {
    rerouteTimer?.cancel();
    final id = ++version;
    requested = DateTime.now();
    setState(() {
      loading = true;
      routeError = null;
    });
    try {
      final route = await ref.read(goongProvider).route(position, target);
      if (!mounted || id != version) return;
      setState(() {
        progress = RouteProgress(route);
        match = null;
        furthest = 0;
        deviations = 0;
        loading = false;
        _updateProgress();
      });
    } catch (_) {
      if (!mounted || id != version) return;
      setState(() {
        loading = false;
        routeError = 'Chưa tải được tuyến đường';
      });
    }
  }

  void _updateProgress() {
    final path = progress;
    if (path != null && path.route.points.length > 1) {
      final m = path.match(position, previous: match?.along);
      match = m;
      final off =
          m.offset > math.max(35.0, (widget.fix?.accuracy ?? 0) * 1.5) ||
          m.along < furthest - 60;
      deviations = off ? deviations + 1 : 0;
      if (!off) furthest = math.max(furthest, m.along);
    } else if (path != null &&
        Geolocator.distanceBetween(
              position.lat,
              position.lng,
              target.lat,
              target.lng,
            ) >
            40) {
      deviations++;
    }
    rerouteTimer?.cancel();
    if (loading ||
        widget.fix == null ||
        (deviations < 2 && routeError == null)) {
      return;
    }
    final remaining =
        const Duration(seconds: 6) - DateTime.now().difference(requested!);
    rerouteTimer = Timer(remaining.isNegative ? Duration.zero : remaining, () {
      if (mounted && widget.fix != null) _request();
    });
  }

  @override
  void dispose() {
    rerouteTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = progress, m = match, fix = widget.fix;
    final next = m == null ? null : path?.nextTurn(m.along);
    final left = m == null
        ? 0.0
        : math.max(0.0, path!.cumulative.last - m.along);
    final meters = next?.$1 ?? left;
    final distance = meters >= 1000
        ? '${(meters / 1000).toStringAsFixed(1)} km'
        : '${meters.round()} m';
    final goal = toPickup ? 'điểm đón' : 'điểm trả';
    final near =
        fix != null &&
        Geolocator.distanceBetween(
              fix.latitude,
              fix.longitude,
              target.lat,
              target.lng,
            ) <
            25 &&
        left < 50;
    final heading =
        fix != null && fix.speed > 1 && fix.heading.isFinite && fix.heading >= 0
        ? fix.heading
        : m?.bearing ?? 0.0;
    final turn = next?.$2.maneuver ?? '';
    final instruction = loading
        ? 'Đang tính lộ trình đến $goal…'
        : routeError ??
              (deviations > 0
                  ? 'Đang kiểm tra vị trí trên tuyến…'
                  : near
                  ? 'Đã ở gần $goal'
                  : next != null
                  ? '$distance · ${next.$2.instruction}'
                  : 'Theo tuyến đến $goal · $distance');
    return Column(
      children: [
        Material(
          color: brandGreen,
          child: ListTile(
            dense: true,
            textColor: Colors.white,
            iconColor: Colors.white,
            leading: Icon(
              turn.contains('left')
                  ? Icons.turn_left
                  : turn.contains('right')
                  ? Icons.turn_right
                  : Icons.navigation,
            ),
            title: Text(instruction),
            subtitle: Text(
              widget.gpsError ??
                  (fix == null
                      ? 'Xem trước · Đang chờ GPS tài xế'
                      : 'Đang dẫn đến $goal'),
            ),
            trailing: routeError != null || widget.gpsError != null
                ? IconButton(
                    tooltip: 'Thử lại',
                    icon: const Icon(Icons.refresh),
                    onPressed: () {
                      if (widget.gpsError != null) widget.retryGps?.call();
                      if (routeError != null) _request();
                    },
                  )
                : null,
          ),
        ),
        Expanded(
          child: GoongRideMap(
            pickup: widget.ride.pickup,
            destination: widget.ride.destination,
            showDestination: !toPickup,
            passenger: widget.ride.passengerPosition,
            driver: fix == null
                ? null
                : (deviations == 0 ? m?.position ?? position : position),
            navigationBearing: heading,
            navigationRoute: path?.route,
          ),
        ),
      ],
    );
  }
}
