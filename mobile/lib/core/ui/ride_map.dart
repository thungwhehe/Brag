import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../app/providers.dart';
import '../data/goong_service.dart';
import '../models.dart';
import 'theme.dart';
import 'goong_ride_map.dart';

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

class RideMap extends ConsumerStatefulWidget {
  const RideMap({
    super.key,
    this.pickup = Place.pickup,
    this.destination = Place.destination,
    this.driver,
    this.passenger,
    this.onTap,
    this.vehicleType = VehicleType.car4,
    this.showRoute = true,
    this.showRouteEstimate = true,
    this.onRouteLoaded,
    this.showPickup = true,
    this.showDestination = true,
  });
  final Place pickup, destination;
  final VehicleType vehicleType;
  final Place? driver, passenger;
  final bool showRoute, showRouteEstimate, showPickup, showDestination;
  final ValueChanged<GoongRoute>? onRouteLoaded;
  final void Function(Place)? onTap;
  @override
  ConsumerState<RideMap> createState() => _RideMapState();
}

class _RideMapState extends ConsumerState<RideMap> {
  @override
  Widget build(BuildContext context) {
    if (!ref.watch(mapTilesProvider)) {
      return Semantics(
        label: 'Bản đồ điểm đón, điểm đến và vị trí tài xế',
        child: const ColoredBox(
          color: Color(0xFFE8F0EE),
          child: Center(
            child: Icon(Icons.map_outlined, size: 64, color: brandGreen),
          ),
        ),
      );
    }
    return GoongRideMap(
      pickup: widget.pickup,
      destination: widget.destination,
      driver: widget.driver,
      passenger: widget.passenger,
      onTap: widget.onTap,
      vehicleType: widget.vehicleType,
      showRoute: widget.showRoute,
      showRouteEstimate: widget.showRouteEstimate,
      onRouteLoaded: widget.onRouteLoaded,
      showPickup: widget.showPickup,
      showDestination: widget.showDestination,
    );
  }
}
