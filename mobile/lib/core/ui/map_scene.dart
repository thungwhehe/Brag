import '../models.dart';
import '../data/goong_service.dart';

/// State owned by the current screen. Never fetch data on camera movement.
class MapScene {
  const MapScene({
    this.plan,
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
  });
  final GoongRoute? plan, approach;
  final String? routeId, eta;
  final bool collecting, traveling, searching, stale, controls, carpool;
  final List<Place> stops;
  final List<GoongRoute> alternatives;
  final void Function(GoongRoute)? choose;
  final Place? gps;
  final double? accuracy;
  final void Function()? locate, onPan;
}
