import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../app/providers.dart';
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
  StreamSubscription<Position>? positions;
  String? locationError;
  String? publishedRideId;
  Position? fix;
  int locationVersion = 0;
  bool changing = false, navigation3d = false;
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
    final version = ++locationVersion;
    await positions?.cancel();
    if (!mounted || version != locationVersion) return;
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
      try {
        final rideId = publishedRideId;
        if (rideId != null) {
          await ref
              .read(repositoryProvider)
              .updateLocation(
                Place('Vị trí tài xế', p.latitude, p.longitude),
                rideId: rideId,
              );
        }
      } catch (_) {
        if (mounted && version == locationVersion) {
          setState(() => locationError = 'Chưa gửi được vị trí tài xế.');
        }
      }
    }

    try {
      final p = await currentPosition();
      if (!mounted || version != locationVersion) return;
      await receive(p);
      if (!mounted || version != locationVersion) return;
      positions =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 4,
            ),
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
    } catch (e) {
      if (mounted && version == locationVersion) {
        setState(() {
          fix = null;
          locationError = e is AppFailure
              ? e.message
              : 'Không thể lấy vị trí hiện tại.';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      locationVersion++;
      fix = null;
      positions?.cancel();
      positions = null;
    } else if (ref.read(repositoryProvider).currentUser?.online == true) {
      startLocation();
    }
  }

  @override
  void dispose() {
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
      final position = fix;
      if (current != null &&
          position != null &&
          !DateTime.now().difference(position.timestamp).isNegative &&
          DateTime.now().difference(position.timestamp) <
              const Duration(seconds: 30)) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted || publishedRideId != current.id) return;
          try {
            await repo.updateLocation(
              Place('Vị trí tài xế', position.latitude, position.longitude),
              rideId: current.id,
            );
          } on AppFailure catch (e) {
            if (mounted) setState(() => locationError = e.message);
          }
        });
      }
    }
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
        retryGps: startLocation,
      );
    }
    if (offer != null) return DriverOffer(offer);
    return BragPage(
      title: 'Tài xế',
      child: MapPanel(
        map: const RideMap(),
        panel: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Chào ${user.name}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Surface(
              child: SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sẵn sàng'),
                subtitle: Text(
                  user.online ? 'Đang chờ lời mời chuyến' : 'Bạn đang tạm nghỉ',
                ),
                value: user.online,
                onChanged: changing || !user.approved
                    ? null
                    : (value) async {
                        setState(() => changing = true);
                        try {
                          if (value) {
                            await startLocation();
                            if (locationError != null) return;
                          }
                          await repo.setOnline(value);
                          if (!value) {
                            await positions?.cancel();
                            positions = null;
                          }
                        } catch (e) {
                          if (context.mounted) showFailure(context, e);
                        } finally {
                          if (mounted) setState(() => changing = false);
                        }
                      },
              ),
            ),
            const SizedBox(height: 16),
            if (!user.approved)
              const StatusBadge(
                'Chờ quản trị viên duyệt tài khoản',
                warning: true,
              ),
            if (locationError != null) ...[
              const SizedBox(height: 16),
              Text(locationError!, style: const TextStyle(color: danger)),
            ],
            if (user.online) ...[
              const SizedBox(height: 16),
              ActionButton(
                label: 'Kiểm tra và cập nhật GPS',
                secondary: true,
                onPressed: startLocation,
              ),
            ],
            const SizedBox(height: 24),
            const EmptyState(
              'Chưa có lời mời mới',
              'Lời mời sẽ xuất hiện tại đây khi có chuyến phù hợp.',
            ),
          ],
        ),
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
  Timer? ticker;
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

  @override
  Widget build(BuildContext context) {
    final seconds = math.max(
      0,
      (widget.expiresAt
                  .difference((widget.clock ?? DateTime.now)())
                  .inMilliseconds /
              1000)
          .ceil(),
    );
    return Column(
      children: [
        Semantics(
          liveRegion: seconds == 0,
          label: seconds == 0
              ? 'Lời mời đã hết hạn'
              : 'Còn $seconds giây để nhận cuốc',
          child: Row(
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: (seconds / 15).clamp(0, 1),
                        strokeWidth: 4,
                        backgroundColor: line,
                      ),
                    ),
                    Text(
                      '$seconds',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: brandGreen,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  seconds == 0 ? 'Lời mời đã hết hạn' : 'giây để phản hồi',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ActionButton(
          label: 'Nhận cuốc',
          onPressed: seconds == 0 ? null : widget.onAccept,
        ),
      ],
    );
  }
}

