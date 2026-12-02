import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/brag_repository.dart';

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

  int selectionVersion = 0;
  String? pinStatus;

  void choose(Place place) => setState(() {
    selectionVersion++;
    pinStatus = null;
    candidate = place;
    editing = false;
  });
  Future<void> selectPin(Place pin) async {
    choose(pin);
    final version = selectionVersion;
    setState(() => pinStatus = 'Đang tìm địa chỉ gần ghim…');
    try {
      final resolved = await ref.read(goongProvider).describePin(pin);
      if (!mounted || version != selectionVersion) return;
      setState(() {
        candidate = resolved;
        pinStatus = resolved.address == null
            ? 'Chưa tìm thấy địa chỉ gần ghim.'
            : null;
      });
    } catch (_) {
      if (mounted && version == selectionVersion) {
        setState(
          () => pinStatus =
              'Chưa tra được địa chỉ. Bạn vẫn có thể xác nhận vị trí ghim.',
        );
      }
    }
  }

  Future<void> editLandmark() async {
    final pin = candidate!;
    var landmark = pin.landmark;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mốc nhận biết điểm đón'),
        content: TextFormField(
          initialValue: landmark,
          autofocus: true,
          maxLength: 120,
          decoration: const InputDecoration(
            hintText: 'Ví dụ: trước cổng khám bệnh',
          ),
          onChanged: (text) => landmark = text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, landmark.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (!mounted || value == null || candidate == null) return;
    final current = candidate!;
    choose(
      Place(
        current.label,
        current.lat,
        current.lng,
        name: current.name,
        address: current.address,
        landmark: value,
      ),
    );
  }

  void editPoint(int next) => setState(() {
    selectionVersion++;
    pinStatus = null;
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
          onTap: reviewing ? null : selectPin,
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
                  selectionVersion++;
                  pinStatus = null;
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
                onEditingChanged: (value) => setState(() {
                  selectionVersion++;
                  pinStatus = null;
                  editing = value;
                }),
                onSelected: choose,
              ),
              const SizedBox(height: 16),
              Text(
                pickupStep
                    ? 'Tìm địa chỉ hoặc chạm trên bản đồ để chọn điểm đón, rồi bấm xác nhận.'
                    : 'Điểm đón đã được lưu. Tìm địa chỉ hoặc chạm trên cùng bản đồ để chọn điểm đến.',
                style: const TextStyle(color: muted, fontSize: 13),
              ),
              if (pickupStep && candidate != null && !editing)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.edit_location_alt_outlined),
                    onPressed: editLandmark,
                    label: Text(
                      candidate!.landmark.isEmpty
                          ? 'Thêm mốc nhận biết'
                          : candidate!.landmark,
                    ),
                  ),
                ),
              if (pinStatus != null) Text(pinStatus!),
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
                  final version = ++selectionVersion;
                  final place = await currentPlace();
                  if (mounted && version == selectionVersion) {
                    await selectPin(place);
                  }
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
  Timer? timer, locationTimer;
  late final BragRepository locationRepo;
  bool sharing = false, locating = false;
  int locationVersion = 0;
  String? sharingError;

  bool get canShare => locationRepo.rides.any(
    (ride) =>
        ride.id == widget.rideId &&
        ride.driverId != null &&
        !ride.status.terminal,
  );

  Future<void> publishLocation() async {
    if (!sharing || locating) return;
    if (!canShare) {
      await stopSharing();
      return;
    }
    locating = true;
    final version = locationVersion;
    try {
      final fix = await currentPosition();
      if (!mounted || !sharing || version != locationVersion || !canShare) {
        return;
      }
      if (!fix.accuracy.isFinite ||
          fix.accuracy > 65 ||
          DateTime.now().difference(fix.timestamp) >
              const Duration(seconds: 30)) {
        throw const AppFailure(
          'GPS chưa đủ chính xác. Hãy thử lại ở nơi thoáng.',
        );
      }
      await locationRepo.updateLocation(
        Place('Hành khách', fix.latitude, fix.longitude),
        rideId: widget.rideId,
      );
      if (mounted && version == locationVersion && sharingError != null) {
        setState(() => sharingError = null);
      }
    } catch (error) {
      if (mounted && version == locationVersion) {
        await stopSharing();
        if (mounted) {
          setState(
            () => sharingError = error is AppFailure
                ? error.message
                : 'Chưa gửi được vị trí GPS.',
          );
        }
      }
    } finally {
      locating = false;
    }
  }

  Future<void> stopSharing({bool notify = true}) async {
    locationTimer?.cancel();
    if (!sharing) return;
    sharing = false;
    locationVersion++;
    if (mounted && notify) setState(() => sharingError = null);
    try {
      await locationRepo.stopSharingLocation(rideId: widget.rideId);
    } catch (_) {
      if (mounted && notify) {
        setState(
          () =>
              sharingError = 'Mất kết nối. Vị trí đã gửi sẽ tự ẩn sau 30 giây.',
        );
      }
    }
  }

  Future<void> startSharing() async {
    setState(() {
      sharing = true;
      sharingError = null;
    });
    await publishLocation();
    if (mounted && sharing) {
      locationTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => publishLocation(),
      );
    }
  }

  String? connectionError;
  DateTime? updated;
  @override
  void initState() {
    super.initState();
    locationRepo = ref.read(repositoryProvider);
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
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden) {
        unawaited(stopSharing());
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    unawaited(stopSharing(notify: false));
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
          driver: ride.status.terminal ? null : ride.driverPosition,
          passenger: ride.status.terminal ? null : ride.passengerPosition,
        ),
        panel: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!ride.status.terminal && ride.driverId != null) ...[
              Material(
                color: Colors.transparent,
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Chia sẻ vị trí với tài xế'),
                  subtitle: Text(
                    sharingError ??
                        'Tài xế sẽ thấy GPS của bạn trong chuyến này.',
                  ),
                  value: sharing,
                  onChanged: (value) => value ? startSharing() : stopSharing(),
                ),
              ),
              const SizedBox(height: 12),
            ],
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
