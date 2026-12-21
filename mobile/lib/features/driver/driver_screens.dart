import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../app/providers.dart';
import '../../core/data/goong_service.dart';
import 'driver_location.dart';
import 'driver_navigation.dart';
import '../../core/models.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

class DriverHome extends ConsumerStatefulWidget {
  const DriverHome({super.key});
  @override
  ConsumerState<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends ConsumerState<DriverHome>
    with WidgetsBindingObserver {
  static const _freshPosition = Duration(seconds: 15);
  // Re-read a stationary GPS this often while waiting for an offer.
  static const _idleFreshPosition = idleInterval;
  static const _locationTimeout = Duration(seconds: 15);

  StreamSubscription<Position>? positions;
  Timer? positionHeartbeat;
  String? locationError;
  String? publishedRideId;
  Position? fix;

  /// Last position sent while online without a ride (see [shouldPublishIdle]).
  ({double lat, double lng, DateTime at})? idlePublished;

  /// When the last fix was sent, and the newest fix held back by
  /// [minSendInterval] with the timer that sends it.
  DateTime? sentAt;
  Position? heldFix;
  Timer? heldSend;
  int locationVersion = 0;
  bool acquiringLocation = false;
  bool changing = false, navigation3d = false, simulating = false;
  DriverMapSettings mapSettings = defaultDriverMapSettings;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          ref.read(mapTilesProvider) &&
          ref.read(repositoryProvider).currentUser?.online == true) {
        startLocation();
      }
    });
  }

  Future<void> startLocation() async {
    if (simulating || acquiringLocation) return;
    acquiringLocation = true;
    final version = ++locationVersion;
    positionHeartbeat?.cancel();
    Future<void> receive(Position p) async {
      if (!mounted ||
          version != locationVersion ||
          (fix != null && p.timestamp.isBefore(fix!.timestamp))) {
        return;
      }
      if (!p.accuracy.isFinite ||
          p.accuracy > 65 ||
          DateTime.now().difference(p.timestamp) >
              const Duration(seconds: 30)) {
        setState(() {
          locationError = 'Tín hiệu GPS yếu. Đang chờ vị trí chính xác hơn.';
          fix = null;
        });
        return;
      }
      setState(() {
        fix = p;
        locationError = null;
      });
      await publishPosition(p, version);
    }

    try {
      await positions?.cancel();
      if (!mounted || version != locationVersion) return;
      positions = null;
      final p = await currentPosition().timeout(_locationTimeout);
      if (!mounted || version != locationVersion) return;
      await receive(p);
      if (!mounted || version != locationVersion) return;
      positions =
          Geolocator.getPositionStream(
            locationSettings: driverLocationSettings(),
          ).listen(
            receive,
            onError: (_) {
              if (mounted && version == locationVersion) {
                setState(() {
                  fix = null;
                  locationError =
                      'Mất tín hiệu GPS. Hãy kiểm tra quyền vị trí.';
                });
              }
            },
          );
      var refreshing = false;
      positionHeartbeat = Timer.periodic(const Duration(seconds: 10), (
        _,
      ) async {
        final lastFix = fix;
        final idle = publishedRideId == null;
        if (!mounted ||
            version != locationVersion ||
            (idle && !online) ||
            refreshing ||
            (lastFix != null &&
                DateTime.now().difference(lastFix.timestamp) <
                    (idle ? _idleFreshPosition : _freshPosition))) {
          return;
        }
        refreshing = true;
        try {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: _locationTimeout,
            ),
          ).timeout(_locationTimeout);
          await receive(position);
        } catch (_) {
          // The stream or a later heartbeat can provide a fresh fix.
        } finally {
          refreshing = false;
        }
      });
    } catch (e) {
      if (mounted && version == locationVersion) {
        setState(() {
          fix = null;
          locationError = switch (e) {
            AppFailure(:final message) => message,
            TimeoutException() => 'Chưa lấy được GPS. Hãy thử lại.',
            _ => 'Không thể lấy vị trí hiện tại.',
          };
        });
      }
    } finally {
      if (version == locationVersion) acquiringLocation = false;
    }
  }

  bool get online => ref.read(repositoryProvider).currentUser?.online == true;

  /// Sends the fix: always during a ride; while online without one, thinned
  /// out by [shouldPublishIdle] so dispatch knows where an idle driver is.
  /// Sends are at least [minSendInterval] apart; a fix that comes sooner is
  /// held and sent when the interval ends, unless a newer one replaces it.
  /// [force] sends an idle fix right away, e.g. just before going online.
  Future<void> publishPosition(
    Position position,
    int version, {
    bool force = false,
    bool held = false,
  }) async {
    final rideId = publishedRideId;
    if (!mounted || version != locationVersion) return;
    final previousIdle = idlePublished;
    final now = clock.now();
    if (rideId == null) {
      if (!force && !online) return;
      if (!force &&
          !shouldPublishIdle(
            last: previousIdle,
            lat: position.latitude,
            lng: position.longitude,
            now: now,
          )) {
        return;
      }
    }
    // A held fix has already waited out the interval on its timer.
    final wait = force || held
        ? Duration.zero
        : sendDelay(lastSent: sentAt, now: now);
    if (wait > Duration.zero) {
      heldFix = position;
      heldSend ??= Timer(wait, () {
        heldSend = null;
        final next = heldFix;
        heldFix = null;
        if (next != null) {
          unawaited(publishPosition(next, version, held: true));
        }
      });
      return;
    }
    // This fix is newer than any held one, which must not be sent after it.
    heldSend?.cancel();
    heldSend = null;
    heldFix = null;
    sentAt = now;
    if (rideId == null) {
      idlePublished = (
        lat: position.latitude,
        lng: position.longitude,
        at: now,
      );
    }
    try {
      await ref
          .read(repositoryProvider)
          .updateLocation(
            Place('Vị trí tài xế', position.latitude, position.longitude),
            rideId: rideId,
          );
    } catch (error) {
      // Not sent: let the next fix try again instead of waiting 30s.
      if (rideId == null && idlePublished?.at != previousIdle?.at) {
        idlePublished = previousIdle;
      }
      if (mounted &&
          version == locationVersion &&
          publishedRideId == rideId &&
          identical(fix, position)) {
        setState(
          () => locationError = error is AppFailure
              ? error.message
              : 'Chưa gửi được vị trí tài xế.',
        );
      }
    }
  }

  void stopLocation() {
    locationVersion++;
    acquiringLocation = false;
    positionHeartbeat?.cancel();
    unawaited(positions?.cancel());
    positions = null;
    fix = null;
    idlePublished = null;
    heldSend?.cancel();
    heldSend = null;
    heldFix = null;
  }

  void toggleSimulation(bool enabled) {
    setState(() {
      stopLocation();
      simulating = enabled;
      locationError = null;
    });
    if (!enabled && ref.read(repositoryProvider).currentUser?.online == true) {
      unawaited(startLocation());
    }
  }

  void simulateAt(Place point) {
    if (!simulating || !ref.read(driverSimulationProvider)) return;
    final position = Position(
      latitude: point.lat,
      longitude: point.lng,
      timestamp: DateTime.now(),
      accuracy: 1,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
    setState(() {
      fix = position;
      locationError = null;
    });
    unawaited(publishPosition(position, locationVersion));
  }

  void retryLocation() {
    if (!simulating) {
      unawaited(startLocation());
    } else if (fix case final position?) {
      simulateAt(
        Place('Vị trí mô phỏng', position.latitude, position.longitude),
      );
    }
  }

  /// Keep the GPS running when the app leaves the screen while the driver
  /// is online or on a ride: Android/iOS keep delivering fixes in the
  /// background; a web tab only keeps going during a ride, as before.
  bool get keepGpsInBackground => backgroundGpsSupported()
      ? online || publishedRideId != null
      : kIsWeb && publishedRideId != null;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (simulating) return;
    if (state != AppLifecycleState.resumed) {
      if (!keepGpsInBackground) stopLocation();
    } else if (positions == null && online) {
      unawaited(startLocation());
    }
  }

  @override
  void dispose() {
    positionHeartbeat?.cancel();
    heldSend?.cancel();
    positions?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(dataProvider).repo, user = repo.currentUser;
    if (user == null) return const SizedBox.shrink();
    final current = repo.rides
        .where((r) => r.driverId == user.id && !r.status.terminal)
        .firstOrNull;
    final offer = repo.rides
        .where(
          (r) => r.offeredTo == user.id && r.status == RideStatus.dispatching,
        )
        .firstOrNull;
    if (current?.id != publishedRideId) {
      publishedRideId = current?.id;
      if (current != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || publishedRideId != current.id) return;
          final position = fix;
          if (position != null &&
              (simulating ||
                  DateTime.now().difference(position.timestamp).abs() <
                      _freshPosition)) {
            unawaited(publishPosition(position, locationVersion));
          } else if (ref.read(mapTilesProvider)) {
            unawaited(startLocation());
          }
        });
      }
    }
    final canSimulate = user.approved && ref.watch(driverSimulationProvider);
    final onTestPosition = canSimulate && simulating ? simulateAt : null;
    final simulatedPosition = onTestPosition != null && fix != null
        ? Place('Vị trí mô phỏng', fix!.latitude, fix!.longitude)
        : null;
    final simulationControl = canSimulate
        ? Material(
            color: Colors.transparent,
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mô phỏng vị trí'),
              subtitle: simulating
                  ? const Text('Bấm trên bản đồ để di chuyển.')
                  : null,
              value: simulating,
              onChanged: changing ? null : toggleSimulation,
            ),
          )
        : null;
    if (current != null) {
      return DriverTrip(
        current,
        key: ValueKey(current.id),
        is3d: navigation3d,
        mapSettings: mapSettings,
        onMapSettingsChanged: (value) => setState(() => mapSettings = value),
        onViewChanged: (value) => setState(() => navigation3d = value),
        fix: fix,
        gpsError: locationError,
        retryGps: retryLocation,
        simulationControl: simulationControl,
        onTestPosition: onTestPosition,
      );
    }
    final here = fix == null
        ? null
        : Place('Vị trí của bạn', fix!.latitude, fix!.longitude);
    if (offer != null) {
      return DriverOffer(
        offer,
        simulationControl: simulationControl,
        onTestPosition: onTestPosition,
        simulatedPosition: simulatedPosition,
        driverPosition: here,
      );
    }
    Future<void> setOnline(bool value) async {
      setState(() => changing = true);
      try {
        if (value && !simulating) {
          await startLocation();
          if (locationError != null) return;
        }
        // Dispatch only invites drivers with a known position: send it first.
        final position = fix;
        if (value && position != null) {
          await publishPosition(position, locationVersion, force: true);
        }
        await repo.setOnline(value);
        if (!value && !simulating) stopLocation();
      } finally {
        if (mounted) setState(() => changing = false);
      }
    }

    final (statusLabel, statusColor) = !user.approved
        ? ('Chờ duyệt tài khoản', const Color(0xFFB45309))
        : user.online
        ? ('Đang nhận chuyến', brandGreen)
        : ('Đang tạm nghỉ', muted);
    return MapScreen(
      sheetSize: .4,
      topCenter: MapStatusChip(label: statusLabel, color: statusColor),
      // No ride yet: show only where the driver is, not the demo
      // pickup/destination that RideMap falls back to.
      map: RideMap(
        pickup: here ?? Place.pickup,
        focus: here,
        driver: simulatedPosition ?? here,
        showPickup: false,
        showDestination: false,
        showRoute: false,
        onTap: onTestPosition,
      ),
      footer: user.approved
          ? ActionButton(
              key: ValueKey(user.online),
              label: user.online ? 'Tạm nghỉ' : 'Bật nhận chuyến',
              icon: user.online
                  ? Icons.pause_rounded
                  : Icons.power_settings_new_rounded,
              secondary: user.online,
              onPressed: changing ? null : () => setOnline(!user.online),
            )
          : null,
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Chào ${user.name}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            !user.approved
                ? 'Bạn sẽ nhận chuyến được sau khi quản trị viên duyệt.'
                : user.online
                ? 'Lời mời sẽ hiện lên ngay khi có khách gần bạn.'
                : 'Bật nhận chuyến để bắt đầu nhận khách.',
            style: const TextStyle(color: muted),
          ),
          if (!user.approved) ...[
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(
                'Chờ quản trị viên duyệt tài khoản',
                warning: true,
              ),
            ),
          ],
          if (locationError != null) ...[
            const SizedBox(height: 16),
            Notice(
              message: locationError!,
              icon: Icons.gps_off_rounded,
              error: true,
              action: TextButton(
                onPressed: changing ? null : retryLocation,
                child: const Text('Thử lại GPS'),
              ),
            ),
          ],
          if (simulationControl != null) ...[
            const SizedBox(height: 8),
            simulationControl,
          ],
          if (user.online) ...[
            const SizedBox(height: 8),
            const EmptyState(
              'Chưa có lời mời mới',
              'Giữ ứng dụng mở để không bỏ lỡ khách.',
              icon: Icons.notifications_none_rounded,
            ),
          ],
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 4),
          const CarpoolShortcut(
            title: 'Xe ghép',
            subtitle: 'Đăng chuyến đi theo lịch',
          ),
        ],
      ),
    );
  }
}

