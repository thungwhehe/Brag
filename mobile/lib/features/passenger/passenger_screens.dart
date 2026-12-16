import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/data/brag_repository.dart';
import '../../core/data/api_brag_repository.dart';
import '../../core/data/goong_service.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../core/ui/ride_map.dart';
import '../../core/ui/place_search.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/vehicle_art.dart';
import '../../core/ui/widgets.dart';
import '../driver/route_progress.dart';
import '../../core/ui/traffic_controller.dart';
import 'route_choices.dart';

final _activePassengerRide = Provider<Ride?>((ref) {
  final user = ref.watch(sessionProvider);
  return ref
      .watch(dataProvider)
      .repo
      .rides
      .where((r) => r.passengerId == user?.id && !r.status.terminal)
      .firstOrNull;
});

class PassengerHome extends ConsumerStatefulWidget {
  const PassengerHome({super.key});
  @override
  ConsumerState<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends ConsumerState<PassengerHome> {
  String? _completedRideId;

  @override
  Widget build(BuildContext context) {
    // The booking screen stays mounted underneath the live ride. Replace its
    // entire draft only when that passenger's active ride finishes.
    ref.listen(_activePassengerRide, (previous, current) {
      if (previous == null || current != null) return;
      final completed = ref
          .read(repositoryProvider)
          .rides
          .any(
            (r) =>
                r.id == previous.id &&
                r.passengerId == previous.passengerId &&
                r.status == RideStatus.completed,
          );
      if (completed) setState(() => _completedRideId = previous.id);
    });
    return _BookingForm(
      key: ValueKey(_completedRideId),
      autoPickup: _completedRideId == null,
    );
  }
}

class _BookingForm extends ConsumerStatefulWidget {
  const _BookingForm({super.key, required this.autoPickup});
  final bool autoPickup;

