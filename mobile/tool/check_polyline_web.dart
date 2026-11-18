// Compile to JS and run with Node to catch VM/web integer differences.
import 'package:bragapp/core/data/goong_service.dart';

void main() {
  final points = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
  final expected = [(38.5, -120.2), (40.7, -120.95), (43.252, -126.453)];
  for (var i = 0; i < expected.length; i++) {
    if ((points[i].lat - expected[i].$1).abs() > 0.000001 ||
        (points[i].lng - expected[i].$2).abs() > 0.000001) {
      throw StateError('Polyline negative delta regression at point $i');
    }
  }
  final route = routeGeometry({
    'overview_polyline': {'points': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
  });
  if (route.length != 3) throw StateError('Invalid route');
  // Console output is intentional for this standalone JS regression check.
  // ignore: avoid_print
  print('Web polyline regression: PASS');
}