class OfferCountdown extends StatefulWidget {
  const OfferCountdown({
    super.key,
    required this.expiresAt,
    required this.onAccept,
    this.clock,
  });
  final DateTime expiresAt;
  final Future<void> Function() onAccept;
  final DateTime Function()? clock;
  @override
  State<OfferCountdown> createState() => _OfferCountdownState();
}

class _OfferCountdownState extends State<OfferCountdown> {
  static const _window = 15;
  Timer? ticker;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  Future<void> accept() async {
    setState(() => busy = true);
    try {
      await widget.onAccept();
    } catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final left =
        widget.expiresAt
            .difference((widget.clock ?? DateTime.now)())
            .inMilliseconds /
        1000;
    final seconds = math.max(0, left.ceil());
    final expired = seconds == 0;
    final share = (left / _window).clamp(0.0, 1.0);
    return Semantics(
      liveRegion: expired,
      label: expired ? 'Lời mời đã hết hạn' : 'Còn $seconds giây để nhận cuốc',
      child: SizedBox(
        width: double.infinity,
        height: 60,
        child: FilledButton(
          style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            disabledBackgroundColor: line,
          ),
          clipBehavior: Clip.antiAlias,
          onPressed: expired || busy ? null : accept,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The remaining time drains from the button itself.
              if (!expired)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: share,
                    heightFactor: 1,
                    child: const ColoredBox(color: Color(0x33FFFFFF)),
                  ),
                ),
              Center(
                child: busy
                    ? const SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                          semanticsLabel: 'Đang xử lý',
                        ),
                      )
                    : expired
                    ? const Text(
                        'Lời mời đã hết hạn',
                        style: TextStyle(color: muted),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Nhận cuốc',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${seconds}s',
                              style: const TextStyle(
                                color: brandGreen,
                                fontWeight: FontWeight.w700,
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
    );
  }
}