class DriverOffer extends ConsumerWidget {
  const DriverOffer(this.ride, {super.key});
  final Ride ride;
  @override
  Widget build(BuildContext context, WidgetRef ref) => BragPage(
    title: 'Lời mời chuyến mới',
    child: MapPanel(
      mapHeight: 140,
      map: RideMap(pickup: ride.pickup, destination: ride.destination),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Surface(
            child: RouteSummary(from: ride.pickup, to: ride.destination),
          ),
          const SizedBox(height: 16),
          Surface(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Cước ước tính',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      Text(
                        money(ride.estimate.fare),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: brandGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${ride.estimate.km.toStringAsFixed(1).replaceAll('.', ',')} km\nTheo tọa độ',
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Surface(
            child: OfferCountdown(
              key: ValueKey('${ride.id}-${ride.expiresAt}'),
              expiresAt: ride.expiresAt!,
              onAccept: () =>
                  ref.read(repositoryProvider).respond(ride.id, true),
            ),
          ),
          const SizedBox(height: 12),
          ActionButton(
            label: 'Từ chối',
            secondary: true,
            onPressed: () =>
                ref.read(repositoryProvider).respond(ride.id, false),
          ),
          const SizedBox(height: 12),
          const Text(
            'Lời mời tự hết hạn khi đồng hồ về 0.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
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
    required this.is3d,
    required this.onViewChanged,
    required this.mapSettings,
    required this.onMapSettingsChanged,
  });
  final Position? fix;
  final String? gpsError;
  final VoidCallback? retryGps;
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
    final updateAction = ActionButton(
      label: action,
      onPressed: () async {
        if (await confirm(
          context,
          action,
          'Xác nhận bạn đã thực hiện đúng bước này của chuyến đi.',
        )) {
          await repo.advance(ride.id);
          if (context.mounted && ride.status == RideStatus.inProgress) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Đã hoàn thành chuyến đi.')),
            );
          }
        }
      },
    );
    final canNavigate =
        ride.status != RideStatus.arrived && ref.watch(mapTilesProvider);
    if (canNavigate && showNavigation) {
      return Scaffold(
        backgroundColor: const Color(0xFFE8F0EE),
        body: DriverNavigation(
          key: ValueKey(ride.status),
          ride: ride,
          fix: widget.fix,
          gpsError: widget.gpsError,
          retryGps: widget.retryGps,
          is3d: widget.is3d,
          onViewChanged: widget.onViewChanged,
          mapSettings: widget.mapSettings,
          onMapSettingsChanged: widget.onMapSettingsChanged,
          onClose: () => setState(() => showNavigation = false),
          tripAction: updateAction,
        ),
      );
    }
    return BragPage(
      title: ride.status.label,
      bottom: Padding(padding: const EdgeInsets.all(16), child: updateAction),
      child: MapPanel(
        map: RideMap(
          pickup: ride.pickup,
          destination: ride.destination,
          driver: ride.driverPosition,
          passenger: ride.passengerPosition,
        ),
        panel: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canNavigate) ...[
              ActionButton(
                label: 'Mở dẫn đường',
                onPressed: () async {
                  setState(() => showNavigation = true);
                },
              ),
              const SizedBox(height: 16),
            ],
            TripProgress(ride.status),
            const SizedBox(height: 20),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Hành khách', style: TextStyle(color: muted)),
                  Text(
                    passenger?.name ?? 'Hành khách',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Surface(
              child: RouteSummary(from: ride.pickup, to: ride.destination),
            ),
            const SizedBox(height: 16),
            FareCard(ride.estimate),
            const SizedBox(height: 24),
            const SizedBox(height: 12),
            const Text(
              'Chỉ cập nhật khi bạn đã thực hiện đúng bước của chuyến đi.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
