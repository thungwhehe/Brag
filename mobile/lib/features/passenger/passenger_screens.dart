import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

class BookingDraft {
  const BookingDraft(this.from, this.to, this.estimate);
  final Place from, to;
  final FareEstimate estimate;
}

class PassengerHome extends ConsumerStatefulWidget {
  const PassengerHome({super.key});
  @override
  ConsumerState<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends ConsumerState<PassengerHome> {
  Place from = Place.pickup, to = Place.destination;
  bool selectingPickup = true;
  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(dataProvider).repo,
        user = ref.watch(sessionProvider);
    final active = repo.rides
        .where((r) => r.passengerId == user?.id && !r.status.terminal)
        .firstOrNull;
    return BragPage(
      title: 'Bạn muốn đi đâu?',
      child: MapPanel(
        mapHeight: 300,
        map: RideMap(
          pickup: from,
          destination: to,
          onTap: (p) => setState(() {
            if (selectingPickup) {
              from = p;
            } else {
              to = p;
            }
          }),
        ),
        footer: ActionButton(
          label: active != null
              ? 'Tiếp tục chuyến đang hoạt động'
              : 'Xem cước ước tính',
          onPressed: () async {
            if (active != null) {
              context.go('/passenger/ride/${active.id}');
              return;
            }
            final fare = await ref.read(repositoryProvider).estimate(from, to);
            if (context.mounted) {
              context.push(
                '/passenger/confirm',
                extra: BookingDraft(from, to, fare),
              );
            }
          },
        ),
        panel: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'CHUYẾN ĐI CỦA BẠN',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: muted,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Chọn điểm. Lên đường.',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            RoutePointButton(
              label: 'Điểm đón',
              place: from,
              selected: selectingPickup,
              icon: Icons.radio_button_checked,
              onPressed: () => setState(() => selectingPickup = true),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Đổi điểm đón và điểm đến',
                  onPressed: () => setState(() {
                    final previous = from;
                    from = to;
                    to = previous;
                  }),
                  icon: const Icon(Icons.swap_vert_rounded, size: 20),
                ),
              ),
            ),
            RoutePointButton(
              label: 'Điểm đến',
              place: to,
              selected: !selectingPickup,
              icon: Icons.location_on_outlined,
              onPressed: () => setState(() => selectingPickup = false),
            ),
            const SizedBox(height: 16),
            Text(
              selectingPickup
                  ? 'Chạm bản đồ để đặt điểm đón.'
                  : 'Chạm bản đồ để đặt điểm đến.',
              style: const TextStyle(color: muted, fontSize: 13),
            ),
            const SizedBox(height: 20),
            ActionButton(
              label: 'Dùng vị trí hiện tại',
              secondary: true,
              onPressed: () async {
                final place = await currentPlace();
                if (mounted) {
                  setState(() {
                    from = place;
                    selectingPickup = true;
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class FareConfirmation extends ConsumerWidget {
  const FareConfirmation(this.draft, {super.key});
  final BookingDraft draft;
  @override
  Widget build(BuildContext context, WidgetRef ref) => BragPage(
    title: 'Xác nhận chuyến đi',
    child: MapPanel(
      map: RideMap(pickup: draft.from, destination: draft.to),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Surface(
            child: RouteSummary(from: draft.from, to: draft.to),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => context.pop(),
            child: const Text('Chỉnh sửa điểm'),
          ),
          const SizedBox(height: 8),
          FareCard(draft.estimate),
          const SizedBox(height: 24),
          ActionButton(
            label: 'Tìm tài xế',
            onPressed: () async {
              final ride = await ref
                  .read(repositoryProvider)
                  .book(draft.from, draft.to);
              if (context.mounted) context.go('/passenger/ride/${ride.id}');
            },
          ),
        ],
      ),
    ),
  );
}

class PassengerRide extends ConsumerStatefulWidget {
  const PassengerRide(this.rideId, {super.key});
  final String rideId;
  @override
  ConsumerState<PassengerRide> createState() => _PassengerRideState();
}

class _PassengerRideState extends ConsumerState<PassengerRide>
    with WidgetsBindingObserver {
  Timer? timer;
  String? connectionError;
  DateTime? updated;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
  }

  Future<void> refresh() async {
    try {
      await ref.read(repositoryProvider).refreshRide(widget.rideId);
      if (mounted) {
        setState(() {
          connectionError = null;
          updated = DateTime.now();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => connectionError =
              'Chưa cập nhật được chuyến. Đang thử kết nối lại.',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
      _start();
    } else {
      timer?.cancel();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(dataProvider).repo,
        user = ref.watch(sessionProvider);
    final ride = repo.rides
        .where((r) => r.id == widget.rideId && r.passengerId == user?.id)
        .firstOrNull;
    if (ride == null) {
      return const BragPage(
        title: 'Chuyến đi',
        child: EmptyState(
          'Không tìm thấy chuyến',
          'Chuyến không tồn tại hoặc không thuộc tài khoản của bạn.',
        ),
      );
    }
    final searching = [
      RideStatus.searching,
      RideStatus.dispatching,
    ].contains(ride.status);
    final driver = ride.driverId == null ? null : repo.account(ride.driverId!);
    return BragPage(
      title: searching ? 'Đang tìm tài xế' : ride.status.label,
      child: MapPanel(
        map: RideMap(
          pickup: ride.pickup,
          destination: ride.destination,
          driver: ride.driverPosition,
        ),
        panel: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (connectionError != null) ...[
              Surface(
                child: Column(
                  children: [
                    Text(
                      connectionError!,
                      style: const TextStyle(color: danger),
                    ),
                    TextButton(
                      onPressed: refresh,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (searching) ...[
              const LinearProgressIndicator(semanticsLabel: 'Đang tìm tài xế'),
              const SizedBox(height: 16),
              Text(
                'Đang tìm tài xế phù hợp',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Yêu cầu đang được gửi lần lượt tới các tài xế gần điểm đón.',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 24),
            ] else ...[
              Align(
                alignment: Alignment.centerLeft,
                child: StatusBadge(
                  ride.status.label,
                  error: ride.status == RideStatus.cancelled,
                ),
              ),
              const SizedBox(height: 16),
              if (driver != null) ...[
                Surface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.directions_car_outlined,
                        color: brandGreen,
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        driver.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 18,
                        ),
                      ),
                      Text('${driver.vehicle} · ${driver.plate}'),
                      if (!ride.status.terminal) ...[
                        const SizedBox(height: 8),
                        Text(
                          updated == null
                              ? 'Vị trí làm mới mỗi 5 giây'
                              : 'Cập nhật lúc ${updated!.hour}:${updated!.minute.toString().padLeft(2, '0')}:${updated!.second.toString().padLeft(2, '0')}',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (ride.status != RideStatus.cancelled) ...[
                TripProgress(ride.status),
                const SizedBox(height: 16),
              ],
              if (ride.status == RideStatus.cancelled) ...[
                const Text(
                  'Chuyến đã hủy do yêu cầu hủy hoặc không có tài xế nhận.',
                ),
                const SizedBox(height: 16),
              ],
            ],
            Surface(
              child: RouteSummary(from: ride.pickup, to: ride.destination),
            ),
            const SizedBox(height: 16),
            FareCard(ride.estimate),
            const SizedBox(height: 24),
            if (ride.status.canCancel)
              ActionButton(
                label: searching ? 'Hủy tìm xe' : 'Hủy chuyến',
                secondary: true,
                destructive: true,
                onPressed: () async {
                  if (await confirm(
                    context,
                    'Hủy chuyến?',
                    'Bạn muốn dừng yêu cầu đặt xe này?',
                    action: 'Hủy chuyến',
                  )) {
                    await repo.cancel(ride.id);
                  }
                },
              ),
            if (ride.status.terminal)
              ActionButton(
                label: 'Về trang đặt xe',
                onPressed: () async => context.go('/passenger'),
              ),
          ],
        ),
      ),
    );
  }
}