class DriverOffer extends ConsumerStatefulWidget {
  const DriverOffer(
    this.ride, {
    super.key,
    this.simulationControl,
    this.onTestPosition,
    this.simulatedPosition,
    this.driverPosition,
  });
  final Ride ride;
  final Widget? simulationControl;
  final ValueChanged<Place>? onTestPosition;
  final Place? simulatedPosition;

  /// Where the driver is now, to tell how far the pickup is.
  final Place? driverPosition;
  @override
  ConsumerState<DriverOffer> createState() => _DriverOfferState();
}

class _DriverOfferState extends ConsumerState<DriverOffer> {
  ({String rideId, GoongRoute route})? toPickup;
  bool loadingPickup = false;

  @override
  void initState() {
    super.initState();
    // Get the driver's attention: a new offer only waits a few seconds.
    unawaited(HapticFeedback.heavyImpact());
    unawaited(SystemSound.play(SystemSoundType.alert));
    _loadPickupRoute();
  }

  @override
  void didUpdateWidget(covariant DriverOffer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ride.id != widget.ride.id ||
        (oldWidget.driverPosition == null && widget.driverPosition != null)) {
      _loadPickupRoute();
    }
  }

  Future<void> _loadPickupRoute() async {
    final from = widget.driverPosition, ride = widget.ride;
    final service = ref.read(goongProvider);
    if (from == null || !service.configured || loadingPickup) return;
    setState(() => loadingPickup = true);
    try {
      final route = await service.route(
        from,
        ride.pickup,
        vehicleType: ride.estimate.vehicleType,
      );
      if (mounted && widget.ride.id == ride.id) {
        setState(() => toPickup = (rideId: ride.id, route: route));
      }
    } catch (_) {
      // Fall back to the straight-line distance below.
    } finally {
      if (mounted) setState(() => loadingPickup = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final position = widget.driverPosition;
    final route = toPickup?.rideId == ride.id ? toPickup!.route : null;
    final String pickupValue;
    if (route != null && route.distanceMeters > 0) {
      final minutes = math.max(1, (route.durationSeconds / 60).ceil());
      pickupValue = '${km(route.distanceMeters / 1000)} · $minutes phút';
    } else if (position != null) {
      pickupValue =
          '~${km(Geolocator.distanceBetween(position.lat, position.lng, ride.pickup.lat, ride.pickup.lng) / 1000)}';
    } else {
      pickupValue = 'Đang chờ GPS';
    }
    return MapScreen(
      sheetSize: .58,
      showAccount: false,
      map: RideMap(
        pickup: ride.pickup,
        destination: ride.destination,
        onTap: widget.onTestPosition,
        driver: widget.simulatedPosition,
        vehicleType: ride.estimate.vehicleType,
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OfferCountdown(
            key: ValueKey('${ride.id}-${ride.expiresAt}'),
            expiresAt: ride.expiresAt!,
            onAccept: () => ref.read(repositoryProvider).respond(ride.id, true),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () async {
              try {
                await ref.read(repositoryProvider).respond(ride.id, false);
              } catch (e) {
                if (context.mounted) showFailure(context, e);
              }
            },
            child: const Text('Từ chối', style: TextStyle(color: muted)),
          ),
        ],
      ),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Lời mời chuyến mới',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                ride.estimate.vehicleType.label,
                style: const TextStyle(color: muted, fontSize: 13),
              ),
            ],
          ),
          Text(
            money(ride.estimate.fare),
            style: const TextStyle(
              fontSize: 34,
              height: 1.2,
              letterSpacing: -1,
              fontWeight: FontWeight.w700,
              color: ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: line),
              borderRadius: BorderRadius.circular(radiusCard),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _OfferFact(
                      icon: Icons.near_me_outlined,
                      label: 'Đón cách',
                      value: loadingPickup && route == null
                          ? 'Đang tính…'
                          : pickupValue,
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _OfferFact(
                      icon: Icons.route_outlined,
                      label: 'Chuyến đi',
                      value: '~${km(ride.estimate.km)}',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          RouteSummary(from: ride.pickup, to: ride.destination),
          if (widget.simulationControl case final control?) ...[
            const SizedBox(height: 8),
            control,
          ],
        ],
      ),
    );
  }
}

