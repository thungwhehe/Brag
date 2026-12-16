import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/goong_ride_map.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart' show SwipeToConfirm;
import 'route_progress.dart';

typedef DriverMapSettings = ({GoongMapStyle style, bool showScale});

/// Day or night navigation style, depending on the time it is asked for.
DriverMapSettings get defaultDriverMapSettings =>
    (style: GoongMapStyle.forTime(DateTime.now()), showScale: false);

class DriverNavigation extends ConsumerStatefulWidget {
  const DriverNavigation({
    super.key,
    required this.ride,
    this.fix,
    this.gpsError,
    this.retryGps,
    this.simulationControl,
    this.onTestPosition,
    this.is3d = false,
    this.onViewChanged,
    this.onClose,
    this.tripActionLabel,
    this.onTripAction,
    this.passengerPhone,
    this._mapSettings,
    this.onMapSettingsChanged,
  });
  final Ride ride;
  final Position? fix;
  final String? gpsError;
  final VoidCallback? retryGps, onClose;
  final Widget? simulationControl;
  final ValueChanged<Place>? onTestPosition;
  final bool is3d;
  final ValueChanged<bool>? onViewChanged;
  final String? tripActionLabel, passengerPhone;
  final Future<void> Function()? onTripAction;
  final DriverMapSettings? _mapSettings;
  DriverMapSettings get mapSettings => _mapSettings ?? defaultDriverMapSettings;
  final ValueChanged<DriverMapSettings>? onMapSettingsChanged;

  @override
  ConsumerState<DriverNavigation> createState() => _DriverNavigationState();
}

class _DriverNavigationState extends ConsumerState<DriverNavigation> {
  RouteProgress? progress;
  RouteMatch? match;
  Position? lastFix;
  bool loading = false, overview = false;
  int deviations = 0;
  double furthest = 0;
  List<Place> remainingRoute = const [];
  String? routeError;
  DateTime? requested;
  int version = 0;
  Timer? rerouteTimer;
  bool get toPickup => widget.ride.status == RideStatus.accepted;
  Place get target => toPickup ? widget.ride.pickup : widget.ride.destination;
  Place? get knownPosition {
    final p = lastFix;
    if (p != null) return Place('Vị trí tài xế', p.latitude, p.longitude);
    return widget.ride.driverPositionAt == null
        ? null
        : widget.ride.driverPosition;
  }

  Place get position =>
      knownPosition ??
      (toPickup ? widget.ride.driverPosition : null) ??
      widget.ride.pickup;

  @override
  void initState() {
    super.initState();
    lastFix = widget.fix;
    _request();
  }

