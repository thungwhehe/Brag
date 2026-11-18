import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/place_search.dart';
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
  Place? candidate;
  int step = 0;
  bool editing = false, hasDestination = false;

  void choose(Place place) => setState(() {
    candidate = place;
    editing = false;
  });
  void editPoint(int next) => setState(() {
    step = next;
    candidate = next == 0 ? from : to;
    editing = false;
  });

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(dataProvider).repo,
        user = ref.watch(sessionProvider);
    final active = repo.rides
        .where((r) => r.passengerId == user?.id && !r.status.terminal)
        .firstOrNull;
    final pickupStep = step == 0;
    final reviewing = step == 2;
    return BragPage(
      title: 'Bạn muốn đi đâu?',
      child: MapPanel(
        mapHeight: 300,
        map: RideMap(
          pickup: pickupStep ? candidate ?? from : from,
          destination: step == 1 ? candidate ?? to : to,
          showPickup: !pickupStep || candidate != null,
          showDestination: reviewing || (step == 1 && candidate != null),
          showRoute:
              !editing && (reviewing || (step == 1 && candidate != null)),
          onTap: reviewing ? null : choose,
        ),
        footer: ActionButton(
          label: active != null
              ? 'Tiếp tục chuyến đang hoạt động'
              : pickupStep
              ? 'Xác nhận điểm đón'
              : step == 1
              ? 'Xác nhận điểm đến'
              : 'Xem cước ước tính',
          onPressed:
              active == null && !reviewing && (candidate == null || editing)
              ? null
              : () async {
                  if (active != null) {
                    context.go('/passenger/ride/${active.id}');
                    return;
                  }
                  if (pickupStep) {
                    setState(() {
                      from = candidate!;
                      candidate = hasDestination ? to : null;
                      step = 1;
                      editing = false;
                    });
                    return;
                  }
                  if (step == 1) {
                    if (from.lat == candidate!.lat &&
                        from.lng == candidate!.lng) {
                      throw const AppFailure('Điểm đến phải khác điểm đón.');
                    }
                    setState(() {
                      to = candidate!;
                      hasDestination = true;
                      candidate = null;
                      step = 2;
                      editing = false;
                    });
                    return;
                  }
                  final fare = await ref
                      .read(repositoryProvider)
                      .estimate(from, to);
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
              reviewing ? 'CHUYẾN ĐI CỦA BẠN' : 'BƯỚC ${step + 1}/2',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: muted,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              reviewing
                  ? 'Kiểm tra hành trình'
                  : pickupStep
                  ? 'Bạn muốn được đón ở đâu?'
                  : 'Bạn muốn đến đâu?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 20),
            if (!pickupStep) ...[
              RoutePointButton(
                label: 'Điểm đón',
                place: from,
                selected: false,
                icon: Icons.radio_button_checked,
                onPressed: () => editPoint(0),
              ),
              const SizedBox(height: 16),
            ],
            if (reviewing) ...[
              RoutePointButton(
                label: 'Điểm đến',
                place: to,
                selected: false,
                icon: Icons.location_on_outlined,
                onPressed: () => editPoint(1),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Đổi điểm đón và điểm đến',
                  icon: const Icon(Icons.swap_vert_rounded),
                  onPressed: () => setState(() {
                    final old = from;
                    from = to;
                    to = old;
                  }),
                ),
              ),
            ] else ...[
              PlaceSearch(
                key: ValueKey(
                  pickupStep ? 'pickup-search' : 'destination-search',
                ),
                pickup: pickupStep,
                place: candidate,
                onEditingChanged: (value) => setState(() => editing = value),
                onSelected: choose,
              ),
              const SizedBox(height: 16),
              Text(
                pickupStep
                    ? 'Tìm địa chỉ hoặc chạm trên bản đồ để chọn điểm đón, rồi bấm xác nhận.'
                    : 'Điểm đón đã được lưu. Tìm địa chỉ hoặc chạm trên cùng bản đồ để chọn điểm đến.',
                style: const TextStyle(color: muted, fontSize: 13),
              ),
              if (editing)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Chọn một địa chỉ trong danh sách gợi ý để xác nhận tọa độ.',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                ),
              const SizedBox(height: 16),
              ActionButton(
                label: 'Dùng vị trí hiện tại',
                secondary: true,
                onPressed: () async {
                  final requestedStep = step;
                  final place = await currentPlace();
                  if (mounted && step == requestedStep) choose(place);
                },
              ),
            ],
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
