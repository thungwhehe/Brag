import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../app/providers.dart';
import '../data/goong_service.dart';
import '../models.dart';
import 'theme.dart';
import 'goong_ride_map.dart';
import 'map_scene.dart';
export 'map_scene.dart';

Future<Position> currentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const AppFailure('Dịch vụ vị trí đang tắt. Hãy bật GPS rồi thử lại.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.deniedForever) {
    throw const AppFailure(
      'Quyền vị trí đã bị từ chối. Hãy bật lại trong cài đặt ứng dụng.',
    );
  }
  if (permission == LocationPermission.denied) {
    throw const AppFailure(
      'Chưa được cấp quyền vị trí. Bạn vẫn có thể chọn điểm trên bản đồ.',
    );
  }
  return Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 15),
    ),
  );
}

Future<Place> currentPlace() async {
  final p = await currentPosition();
  return Place('Vị trí hiện tại', p.latitude, p.longitude);
}

// Keep the selected style between the booking, tracking and carpool screens.
class _MapStyle extends Notifier<GoongMapStyle> {
  @override
  GoongMapStyle build() => GoongMapStyle.forTime(DateTime.now());
  void choose(GoongMapStyle style) => state = style;
}

final _styleProvider = NotifierProvider<_MapStyle, GoongMapStyle>(
  _MapStyle.new,
);

class RideMap extends ConsumerWidget {
  const RideMap({
    super.key,
    this.pickup = Place.pickup,
    this.destination = Place.destination,
    this.scene = const MapScene(),
    this.driver,
    this.passenger,
    this.showDriverFocus = false,
    this.onTap,
    this.vehicleType = VehicleType.car4,
    this.showRoute = true,
    this.showRouteEstimate = true,
    this.onRouteLoaded,
    this.showPickup = true,
    this.showDestination = true,
    this.onCenterPicked,
    this.focus,
    this.centerPinLabel,
  });
  final MapScene scene;
  final Place pickup, destination;

  /// See [GoongRideMap.onCenterPicked].
  final ValueChanged<Place>? onCenterPicked;
  final Place? focus;
  final String? centerPinLabel;
  final VehicleType vehicleType;
  final Place? driver, passenger;
  final bool showDriverFocus;
  final bool showRoute, showRouteEstimate, showPickup, showDestination;
  final ValueChanged<GoongRoute>? onRouteLoaded;
  final void Function(Place)? onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(mapTilesProvider)) {
      return Semantics(
        label: 'Bản đồ điểm đón, điểm đến và vị trí tài xế',
        child: const ColoredBox(
          color: Color(0xFFEFF3F2),
          child: Align(
            alignment: Alignment(0, -.45),
            child: Icon(Icons.map_outlined, size: 64, color: brandGreen),
          ),
        ),
      );
    }
    return GoongRideMap(
      mapStyle: scene.simple
          ? GoongMapStyle.streets
          : ref.watch(_styleProvider),
      onStyleChanged: scene.simple
          ? null
          : ref.read(_styleProvider.notifier).choose,
      scene: scene,
      pickup: pickup,
      destination: destination,
      driver: driver,
      passenger: passenger,
      showDriverFocus: showDriverFocus,
      onTap: onTap,
      vehicleType: vehicleType,
      showRoute: showRoute,
      showRouteEstimate: showRouteEstimate,
      onRouteLoaded: onRouteLoaded,
      showPickup: showPickup,
      showDestination: showDestination,
      onCenterPicked: onCenterPicked,
      focus: focus,
      centerPinLabel: centerPinLabel,
    );
  }
}
