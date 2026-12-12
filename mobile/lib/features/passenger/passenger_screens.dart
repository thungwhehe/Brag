import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/data/brag_repository.dart';
import '../../core/data/goong_service.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/place_search.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

class PassengerHome extends ConsumerStatefulWidget {
  const PassengerHome({super.key});
  @override
  ConsumerState<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends ConsumerState<PassengerHome> {
  Place from = Place.pickup, to = Place.destination;
  Place? candidate;
  VehicleType vehicleType = VehicleType.car4;

  /// 0: choose pickup, 1: choose destination, 2: choose vehicle and book.
  int step = 0;
  bool editing = false, hasDestination = false;

  /// [locating]: the first, automatic GPS fix (shown as text only, since the
  /// permission prompt may wait on the user). [findingMe]: the GPS button.
  bool locating = false, findingMe = false;

  int selectionVersion = 0, fareVersion = 0;
  String? pinStatus;
  ({Place from, Place to, VehicleType vehicle, GoongRoute route})? routePreview;
  ({Place from, Place to, Map<VehicleType, FareEstimate> fares})? fares;
  ({Place from, Place to})? faresRequested;
  final sheet = DraggableScrollableController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startAtCurrentPlace());
  }

  @override
  void dispose() {
    sheet.dispose();
    super.dispose();
  }

  /// Like ride apps do, pick the passenger up where they are and go straight
  /// to the destination. Without GPS, they choose the pickup first.
  Future<void> _startAtCurrentPlace() async {
    if (!mounted) return;
    final version = selectionVersion;
    setState(() => locating = true);
    try {
      final here = await currentPlace();
      if (!mounted || version != selectionVersion || step != 0) return;
      setState(() {
        from = here;
        candidate = null;
        step = 1;
      });
      final resolved = await ref.read(goongProvider).describePin(here);
      if (!mounted || resolved.address == null) return;
      if (from.lat == here.lat && from.lng == here.lng) {
        setState(
          () => from = Place(
            resolved.label,
            here.lat,
            here.lng,
            name: 'Vị trí hiện tại',
            address: resolved.address,
          ),
        );
      }
    } catch (_) {
      // No GPS: the passenger picks the pickup on the map or by search.
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void choose(Place place) => setState(() {
    selectionVersion++;
    pinStatus = null;
    candidate = place;
    editing = false;
  });
  Future<void> selectPin(Place pin) async {
    choose(pin);
    final version = selectionVersion;
    setState(() => pinStatus = 'Đang tìm địa chỉ…');
    try {
      final resolved = await ref.read(goongProvider).describePin(pin);
      if (!mounted || version != selectionVersion) return;
      setState(() {
        candidate = resolved;
        pinStatus = resolved.address == null
            ? 'Chưa tìm thấy địa chỉ ở đây.'
            : null;
      });
    } catch (_) {
      if (mounted && version == selectionVersion) {
        setState(
          () => pinStatus = 'Chưa tra được địa chỉ. Bạn vẫn có thể xác nhận.',
        );
      }
    }
  }

  Future<void> editLandmark() async {
    final pin = candidate!;
    var landmark = pin.landmark;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => PointerInterceptor(
        child: AlertDialog(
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

  void swapPoints() => setState(() {
    selectionVersion++;
    final previousPickup = from;
    from = to;
    to = previousPickup;
  });

  /// Prices for every vehicle type, so the passenger compares before booking.
  Future<void> loadFares() async {
    final version = ++fareVersion;
    final pickup = from, destination = to;
    faresRequested = (from: pickup, to: destination);
    final repo = ref.read(repositoryProvider);
    try {
      final results = await Future.wait([
        for (final type in VehicleType.values)
          repo.estimate(pickup, destination, vehicleType: type),
      ]);
      if (!mounted || version != fareVersion) return;
      setState(
        () => fares = (
          from: pickup,
          to: destination,
          fares: {for (final fare in results) fare.vehicleType: fare},
        ),
      );
    } catch (error) {
      if (mounted && version == fareVersion) showFailure(context, error);
    }
  }

  List<Place> recentPlaces(BragRepository repo, String? userId) {
    final seen = <String>{from.label};
    final rides = repo.rides.where((r) => r.passengerId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return [
      for (final ride in rides)
        for (final place in [ride.destination, ride.pickup])
          if (seen.add(place.label)) place,
    ].take(4).toList();
  }

  void expandSheet() {
    if (sheet.isAttached && sheet.size < .9) {
      unawaited(
        sheet.animateTo(
          .94,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(dataProvider).repo,
        user = ref.watch(sessionProvider);
    final active = repo.rides
        .where((r) => r.passengerId == user?.id && !r.status.terminal)
        .firstOrNull;
    final pickupStep = step == 0;
    final reviewing = step == 2;
    final mapPickup = pickupStep ? candidate ?? from : from;
    final mapDestination = step == 1 ? candidate ?? to : to;
    final mapVehicle = vehicleType;
    final preview = routePreview;
    final route =
        preview != null &&
            preview.from.lat == mapPickup.lat &&
            preview.from.lng == mapPickup.lng &&
            preview.to.lat == mapDestination.lat &&
            preview.to.lng == mapDestination.lng &&
            preview.vehicle == mapVehicle
        ? preview.route
        : null;
    final prices = fares;
    final fareList =
        prices != null &&
            prices.from.lat == from.lat &&
            prices.from.lng == from.lng &&
            prices.to.lat == to.lat &&
            prices.to.lng == to.lng
        ? prices.fares
        : null;
    final requested = faresRequested;
    if (reviewing &&
        fareList == null &&
        active == null &&
        !(requested != null &&
            requested.from.lat == from.lat &&
            requested.from.lng == from.lng &&
            requested.to.lat == to.lat &&
            requested.to.lng == to.lng)) {
      faresRequested = (from: from, to: to);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && step == 2) loadFares();
      });
    }
    final selectedFare = fareList?[vehicleType];
    final footerLabel = active != null
        ? 'Tiếp tục chuyến đang hoạt động'
        : pickupStep
        ? 'Xác nhận điểm đón'
        : step == 1
        ? 'Xác nhận điểm đến'
        : selectedFare == null
        ? 'Đặt ${vehicleType.label}'
        : 'Đặt ${vehicleType.label} · ${money(selectedFare.fare)}';
    final recent = step == 1 && candidate == null && !editing
        ? recentPlaces(repo, user?.id)
        : const <Place>[];
    return MapScreen(
      sheetController: sheet,
      sheetSize: reviewing ? .56 : .42,
      map: RideMap(
        pickup: mapPickup,
        destination: mapDestination,
        vehicleType: mapVehicle,
        showRouteEstimate: false,
        onRouteLoaded: (route) => setState(() {
          routePreview = (
            from: mapPickup,
            to: mapDestination,
            vehicle: mapVehicle,
            route: route,
          );
        }),
        showPickup: !pickupStep,
        showDestination: reviewing,
        showRoute: reviewing,
        onTap: reviewing ? null : selectPin,
        onCenterPicked: reviewing ? null : selectPin,
        focus: reviewing ? null : candidate,
        centerPinLabel: pickupStep ? 'Điểm đón' : 'Điểm đến',
      ),
      footer: ActionButton(
        label: footerLabel,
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
                final version = selectionVersion;
                final ride = await ref
                    .read(repositoryProvider)
                    .book(from, to, vehicleType: vehicleType);
                if (context.mounted && version == selectionVersion) {
                  context.go('/passenger/ride/${ride.id}');
                }
              },
      ),
      panel: reviewing
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Chọn loại xe',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                _RouteReviewHeader(
                  from: from,
                  to: to,
                  editPickup: () => editPoint(0),
                  editDestination: () => editPoint(1),
                  swap: swapPoints,
                ),
                if (route != null) ...[
                  const SizedBox(height: 16),
                  _RouteDetails(route),
                ],
                if (active == null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    container: true,
                    label: 'Loại phương tiện',
                    child: Column(
                      children: [
                        for (final type in VehicleType.values)
                          _VehicleOption(
                            type: type,
                            fare: fareList?[type],
                            loading: fareList == null,
                            selected: vehicleType == type,
                            onTap: () => setState(() {
                              selectionVersion++;
                              vehicleType = type;
                            }),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  pickupStep ? 'Bạn muốn được đón ở đâu?' : 'Bạn muốn đi đâu?',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                if (!pickupStep) ...[
                  RoutePointButton(
                    label: 'Điểm đón',
                    place: from,
                    selected: false,
                    icon: Icons.radio_button_checked,
                    onPressed: () => editPoint(0),
                  ),
                  const SizedBox(height: 10),
                ],
                PlaceSearch(
                  key: ValueKey(
                    pickupStep ? 'pickup-search' : 'destination-search',
                  ),
                  pickup: pickupStep,
                  place: candidate,
                  onFocused: expandSheet,
                  onEditingChanged: (value) => setState(() {
                    selectionVersion++;
                    pinStatus = null;
                    editing = value;
                  }),
                  onSelected: choose,
                ),
                if (pinStatus != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      pinStatus!,
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                  ),
                if (candidate == null && !editing)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      locating
                          ? 'Đang lấy vị trí của bạn…'
                          : 'Kéo bản đồ để đặt ghim, hoặc tìm địa chỉ.',
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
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
                if (pickupStep && !editing)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: findingMe
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded),
                      label: const Text('Dùng vị trí hiện tại'),
                      onPressed: findingMe
                          ? null
                          : () async {
                              final version = ++selectionVersion;
                              setState(() => findingMe = true);
                              try {
                                final place = await currentPlace();
                                if (mounted && version == selectionVersion) {
                                  await selectPin(place);
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  showFailure(context, error);
                                }
                              } finally {
                                if (mounted) setState(() => findingMe = false);
                              }
                            },
                    ),
                  ),
                // Carpool is another way to travel, offered before the
                // passenger commits to an on-demand ride.
                if (pickupStep && !editing && active == null) ...[
                  const SizedBox(height: 8),
                  const Divider(height: 1),
                  const SizedBox(height: 4),
                  const CarpoolShortcut(
                    title: 'Đi xe ghép',
                    subtitle: 'Đặt chỗ trên chuyến đã lên lịch',
                  ),
                ],
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Gần đây',
                    style: TextStyle(color: muted, fontWeight: FontWeight.w600),
                  ),
                  for (final place in recent)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: softFill,
                        child: Icon(Icons.history_rounded, color: ink),
                      ),
                      title: Text(
                        place.name ?? place.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: place.address == null
                          ? null
                          : Text(
                              place.address!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onTap: () => choose(place),
                    ),
                ],
              ],
            ),
    );
  }
}

