import '../models.dart';
import '../data/goong_service.dart';
import 'traffic_controller.dart';

/// State owned by the current screen. Never fetch data on camera movement.
class MapScene {
  const MapScene({
    this.plan,
    this.traffic,
    this.alternatives = const [],
    this.choose,
    this.routeId,
    this.approach,
    this.collecting = false,
    this.traveling = false,
    this.searching = false,
    this.stops = const [],
    this.gps,
    this.accuracy,
    this.locate,
    this.onPan,
    this.eta,
    this.stale = false,
    this.controls = true,
    this.carpool = false,
    this.simple = false,
  });
  final GoongRoute? plan, approach;

  /// Optional controller owned by a screen sharing flow with its route picker.
  final TrafficController? traffic;
  final String? routeId, eta;
  final bool collecting, traveling, searching, stale, controls, carpool;

  /// The passenger's map: the street style only, with no style picker and no
  /// traffic layer, which passengers do not need to book or follow a ride.
  final bool simple;
  final List<Place> stops;
  final List<GoongRoute> alternatives;
  final void Function(GoongRoute)? choose;
  final Place? gps;
  final double? accuracy;
  final void Function()? locate, onPan;
}
