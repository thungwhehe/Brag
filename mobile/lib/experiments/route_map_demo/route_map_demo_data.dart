import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Fictional order and approximate Hanoi waypoints for the visual trial.
abstract final class RouteDemoData {
  static const basemapStyle = 'goong_map_dark.json';
  static const tilesKey = String.fromEnvironment('GOONG_MAPTILES_KEY');

  static String get basemapUrl => Uri.https(
    'tiles.goong.io',
    '/assets/$basemapStyle',
    {'api_key': tilesKey},
  ).toString();

  static const order = '#4821';
  static const status = 'On the way';
  static const etaMinutes = 12;
  static const distanceKm = '3.0';
  static const courier = 'Sam, by bike';
  static const startLabel = 'Nhà hát Lớn';
  static const endLabel = 'Văn Miếu';

  static const waypoints = [
    LatLng(21.02420, 105.85764),
    LatLng(21.02357, 105.85721),
    LatLng(21.02172, 105.85597),
    LatLng(21.02018, 105.85495),
    LatLng(21.01918, 105.85355),
    LatLng(21.02015, 105.84983),
    LatLng(21.02100, 105.84632),
    LatLng(21.02200, 105.84355),
    LatLng(21.02307, 105.84257),
    LatLng(21.02500, 105.84175),
    LatLng(21.02625, 105.84135),
    LatLng(21.02703, 105.83964),
    LatLng(21.02755, 105.83680),
    LatLng(21.02820, 105.83608),
  ];

  static final _cumulativeMeters = _measureRoute();

  static List<double> _measureRoute() {
    final lengths = [0.0];
    for (var i = 1; i < waypoints.length; i++) {
      final start = waypoints[i - 1], end = waypoints[i];
      lengths.add(
        lengths.last +
            Geolocator.distanceBetween(
              start.latitude,
              start.longitude,
              end.latitude,
              end.longitude,
            ),
      );
    }
    return lengths;
  }

  /// The last point of the completed path is also the courier's position.
  static List<LatLng> completedPath(double progress) {
    if (progress <= 0) return [waypoints.first];
    if (progress >= 1) return waypoints;

    final meters = _cumulativeMeters.last * progress;
    final endIndex = _cumulativeMeters.indexWhere((length) => length >= meters);
    final startMeters = _cumulativeMeters[endIndex - 1];
    final fraction =
        (meters - startMeters) / (_cumulativeMeters[endIndex] - startMeters);
    final start = waypoints[endIndex - 1], end = waypoints[endIndex];

    return [
      ...waypoints.take(endIndex),
      LatLng(
        start.latitude + (end.latitude - start.latitude) * fraction,
        start.longitude + (end.longitude - start.longitude) * fraction,
      ),
    ];
  }
}