class _VehicleOption extends StatelessWidget {
  const _VehicleOption({
    required this.type,
    required this.fare,
    required this.loading,
    required this.selected,
    required this.onTap,
  });
  final VehicleType type;
  final FareEstimate? fare;
  final bool loading, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, note) = switch (type) {
      VehicleType.motorbike => (Icons.two_wheeler_rounded, 'Nhanh, tiết kiệm'),
      VehicleType.car4 => (Icons.directions_car_rounded, 'Thoải mái, máy lạnh'),
      VehicleType.car7 => (
        Icons.airport_shuttle_rounded,
        'Rộng rãi cho nhóm, nhiều hành lý',
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? brandTint : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusCard),
            side: BorderSide(
              color: selected ? brandGreen : line,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: selected ? Colors.white : softFill,
                      borderRadius: BorderRadius.circular(radiusControl),
                    ),
                    child: Icon(icon, color: selected ? brandGreen : ink),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          note,
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (fare case final estimate?)
                    Text(
                      money(estimate.fare),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    )
                  else if (loading)
                    const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RouteReviewHeader extends StatelessWidget {
  const _RouteReviewHeader({
    required this.from,
    required this.to,
    required this.editPickup,
    required this.editDestination,
    required this.swap,
  });

  final Place from, to;
  final VoidCallback editPickup, editDestination, swap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          children: [
            RoutePointButton(
              label: 'Điểm đón',
              place: from,
              selected: false,
              icon: Icons.radio_button_checked,
              onPressed: editPickup,
            ),
            const SizedBox(height: 8),
            RoutePointButton(
              label: 'Điểm đến',
              place: to,
              selected: false,
              icon: Icons.location_on_outlined,
              onPressed: editDestination,
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      IconButton(
        tooltip: 'Đổi điểm đón và điểm đến',
        icon: const Icon(Icons.swap_vert_rounded, color: brandGreen),
        style: IconButton.styleFrom(backgroundColor: brandTint),
        onPressed: swap,
      ),
    ],
  );
}

class _RouteDetails extends StatelessWidget {
  const _RouteDetails(this.route);

  final GoongRoute route;

  @override
  Widget build(BuildContext context) {
    final minutes = (route.durationSeconds / 60).ceil();
    final km = (route.distanceMeters / 1000)
        .toStringAsFixed(1)
        .replaceAll('.', ',');
    final details = [
      if (minutes > 0) '$minutes phút',
      if (route.distanceMeters > 0) '$km km',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (details.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.route_rounded, color: brandGreen),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      details.join(' · '),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (minutes > 0) ...[
                      const SizedBox(height: 4),
                      _RouteArrival(
                        duration: Duration(
                          seconds: route.durationSeconds.ceil(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        if (route.summary case final summary?) ...[
          const SizedBox(height: 8),
          Text(summary, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
    );
  }
}

class _RouteArrival extends StatefulWidget {
  const _RouteArrival({required this.duration});

  final Duration duration;

  @override
  State<_RouteArrival> createState() => _RouteArrivalState();
}

class _RouteArrivalState extends State<_RouteArrival> {
  late final Timer timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final arrival = now.add(widget.duration);
    return Text(
      'Đến khoảng ${_formatArrival(context, now, arrival)} nếu đi ngay',
      style: Theme.of(context).textTheme.bodyMedium,
    );
  }
}

String _formatArrival(BuildContext context, DateTime now, DateTime arrival) {
  final time = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(arrival),
    alwaysUse24HourFormat: true,
  );
  return DateUtils.isSameDay(now, arrival)
      ? time
      : '$time ngày ${arrival.day}/${arrival.month}';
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
  ({String rideId, Duration? duration})? tripTime;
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
        setState(() => connectionError = null);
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
    final positionAt = ride.driverPositionAt?.toLocal();
    final now = DateTime.now();
    return MapScreen(
      sheetSize: searching ? .42 : .52,
      map: RideMap(
        pickup: ride.pickup,
        vehicleType: ride.estimate.vehicleType,
        destination: ride.destination,
        onRouteLoaded: ride.status.terminal
            ? null
            : (route) => setState(() {
                tripTime = (
                  rideId: ride.id,
                  duration: route.durationSeconds > 0
                      ? Duration(seconds: route.durationSeconds.ceil())
                      : null,
                );
              }),
        driver: ride.status.terminal ? null : ride.driverPosition,
        passenger: ride.status.terminal ? null : ride.passengerPosition,
        showDriverFocus:
            ride.status == RideStatus.accepted ||
            ride.status == RideStatus.arrived,
      ),
      footer: ride.status.terminal
          ? ActionButton(
              label: 'Về trang đặt xe',
              onPressed: () async => context.go('/passenger'),
            )
          : null,
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PassengerRideTimes(
            ride: ride,
            tripDuration: tripTime?.rideId == ride.id
                ? tripTime?.duration
                : null,
          ),
          if (searching) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(borderRadius: BorderRadius.circular(3)),
          ],
          if (connectionError != null) ...[
            const SizedBox(height: 16),
            Surface(
              child: Row(
                children: [
                  const Icon(Icons.wifi_off_rounded, color: danger),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      connectionError!,
                      style: const TextStyle(color: danger),
                    ),
                  ),
                  TextButton(onPressed: refresh, child: const Text('Thử lại')),
                ],
              ),
            ),
          ],
          if (driver != null && !searching) ...[
            const SizedBox(height: 16),
            _DriverCard(
              driver: driver,
              live: !ride.status.terminal,
              position: ride.status.terminal
                  ? null
                  : positionAt == null
                  ? 'Đang chờ vị trí GPS của tài xế'
                  : '${now.difference(positionAt).inSeconds < 30 ? 'Vị trí lúc' : 'Vị trí cuối lúc'} ${_formatArrival(context, now, positionAt)}',
            ),
          ],
          if (!searching && ride.status != RideStatus.cancelled) ...[
            const SizedBox(height: 20),
            TripProgress(ride.status),
          ],
          const SizedBox(height: 20),
          RouteSummary(from: ride.pickup, to: ride.destination),
          const SizedBox(height: 16),
          FareCard(ride.estimate, showDistance: false),
          if (!ride.status.terminal && ride.driverId != null) ...[
            const SizedBox(height: 8),
            Material(
              color: Colors.transparent,
              child: SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Chia sẻ vị trí với tài xế'),
                subtitle: Text(
                  sharingError ??
                      'Tài xế sẽ thấy GPS của bạn trong chuyến này.',
                  style: TextStyle(
                    color: sharingError == null ? muted : danger,
                    fontSize: 13,
                  ),
                ),
                value: sharing,
                onChanged: (value) => value ? startSharing() : stopSharing(),
              ),
            ),
          ],
          if (ride.status.canCancel) ...[
            const SizedBox(height: 16),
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
          ],
        ],
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({
    required this.driver,
    required this.live,
    required this.position,
  });
  final Account driver;
  final bool live;
  final String? position;

  @override
  Widget build(BuildContext context) => Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: Colors.white,
              child: Text(
                initials(driver.name),
                style: const TextStyle(
                  color: brandGreen,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    driver.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                    ),
                  ),
                  Text(
                    driver.vehicle,
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (driver.plate.isNotEmpty)
              Semantics(
                label: 'Biển số ${driver.plate}',
                excludeSemantics: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: ink, width: 1.5),
                  ),
                  child: Text(
                    driver.plate,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .5,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (position case final text?) ...[
          const SizedBox(height: 10),
          Text(text, style: const TextStyle(color: muted, fontSize: 12)),
        ],
        if (live && driver.phone.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _ContactButton(
                  icon: Icons.call_rounded,
                  label: 'Gọi',
                  tooltip: 'Gọi tài xế',
                  onPressed: () => contactPhone(driver.phone),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ContactButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Nhắn tin',
                  tooltip: 'Nhắn tin cho tài xế',
                  onPressed: () => contactPhone(driver.phone, sms: true),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _ContactButton extends StatelessWidget {
  const _ContactButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String label, tooltip;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: brandGreen,
        minimumSize: const Size(48, 46),
      ),
      icon: Icon(icon, size: 20),
      label: Text(label),
      onPressed: () async {
        try {
          await onPressed();
        } catch (error) {
          if (context.mounted) showFailure(context, error);
        }
      },
    ),
  );
}

class _PassengerRideTimes extends ConsumerStatefulWidget {
  const _PassengerRideTimes({required this.ride, required this.tripDuration});

  final Ride ride;
  final Duration? tripDuration;

  @override
  ConsumerState<_PassengerRideTimes> createState() =>
      _PassengerRideTimesState();
}

class _PassengerRideTimesState extends ConsumerState<_PassengerRideTimes> {
  static const _updateInterval = Duration(seconds: 15);
  static const _maxPositionAge = Duration(seconds: 30);

  DateTime? _requestedAt, _arrival;
  bool _loading = false;
  int _version = 0;

  bool get _needsDriverRoute =>
      widget.ride.status == RideStatus.accepted ||
      widget.ride.status == RideStatus.inProgress;

  bool _hasDriverPosition(DateTime now) {
    final at = widget.ride.driverPositionAt;
    return widget.ride.driverPosition != null &&
        at != null &&
        now.difference(at) < _maxPositionAge;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_updateRoute());
  }

  @override
  void didUpdateWidget(covariant _PassengerRideTimes oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldRide = oldWidget.ride, ride = widget.ride;
    if (oldRide.id != ride.id ||
        oldRide.status != ride.status ||
        oldRide.driverId != ride.driverId ||
        !_hasDriverPosition(DateTime.now())) {
      _version++;
      _requestedAt = null;
      _arrival = null;
      _loading = false;
    }
    unawaited(_updateRoute());
  }

  Future<void> _updateRoute() async {
    final now = DateTime.now();
    if (!_needsDriverRoute || !_hasDriverPosition(now) || _loading) return;
    final lastRequest = _requestedAt;
    if (lastRequest != null && now.difference(lastRequest) < _updateInterval) {
      return;
    }
    final service = ref.read(goongProvider);
    if (!service.configured) return;
    final ride = widget.ride;
    final from = ride.driverPosition!;
    final target = ride.status == RideStatus.accepted
        ? ride.pickup
        : ride.destination;
    _requestedAt = now;
    _loading = true;
    final version = ++_version;
    DateTime? arrival;
    try {
      final route = await service.route(
        from,
        target,
        vehicleType: ride.estimate.vehicleType,
      );
      if (route.durationSeconds > 0 ||
          (from.lat == target.lat && from.lng == target.lng)) {
        arrival = now.add(Duration(seconds: route.durationSeconds.ceil()));
      }
    } catch (_) {
      // The next position refresh can retry the route.
    }
    if (mounted && version == _version) {
      setState(() {
        _arrival = arrival;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final hasPosition = _hasDriverPosition(now);
    final arrival = hasPosition ? _arrival : null;
    final status = widget.ride.status;
    final tripDuration = widget.tripDuration;
    final dropoff = switch (status) {
      RideStatus.accepted when arrival != null && tripDuration != null =>
        arrival.add(tripDuration),
      RideStatus.arrived when tripDuration != null => now.add(tripDuration),
      RideStatus.inProgress => arrival,
      _ => null,
    };
    final pendingRoute = !hasPosition
        ? 'Chờ vị trí tài xế'
        : _loading
        ? 'Đang tính…'
        : 'Chưa có thời gian';
    final pickupLabel = switch (status) {
      RideStatus.accepted when arrival != null => _formatArrival(
        context,
        now,
        arrival,
      ),
      RideStatus.accepted => pendingRoute,
      RideStatus.arrived => 'Tài xế đã đến',
      RideStatus.inProgress => 'Đã đón khách',
      _ => 'Chờ tài xế nhận',
    };
    final dropoffLabel = dropoff != null
        ? _formatArrival(context, now, dropoff)
        : switch (status) {
            RideStatus.arrived => 'Chưa có thời gian',
            RideStatus.inProgress => pendingRoute,
            RideStatus.accepted when arrival != null => 'Chưa có thời gian',
            _ =>
              tripDuration == null
                  ? 'Chờ giờ đón'
                  : '${(tripDuration.inSeconds / 60).ceil()} phút sau khi đón',
          };
    final (headline, note) = switch (status) {
      RideStatus.searching || RideStatus.dispatching => (
        'Đang tìm tài xế',
        'Đang mời tài xế phù hợp ở gần bạn.',
      ),
      RideStatus.accepted when arrival != null => (
        'Tài xế đến trong ${math.max(1, (arrival.difference(now).inSeconds / 60).ceil())} phút',
        'Hãy chuẩn bị ở điểm đón.',
      ),
      RideStatus.accepted => ('Tài xế đang đến', 'Hãy chuẩn bị ở điểm đón.'),
      RideStatus.arrived => (
        'Tài xế đã đến',
        'Kiểm tra biển số trước khi lên xe.',
      ),
      RideStatus.inProgress when dropoff != null => (
        'Đến nơi lúc ${_formatArrival(context, now, dropoff)}',
        'Đang trên đường đến điểm trả.',
      ),
      RideStatus.inProgress => ('Đang di chuyển', null),
      RideStatus.completed => ('Chuyến đi đã hoàn thành', 'Cảm ơn bạn!'),
      RideStatus.cancelled => (
        'Chuyến đã hủy',
        'Do bạn hủy hoặc chưa có tài xế nhận.',
      ),
    };
    final searching =
        status == RideStatus.searching || status == RideStatus.dispatching;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              if (searching) ...[const PulseRings(), const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 24),
                    ),
                    if (note != null)
                      Text(note, style: const TextStyle(color: muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!status.terminal) ...[
          const SizedBox(height: 8),
          InfoRow('Đến đón dự kiến', pickupLabel),
          InfoRow('Đến nơi dự kiến', dropoffLabel),
        ],
      ],
    );
  }
}