class _OfferFact extends StatelessWidget {
  const _OfferFact({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: muted, size: 15),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

class DriverTrip extends ConsumerStatefulWidget {
  const DriverTrip(
    this.ride, {
    super.key,
    this.fix,
    this.gpsError,
    this.retryGps,
    this.simulationControl,
    this.onTestPosition,
    required this.is3d,
    required this.onViewChanged,
    required this.mapSettings,
    required this.onMapSettingsChanged,
  });
  final Position? fix;
  final String? gpsError;
  final VoidCallback? retryGps;
  final Widget? simulationControl;
  final ValueChanged<Place>? onTestPosition;
  final Ride ride;
  final bool is3d;
  final ValueChanged<bool> onViewChanged;
  final DriverMapSettings mapSettings;
  final ValueChanged<DriverMapSettings> onMapSettingsChanged;

  @override
  ConsumerState<DriverTrip> createState() => _DriverTripState();
}

class _DriverTripState extends ConsumerState<DriverTrip> {
  bool showNavigation = true;
  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final repo = ref.watch(dataProvider).repo,
        passenger = repo.account(ride.passengerId);
    final action = switch (ride.status) {
      RideStatus.accepted => 'Đã đến điểm đón',
      RideStatus.arrived => 'Đã đón khách',
      _ => 'Hoàn thành chuyến',
    };
    Future<void> advance() async {
      final finishing = ride.status == RideStatus.inProgress;
      await repo.advance(ride.id);
      if (context.mounted && finishing) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã hoàn thành chuyến đi.')),
        );
      }
    }