  @override
  ConsumerState<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends ConsumerState<_BookingForm> {
  Place from = Place.pickup, to = Place.destination;
  Place? candidate, gps;
  double? accuracy;
  bool fareFailed = false;
  Map<VehicleType, List<GoongRoute>> plans = {};
  final chosen = <VehicleType, GoongRoute>{};

  Future<Place> _locate() async {
    final fix = await currentPosition();
    final point = Place('Vị trí hiện tại', fix.latitude, fix.longitude);
    if (mounted) {
      setState(() {
        gps = point;
        accuracy = fix.accuracy;
      });
    }
    return point;
  }

  void _collapse() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (sheet.isAttached && sheet.size > .38) {
      unawaited(
        sheet.animateTo(
          .30,
          duration: const Duration(milliseconds: 210),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  Future<void> _recenter() async {
    final version = ++selectionVersion;
    try {
      final here = await _locate();
      if (mounted && version == selectionVersion) await selectPin(here);
    } catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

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
  late final traffic = TrafficController(
    () => ref.read(trafficServiceProvider(false)),
  );

  @override
  void initState() {
    super.initState();
    if (widget.autoPickup) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _startAtCurrentPlace(),
      );
    }
  }

  @override
  void dispose() {
    traffic.dispose();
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
      final here = await _locate();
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
    fareVersion++;
    fares = null;
    faresRequested = null;
    candidate = next == 0 ? from : to;
    editing = false;
  });

  /// Prices for every vehicle type, so the passenger compares before booking.
  Future<void> loadFares() async {
    final version = ++fareVersion;
    final pickup = from, destination = to;
    final service = ref.read(goongProvider);
    faresRequested = (from: pickup, to: destination);
    final repo = ref.read(repositoryProvider);
    try {
      final options = <VehicleType, List<GoongRoute>>{};
      if (service.configured && ref.read(mapTilesProvider)) {
        await Future.wait([
          for (final type in [VehicleType.motorbike, VehicleType.car4])
            () async {
              options[type] = await service.alternatives(
                pickup,
                destination,
                type,
              );
            }(),
        ]);
        options[VehicleType.car7] = options[VehicleType.car4]!;
      }
      if (!mounted || version != fareVersion) return;
      final results = await Future.wait([
        for (final type in VehicleType.values)
          repo.estimate(
            pickup,
            destination,
            vehicleType: type,
            road: repo is ApiBragRepository
                ? null
                : _road(options[type]?.firstOrNull),
          ),
      ]);
      if (!mounted || version != fareVersion) return;
      plans = options;
      chosen.clear();
      for (final fare in results) {
        final routes = plans[fare.vehicleType];
        if (routes == null || routes.isEmpty) continue;
        final match = routes.where((r) => r.id == fare.routeId).firstOrNull;
        if (fare.routeId != null && match == null) {
          throw const AppFailure('Tuyến đã thay đổi. Hãy tải lại.');
        }
        chosen[fare.vehicleType] = match ?? routes.first;
      }
      setState(
        () => fares = (
          from: pickup,
          to: destination,
          fares: {for (final fare in results) fare.vehicleType: fare},
        ),
      );
    } catch (error) {
      if (mounted && version == fareVersion) {
        setState(() => fareFailed = true);
        showFailure(context, error);
      }
    }
  }

  RoadChoice? _road(GoongRoute? r) => r?.id == null
      ? null
      : (id: r!.id!, km: math.max(.01, (r.distanceMeters / 10).round() / 100));

  Future<void> _selectRoute(GoongRoute r) async {
    if (r == chosen[vehicleType] ||
        fares == null ||
        fares!.fares.length != VehicleType.values.length ||
        fareFailed) {
      return;
    }
    final type = vehicleType;
    final version = ++fareVersion;
    final prev = fares!;
    setState(() {
      selectionVersion++;
      fareFailed = false;
      chosen[type] = r;
      prev.fares.remove(type);
    });
    try {
      final fare = await ref
          .read(repositoryProvider)
          .estimate(from, to, vehicleType: type, road: _road(r));
      if (!mounted || version != fareVersion) return;
      if (fare.routeId == null || fare.routeId != r.id) {
        throw const AppFailure('Máy chủ chưa hỗ trợ chọn tuyến.');
      }
      setState(() => prev.fares[type] = fare);
    } catch (e) {
      if (mounted && version == fareVersion) {
        setState(() => fareFailed = true);
        showFailure(context, e);
      }
    }
  }

  void _reload() {
    setState(() {
      fareVersion++;
      fareFailed = false;
      fares = null;
      faresRequested = null;
      plans = {};
      chosen.clear();
      routePreview = null;
    });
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

  /// Opening height of the sheet in the vehicle step, before its content has
  /// been measured.
  static const _vehicleSheet = .58;

  /// The vehicle panel, measured to open the sheet just far enough.
  final _vehiclePanel = GlobalKey();

  /// Panel height the sheet was last opened for, and whether the next fit may
  /// also lower a sheet the passenger left higher.
  double? _fittedHeight;
  bool _fitExact = false;

  /// Opens the sheet to the whole vehicle list, so the passenger does not
  /// drag it up to choose. Runs after each layout of the vehicle step: when
  /// the route or fares load and the panel grows, the sheet follows.
  void _fitVehicles() {
    if (!mounted || step != 2 || !sheet.isAttached) return;
    final height = _vehiclePanel.currentContext?.size?.height;
    if (height == null || height == _fittedHeight) return;
    _fittedHeight = height;
    // The drag handle above the panel (26) and the list's bottom padding (24).
    final target = sheet.pixelsToSize(height + 50).clamp(.3, .94);
    final exact = _fitExact;
    _fitExact = false;
    if ((sheet.size - target).abs() < .01) return;
    if (!exact && sheet.size > target) return;
    unawaited(
      sheet.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      ),
    );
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
    final active = ref.watch(_activePassengerRide);
    final pickupStep = step == 0;
    final reviewing = step == 2;
    final mapPickup = pickupStep ? candidate ?? from : from;
    final mapDestination = step == 1 ? candidate ?? to : to;
    final mapVehicle = vehicleType;
    final preview = routePreview;
    final fallback =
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
      fareFailed = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && step == 2) loadFares();
      });
    }
    final selectedFare = fareList?[vehicleType];
    final route = reviewing && fareList != null
        ? chosen[vehicleType] ?? fallback
        : null;
    final hasRouteChoice =
        selectedFare?.routeId != null ||
        (selectedFare == null && route?.id != null && !fareFailed);
    final alternatives = !hasRouteChoice
        ? const <GoongRoute>[]
        : plans[vehicleType] ?? const <GoongRoute>[];
    final footerLabel = active != null
        ? 'Tiếp tục chuyến đang hoạt động'
        : pickupStep
        ? 'Xác nhận điểm đón'
        : step == 1
        ? 'Xác nhận điểm đến'
        : fareFailed
        ? 'Tải lại báo giá'
        : selectedFare == null
        ? 'Đang tính cước…'
        // The chosen vehicle and its price are marked in the list above.
        : 'Đặt xe';
    final recent = step == 1 && candidate == null && !editing
        ? recentPlaces(repo, user?.id)
        : const <Place>[];
    if (reviewing) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitVehicles());
    }
    return MapScreen(
      sheetController: sheet,
      sheetSize: reviewing
          ? _vehicleSheet
          : pickupStep
          ? .41
          : .51,
      map: RideMap(
        scene: MapScene(
          simple: true,
          plan: route,
          traffic: traffic,
          alternatives: alternatives,
          choose: alternatives.length > 1 ? _selectRoute : null,
          gps: gps,
          accuracy: accuracy,
          locate: reviewing ? null : _recenter,
          onPan: _collapse,
        ),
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
        showRoute:
            reviewing &&
            (route != null || !ref.watch(goongProvider).configured),
        onTap: reviewing ? null : selectPin,
        onCenterPicked: reviewing ? null : selectPin,
        focus: reviewing ? null : candidate,
        centerPinLabel: pickupStep ? 'Điểm đón' : 'Điểm đến',
      ),
      footer: ActionButton(
        label: footerLabel,
        onPressed:
            active == null &&
                (reviewing
                    ? selectedFare == null && !fareFailed
                    : (candidate == null || editing))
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
                  _fittedHeight = null;
                  _fitExact = true;
                  return;
                }
                if (fareFailed) {
                  _reload();
                  return;
                }
                final version = selectionVersion;
                late final Ride ride;
                try {
                  ride = await ref
                      .read(repositoryProvider)
                      .book(
                        from,
                        to,
                        vehicleType: vehicleType,
                        quote: selectedFare,
                      );
                } on AppFailure catch (e) {
                  // FR-28: surge rose since the quote. Show the new prices so
                  // the passenger agrees to them before booking again.
                  if (e.code == 'FARE_CHANGED') {
                    if (mounted) _reload();
                  } else if (mounted) {
                    setState(() => fareFailed = true);
                  }
                  rethrow;
                } catch (_) {
                  if (mounted) setState(() => fareFailed = true);
                  rethrow;
                }
                if (context.mounted && version == selectionVersion) {
                  context.go('/passenger/ride/${ride.id}');
                }
              },
      ),
      panel: reviewing
          ? Column(
              key: _vehiclePanel,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The pickup and destination were just confirmed and are on
                // the map, so the panel goes straight to the vehicles.
                Row(
                  children: [
                    if (active == null)
                      IconButton(
                        tooltip: 'Đổi điểm đến',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => editPoint(1),
                      ),
                    Expanded(
                      child: Text(
                        'Chọn loại xe',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (route != null) ...[
                  _RouteDetails(route),
                  if (repo is ApiBragRepository &&
                      selectedFare != null &&
                      selectedFare.routeId == null)
                    const Text(
                      'Cước tạm tính theo khoảng cách thẳng giữa hai điểm.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  RouteChoices(
                    selected: route,
                    alternatives: alternatives,
                    traffic: traffic,
                    onSelected: _selectRoute,
                  ),
                ],
                if (active == null) ...[
                  const SizedBox(height: 4),
                  Semantics(
                    container: true,
                    label: 'Loại phương tiện',
                    child: Column(
                      children: [
                        for (final type in VehicleType.values)
                          _VehicleOption(
                            type: type,
                            fare: fareList?[type],
                            loading: fareList?[type] == null && !fareFailed,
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
                if (!editing && active == null) ...[
                  const _RideServices(),
                  const SizedBox(height: 16),
                ],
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
                  near: pickupStep ? gps : from,
                  pickup: pickupStep,
                  place: candidate,
                  onFocused: expandSheet,
                  onEditingChanged: (value) => setState(() {
                    selectionVersion++;
                    pinStatus = null;
                    editing = value;
                  }),
                  onSelected: (place) {
                    choose(place);
                    if (sheet.isAttached && sheet.size > .6) {
                      unawaited(
                        sheet.animateTo(
                          pickupStep ? .41 : .51,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        ),
                      );
                    }
                  },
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
                      pickupStep && locating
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
                      style: TextButton.styleFrom(foregroundColor: brandGreen),
                      label: const Text('Dùng vị trí hiện tại'),
                      onPressed: findingMe
                          ? null
                          : () async {
                              final version = ++selectionVersion;
                              setState(() => findingMe = true);
                              try {
                                final place = await _locate();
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
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Gần đây',
                    style: TextStyle(color: muted, fontWeight: FontWeight.w600),
                  ),
                  for (final place in recent)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      minLeadingWidth: 24,
                      leading: const Icon(Icons.history_rounded, color: muted),
                      title: Text(
                        place.shortLabel,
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

/// Ride-hailing and carpool as two tabs; carpool opens its own screens.
class _RideServices extends StatelessWidget {
  const _RideServices();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Row(
      children: [
        Semantics(
          selected: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: brandGreen, width: 2)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_taxi_outlined, size: 20, color: ink),
                SizedBox(width: 8),
                Text(
                  'Đặt xe',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 20),
        const Flexible(
          child: CarpoolShortcut(
            title: 'Đi xe ghép',
            subtitle: 'Đặt chỗ trên chuyến đã lên lịch',
            compact: true,
          ),
        ),
      ],
    ),
  );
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
    final note = switch (type) {
      VehicleType.motorbike => 'Gọn, tiết kiệm',
      VehicleType.car4 => 'Thoải mái, mát mẻ',
      VehicleType.car7 => 'Rộng cho cả nhóm',
    };
    final price = fare == null
        ? loading
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const SizedBox.shrink()
        : Text(
            money(fare!.fare),
            style: const TextStyle(
              color: ink,
              fontWeight: FontWeight.w700,
              fontSize: 16,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          );
    // A plain row; the chosen one is tinted and outlined.
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(
        selected: selected,
        button: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: selected ? brandTint : Colors.white,
            borderRadius: BorderRadius.circular(radiusCard),
            border: Border.all(
              color: selected ? brandGreen : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(radiusCard),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
                child: Row(
                  children: [
                    VehicleArt(type, width: 56),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // The price moves under the name when text is
                          // large, instead of squeezing it.
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Text(
                                type.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 16,
                                ),
                              ),
                              price,
                            ],
                          ),
                          if (fare case final f? when f.surged)
                            Text(
                              'Giá cao điểm ${multiplier(f.surge)}',
                              style: const TextStyle(
                                color: caution,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          else
                            Text(
                              note,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 13,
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
    );
  }
}

class _RouteDetails extends StatelessWidget {
  const _RouteDetails(this.route);

  final GoongRoute route;

  @override
  Widget build(BuildContext context) {
    final minutes = (route.durationSeconds / 60).ceil();
    final meters = route.distanceMeters;
    final metrics = [
      if (minutes > 0)
        _RouteMetric(
          icon: Icons.schedule_rounded,
          label: 'Thời gian',
          value: Text('$minutes phút'),
        ),
      if (meters > 0)
        _RouteMetric(
          icon: Icons.route_outlined,
          label: 'Quãng đường',
          value: Text(meters < 1000 ? '${meters.ceil()} m' : km(meters / 1000)),
        ),
      if (minutes > 0)
        _RouteMetric(
          icon: Icons.flag_outlined,
          label: 'Dự kiến đến',
          value: _RouteArrival(
            duration: Duration(seconds: route.durationSeconds.ceil()),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (metrics.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 2),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth / metrics.length;
                final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
                if (width < 90 * scale) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      for (final metric in metrics) metric.buildRow(context),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, metric) in metrics.indexed) ...[
                      if (index > 0)
                        const SizedBox(
                          height: 38,
                          child: VerticalDivider(width: 1, indent: 3),
                        ),
                      Expanded(
                        child: metric.buildColumn(
                          context,
                          width >= 110 * scale,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        if (route.summary case final summary?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _RouteMetric {
  const _RouteMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final Widget value;

  Widget _heading(bool showIcon) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (showIcon) ...[
        Icon(icon, size: 14, color: muted),
        const SizedBox(width: 4),
      ],
      Flexible(
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, color: muted, height: 1.4),
        ),
      ),
    ],
  );

  Widget _number(BuildContext context) => DefaultTextStyle(
    style: Theme.of(context).textTheme.titleMedium!.copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      height: 1.3,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    textAlign: TextAlign.center,
    child: value,
  );

  Widget buildColumn(BuildContext context, bool showIcon) => MergeSemantics(
    child: Column(spacing: 3, children: [_heading(showIcon), _number(context)]),
  );

  Widget buildRow(BuildContext context) => MergeSemantics(
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [_heading(true), _number(context)],
    ),
  );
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
    return Tooltip(
      message: 'Nếu đi ngay, chưa tính thời gian chờ xe',
      child: Column(
        children: [
          Text(_clockTime(context, arrival)),
          if (!DateUtils.isSameDay(now, arrival))
            Text(
              'Ngày ${arrival.day}/${arrival.month}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

String _clockTime(BuildContext context, DateTime time) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(time),
      alwaysUse24HourFormat: true,
    );

String _formatArrival(BuildContext context, DateTime now, DateTime arrival) {
  final time = _clockTime(context, arrival);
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
  /// While searching, the sheet stays low: the headline and progress show,
  /// the map stays in view, and the details are a drag away.
  static const _searchSheet = .3, _rideSheet = .53;
  final sheet = DraggableScrollableController();
  RideStatus? _sheetStatus;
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
  GoongRoute? _booked;
  ({RideStatus status, String? driver, GoongRoute route, DateTime arrival})?
  _live;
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
    sheet.dispose();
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
    final stale =
        positionAt == null || now.difference(positionAt).inSeconds >= 30;
    final live =
        !stale && _live?.status == ride.status && _live?.driver == ride.driverId
        ? _live
        : null;
    final eta = live == null
        ? null
        : '${math.max(1, (live.arrival.difference(now).inSeconds / 60).ceil())} phút · ${km(live.route.distanceMeters / 1000)}';
    Widget cancel(String label) => ActionButton(
      label: label,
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
    );
    if (_sheetStatus != ride.status) {
      final first = _sheetStatus == null;
      _sheetStatus = ride.status;
      if (!first) {
        // A driver accepted (or the search ended): open the sheet again.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !sheet.isAttached) return;
          unawaited(
            sheet.animateTo(
              searching ? _searchSheet : _rideSheet,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
            ),
          );
        });
      }
    }
    return MapScreen(
      sheetController: sheet,
      sheetSize: searching ? _searchSheet : _rideSheet,
      map: RideMap(
        scene: MapScene(
          simple: true,
          routeId: ride.estimate.routeId,
          approach: live?.route,
          searching: searching,
          collecting:
              ride.status == RideStatus.accepted ||
              ride.status == RideStatus.arrived,
          traveling: ride.status == RideStatus.inProgress,
          eta: eta,
          stale: stale,
        ),
        // The sheet already says how long the trip takes.
        showRouteEstimate: false,
        pickup: ride.pickup,
        vehicleType: ride.estimate.vehicleType,
        destination: ride.destination,
        onRouteLoaded: ride.status.terminal
            ? null
            : (route) => setState(() => _booked = route),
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
          // The sheet is low while searching: cancelling stays in reach.
          : searching && ride.status.canCancel
          ? cancel('Hủy tìm xe')
          : null,
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PassengerRideTimes(
            ride: ride,
            booked: _booked,
            onLive: (route, arrival) {
              if (mounted) {
                setState(
                  () => _live = route == null || arrival == null
                      ? null
                      : (
                          status: ride.status,
                          driver: ride.driverId,
                          route: route,
                          arrival: arrival,
                        ),
                );
              }
            },
          ),
          if (searching) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(borderRadius: BorderRadius.circular(3)),
          ],
          if (connectionError != null) ...[
            const SizedBox(height: 16),
            Notice(
              message: connectionError!,
              icon: Icons.wifi_off_rounded,
              error: true,
              action: TextButton(
                onPressed: refresh,
                child: const Text('Thử lại'),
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
                  ? null
                  : '${now.difference(positionAt).inSeconds < 30 ? 'Vị trí lúc' : 'Vị trí cuối lúc'} ${_formatArrival(context, now, positionAt)}',
            ),
          ],
          if (!searching && ride.status != RideStatus.cancelled) ...[
            const SizedBox(height: 20),
            TripProgress(ride.status),
          ],
          const SizedBox(height: 16),
          if (searching || ride.status.terminal) ...[
            RouteSummary(from: ride.pickup, to: ride.destination),
            const SizedBox(height: 16),
            FareCard(ride.estimate, showDistance: false),
          ] else
            ExpansionTile(
              title: const Text(
                'Chi tiết hành trình',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                money(ride.estimate.fare),
                style: const TextStyle(color: ink, fontWeight: FontWeight.w700),
              ),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 12),
              children: [
                RouteSummary(from: ride.pickup, to: ride.destination),
                const SizedBox(height: 12),
                FareCard(ride.estimate, showDistance: false),
              ],
            ),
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
          if (ride.status.canCancel && !searching) ...[
            const SizedBox(height: 16),
            cancel('Hủy chuyến'),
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: brandTint,
      borderRadius: BorderRadius.circular(radiusCard),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // What the rider looks for at the kerb: the plate, then the car.
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (driver.plate.isNotEmpty)
                    LicensePlate(driver.plate, large: true),
                  const SizedBox(height: 6),
                  Text(
                    driver.vehicle,
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            VehicleArt(driver.vehicleType, width: 76),
          ],
        ),
        const Divider(height: 24, color: Color(0xFFC8E2D8)),
        Row(
          children: [
            const PersonAvatar(size: 36, background: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    driver.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  if (position case final text?)
                    Text(
                      text,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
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
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        side: BorderSide.none,
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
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
  const _PassengerRideTimes({
    required this.ride,
    required this.onLive,
    required this.booked,
  });
  final GoongRoute? booked;
  final void Function(GoongRoute?, DateTime?) onLive;

  final Ride ride;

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
        (oldWidget.booked != widget.booked &&
            ride.status == RideStatus.inProgress) ||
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
    GoongRoute? current;
    try {
      final booked = widget.booked;
      if (ride.status == RideStatus.inProgress &&
          booked != null &&
          booked.points.length > 1 &&
          booked.durationSeconds > 0) {
        final progress = RouteProgress(booked);
        final match = progress.match(from);
        if (match.offset <= 45 && progress.cumulative.last > 0) {
          final fraction = 1 - match.along / progress.cumulative.last;
          current = GoongRoute(
            points: progress.remainingPoints(match.along),
            distanceMeters: booked.distanceMeters * fraction,
            durationSeconds: booked.durationSeconds * fraction,
          );
        }
      }
      final route = current ??= await service.route(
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
      await Future<void>.value();
      if (!mounted || version != _version) return;
      widget.onLive(current, arrival);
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
    // Before the trip starts the passenger cares when they are picked up,
    // so only the pickup time is shown; the drop-off time comes once riding.
    final dropoff = status == RideStatus.inProgress ? arrival : null;
    final pendingRoute = !hasPosition
        ? 'Chờ vị trí tài xế'
        : _loading
        ? 'Đang tính…'
        : 'Chưa có thời gian';
    final searching =
        status == RideStatus.searching || status == RideStatus.dispatching;
    final (headline, note) = switch (status) {
      RideStatus.searching || RideStatus.dispatching => (
        'Đang tìm tài xế',
        'Đang mời tài xế phù hợp ở gần bạn.',
      ),
      RideStatus.accepted when arrival != null => (
        'Tài xế đến trong ${math.max(1, (arrival.difference(now).inSeconds / 60).ceil())} phút',
        'Hãy chuẩn bị ở điểm đón.',
      ),
      RideStatus.accepted => ('Tài xế đang đến', pendingRoute),
      RideStatus.arrived => (
        'Tài xế đã đến',
        'Kiểm tra biển số trước khi lên xe.',
      ),
      RideStatus.inProgress when dropoff != null => (
        'Đến nơi lúc ${_formatArrival(context, now, dropoff)}',
        'Đang trên đường đến điểm trả.',
      ),
      RideStatus.inProgress => ('Đang di chuyển', pendingRoute),
      RideStatus.completed => ('Chuyến đi đã hoàn thành', 'Cảm ơn bạn!'),
      RideStatus.cancelled => (
        'Chuyến đã hủy',
        'Do bạn hủy hoặc chưa có tài xế nhận.',
      ),
    };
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
                    Text(note, style: const TextStyle(color: muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (status == RideStatus.accepted && arrival != null)
          InfoRow('Đến đón dự kiến', _formatArrival(context, now, arrival)),
      ],
    );
  }
}