  @override
  void didUpdateWidget(covariant DriverNavigation old) {
    super.didUpdateWidget(old);
    if (old.fix == widget.fix) return;
    lastFix = widget.fix ?? lastFix;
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
      final service = ref.read(goongProvider);
      final routeId = widget.ride.estimate.routeId;
      final route = !toPickup && routeId != null && deviations < 2
          ? await service.bookedRoute(
              widget.ride.pickup,
              target,
              widget.ride.estimate.vehicleType,
              routeId,
            )
          : await service.route(
              position,
              target,
              vehicleType: widget.ride.estimate.vehicleType,
            );
      if (!mounted || id != version) return;
      setState(() {
        progress = RouteProgress(route);
        match = null;
        furthest = 0;
        remainingRoute = route.points;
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
      if (!off && m.along > furthest) {
        furthest = m.along;
        remainingRoute = path.remainingPoints(furthest);
      }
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

  Future<void> _openMapSettings() async {
    final selection = await showModalBottomSheet<DriverMapSettings>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => PointerInterceptor(
        child: _MapSettingsSheet(initial: widget.mapSettings),
      ),
    );
    if (mounted && selection != null) {
      widget.onMapSettingsChanged?.call(selection);
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = progress, fix = widget.fix;
    final m = match;
    final offRoute = deviations > 0;
    final next = m == null ? null : path?.nextTurn(furthest);
    final after = next == null ? null : path?.nextTurn(furthest + next.$1);
    final route = path?.route;
    final goal = toPickup ? 'điểm đón' : 'điểm trả';
    final left = path == null
        ? 0.0
        : math.max(0.0, path.cumulative.last - furthest);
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
    final course = lastFix;
    final heading =
        course != null &&
            course.speed > 1 &&
            course.heading.isFinite &&
            course.heading >= 0
        ? course.heading
        : m?.bearing ?? 0.0;
    final lastPosition = knownPosition;
    final stale = fix == null && lastPosition != null;
    final simulating = widget.onTestPosition != null;
    final gpsLabel = simulating
        ? widget.gpsError ?? 'Mô phỏng · Đến $goal'
        : stale
        ? 'Vị trí cuối · Đang chờ GPS'
        : widget.gpsError ??
              (fix == null
                  ? 'Xem trước · Đang chờ GPS'
                  : toPickup
                  ? 'Đến điểm đón'
                  : 'Đến điểm trả');
    final guiding = !loading && !offRoute && routeError == null;
    final detail = loading
        ? 'Đang tính lộ trình…'
        : routeError ??
              (offRoute
                  ? 'Đang kiểm tra vị trí trên tuyến…'
                  : near
                  ? 'Đã ở gần $goal'
                  : next?.$2.instruction ?? 'Đi theo tuyến đến $goal');
    double? meters, minutes;
    if (guiding && path != null && route != null) {
      final proportion = path.cumulative.last == 0
          ? 0.0
          : left / path.cumulative.last;
      meters = route.distanceMeters * proportion;
      minutes = route.durationSeconds * proportion / 60;
    }
    final remainingMinutes = minutes?.ceil();
    final arrival = remainingMinutes == null
        ? null
        : TimeOfDay.fromDateTime(
            DateTime.now().add(Duration(minutes: remainingMinutes)),
          );
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              GoongRideMap(
                pickup: widget.ride.pickup,
                destination: widget.ride.destination,
                showPickup: toPickup,
                showDestination: !toPickup,
                passenger: widget.ride.passengerPosition,
                driver: lastPosition == null
                    ? null
                    : simulating || offRoute
                    ? lastPosition
                    : remainingRoute.firstOrNull ?? m?.position ?? lastPosition,
                navigationPositionStale: stale,
                navigationBearing: heading,
                navigationTilt: widget.is3d ? 55 : 0,
                navigationOverview: overview,
                navigationPoints: remainingRoute,
                mapStyle: widget.mapSettings.style,
                showScale: widget.mapSettings.showScale,
                onTap: widget.onTestPosition,
              ),
              SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: PointerInterceptor(
                        child: Material(
                          color: const Color(0xFF0B3F25),
                          elevation: 6,
                          borderRadius: BorderRadius.circular(radiusSheet),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  13,
                                  12,
                                  14,
                                ),
                                child: Row(
                                  children: [
                                    if (loading)
                                      const SizedBox.square(
                                        dimension: 32,
                                        child: CircularProgressIndicator(
                                          color: Color(0xFFA9E2C2),
                                        ),
                                      )
                                    else
                                      Icon(
                                        _turnIcon(
                                          guiding ? next?.$2.maneuver : null,
                                        ),
                                        size: 38,
                                        color: const Color(0xFFA9E2C2),
                                      ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            gpsLabel,
                                            style: const TextStyle(
                                              color: Color(0xFFBFD9CB),
                                              fontSize: 12,
                                            ),
                                          ),
                                          if (guiding && !near && next != null)
                                            Text(
                                              _distance(next.$1),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 27,
                                                fontWeight: FontWeight.w700,
                                                height: 1.3,
                                              ),
                                            ),
                                          Text(
                                            detail,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 17,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (routeError != null ||
                                        widget.gpsError != null ||
                                        stale)
                                      IconButton(
                                        tooltip: 'Thử lại',
                                        color: Colors.white,
                                        icon: const Icon(Icons.refresh),
                                        onPressed: () {
                                          if (widget.gpsError != null ||
                                              stale) {
                                            widget.retryGps?.call();
                                          }
                                          if (routeError != null) _request();
                                        },
                                      ),
                                  ],
                                ),
                              ),
                              if (guiding && !near && after != null)
                                Container(
                                  color: const Color(0xFF14512F),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _turnIcon(after.$2.maneuver),
                                        color: const Color(0xFFA9E2C2),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          'Sau đó · ${after.$2.instruction}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.simulationControl case final control?)
                Positioned(
                  left: 12,
                  bottom: 36,
                  child: PointerInterceptor(
                    child: Material(
                      color: Colors.white,
                      elevation: 3,
                      borderRadius: BorderRadius.circular(radiusControl),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 230),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: control,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 12,
                bottom: 36,
                child: PointerInterceptor(
                  child: Column(
                    children: [
                      if (widget.onViewChanged != null)
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: false, label: Text('2D')),
                            ButtonSegment(value: true, label: Text('3D')),
                          ],
                          showSelectedIcon: false,
                          selected: {widget.is3d},
                          style: ButtonStyle(
                            backgroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.selected)
                                  ? const Color(0xFF0B3F25)
                                  : Colors.white,
                            ),
                            foregroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.selected)
                                  ? Colors.white
                                  : ink,
                            ),
                            side: const WidgetStatePropertyAll(
                              BorderSide(color: Color(0xFFE4E6EA)),
                            ),
                          ),
                          onSelectionChanged: (value) {
                            setState(() => overview = false);
                            widget.onViewChanged!(value.single);
                          },
                        ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MapControl(
                            tooltip: overview
                                ? 'Bám theo xe'
                                : 'Xem tuyến còn lại',
                            icon: overview
                                ? Icons.my_location
                                : Icons.zoom_out_map_rounded,
                            onPressed: () =>
                                setState(() => overview = !overview),
                          ),
                          if (widget.onMapSettingsChanged != null) ...[
                            const SizedBox(width: 8),
                            _MapControl(
                              tooltip: 'Cài đặt bản đồ',
                              icon: Icons.layers_outlined,
                              onPressed: _openMapSettings,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Material(
          color: Colors.white,
          elevation: 8,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                remainingMinutes == null
                                    ? 'Đến $goal'
                                    : '$remainingMinutes phút',
                                style: const TextStyle(
                                  color: brandGreen,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                arrival == null
                                    ? target.name ?? target.label
                                    : '${_distance(meters!)} · ${arrival.format(context)} dự kiến',
                                style: const TextStyle(color: muted),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (widget.passengerPhone case final phone?
                            when phone.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Gọi hành khách',
                            icon: const Icon(Icons.call_rounded),
                            onPressed: () async {
                              final ok = await launchUrl(
                                Uri(scheme: 'tel', path: phone),
                              );
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Không mở được cuộc gọi.'),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                        if (widget.onClose != null) ...[
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Về chi tiết chuyến',
                            icon: const Icon(Icons.list_alt_rounded),
                            onPressed: widget.onClose,
                          ),
                        ],
                      ],
                    ),
                    if (widget.tripActionLabel case final label?) ...[
                      const SizedBox(height: 12),
                      SwipeToConfirm(
                        label: label,
                        onConfirmed: widget.onTripAction,
                      ),
                    ],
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

class _MapControl extends StatelessWidget {
  const _MapControl({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 3,
    shape: const CircleBorder(),
    child: IconButton(tooltip: tooltip, icon: Icon(icon), onPressed: onPressed),
  );
}

class _MapSettingsSheet extends StatefulWidget {
  const _MapSettingsSheet({required this.initial});
  final DriverMapSettings initial;

  @override
  State<_MapSettingsSheet> createState() => _MapSettingsSheetState();
}

class _MapSettingsSheetState extends State<_MapSettingsSheet> {
  late GoongMapStyle style = widget.initial.style;
  late bool showScale = widget.initial.showScale;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .75,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Cài đặt bản đồ',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RadioGroup<GoongMapStyle>(
                      groupValue: style,
                      onChanged: (value) {
                        if (value != null) setState(() => style = value);
                      },
                      child: Column(
                        children: [
                          for (final option in GoongMapStyle.values)
                            RadioListTile<GoongMapStyle>(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.trailing,
                              secondary: MapStyleIcon(
                                option,
                                selected: option == style,
                              ),
                              title: Text(option.label),
                              value: option,
                              dense: true,
                            ),
                        ],
                      ),
                    ),
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Thước tỷ lệ'),
                      value: showScale,
                      onChanged: (value) => setState(() => showScale = value),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (style: style, showScale: showScale)),
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      ),
    ),
  );
}

String _distance(double meters) => meters >= 1000
    ? '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km'
    : '${meters.round()} m';

IconData _turnIcon(String? maneuver) {
  final turn = maneuver?.toLowerCase() ?? '';
  if (turn.contains('uturn') || turn.contains('u-turn')) {
    return Icons.u_turn_left_rounded;
  }
  if (turn.contains('roundabout')) return Icons.roundabout_right_rounded;
  if (turn.contains('slight left')) return Icons.turn_slight_left_rounded;
  if (turn.contains('slight right')) return Icons.turn_slight_right_rounded;
  if (turn.contains('left')) return Icons.turn_left_rounded;
  if (turn.contains('right')) return Icons.turn_right_rounded;
  return Icons.straight_rounded;
}