    final canNavigate =
        ride.status != RideStatus.arrived && ref.watch(mapTilesProvider);
    if (canNavigate && showNavigation) {
      return Scaffold(
        backgroundColor: const Color(0xFFE8F0EE),
        body: DriverNavigation(
          key: ValueKey((ride.status, widget.onTestPosition != null)),
          ride: ride,
          fix: widget.fix,
          gpsError: widget.gpsError,
          retryGps: widget.retryGps,
          simulationControl: widget.simulationControl,
          onTestPosition: widget.onTestPosition,
          is3d: widget.is3d,
          onViewChanged: widget.onViewChanged,
          mapSettings: widget.mapSettings,
          onMapSettingsChanged: widget.onMapSettingsChanged,
          onClose: () => setState(() => showNavigation = false),
          passengerPhone: passenger?.phone,
          tripActionLabel: action,
          // Swiping is the confirmation: no dialog while driving.
          onTripAction: advance,
        ),
      );
    }
    final passengerName = passenger?.name ?? 'Hành khách';
    return MapScreen(
      sheetSize: .5,
      topCenter: MapStatusChip(label: ride.status.label),
      map: RideMap(
        vehicleType: ride.estimate.vehicleType,
        pickup: ride.pickup,
        destination: ride.destination,
        driver: widget.onTestPosition != null && widget.fix != null
            ? Place(
                'Vị trí mô phỏng',
                widget.fix!.latitude,
                widget.fix!.longitude,
              )
            : ride.driverPosition,
        passenger: ride.passengerPosition,
        onTap: widget.onTestPosition,
      ),
      footer: ActionButton(
        label: action,
        onPressed: () async {
          if (await confirm(
            context,
            action,
            'Xác nhận bạn đã thực hiện đúng bước này của chuyến đi.',
          )) {
            await advance();
          }
        },
      ),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ride.status.label,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          TripProgress(ride.status),
          if (canNavigate) ...[
            const SizedBox(height: 16),
            ActionButton(
              label: 'Mở dẫn đường',
              icon: Icons.navigation_rounded,
              secondary: true,
              onPressed: () async {
                setState(() => showNavigation = true);
              },
            ),
          ],
          const SizedBox(height: 16),
          Surface(
            padding: 12,
            child: Row(
              children: [
                const PersonAvatar(size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hành khách',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      Text(
                        passengerName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (passenger?.phone case final phone? when phone.isNotEmpty)
                  IconButton.outlined(
                    tooltip: 'Gọi hành khách',
                    style: IconButton.styleFrom(
                      side: const BorderSide(color: line),
                      foregroundColor: brandGreen,
                    ),
                    icon: const Icon(Icons.call_rounded),
                    onPressed: () async {
                      try {
                        await contactPhone(phone);
                      } catch (e) {
                        if (context.mounted) showFailure(context, e);
                      }
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          RouteSummary(from: ride.pickup, to: ride.destination),
          const SizedBox(height: 16),
          FareCard(ride.estimate),
          if (widget.simulationControl case final control?) ...[
            const SizedBox(height: 8),
            control,
          ],
        ],
      ),
    );
  }
}
