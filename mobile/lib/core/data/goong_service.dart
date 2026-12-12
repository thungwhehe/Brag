import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../models.dart';

class GoongSuggestion {
  const GoongSuggestion(
    this.id,
    this.description, {
    this.name,
    this.address,
    this.distance,
    this.hasChildren = false,
    this.token,
  });
  final String id, description;
  final String? name, address, token;
  final double? distance;
  final bool hasChildren;
}

class GoongTurn {
  const GoongTurn(this.start, this.instruction, this.maneuver);
  final Place start;
  final String instruction, maneuver;
}

class GoongRoute {
  GoongRoute({
    required List<Place> points,
    required this.distanceMeters,
    required this.durationSeconds,
    this.turns = const [],
    this.summary,
    this.id,
    this.legSeconds = const [],
  }) : points = List.unmodifiable(points);
  final List<Place> points;
  final List<GoongTurn> turns;
  final double distanceMeters, durationSeconds;
  final String? summary, id;
  final List<int> legSeconds;

  factory GoongRoute.fromJson(Map<String, dynamic> data) {
    final legs = data['legs'] as List? ?? [];
    double total(String name) {
      double sum = 0;
      for (final leg in legs) {
        final value = leg[name]?['value'];
        if (value is! num) return 0;
        if (!value.isFinite || value < 0) {
          throw const AppFailure('Thông tin lộ trình Goong không hợp lệ.');
        }
        sum += value.toDouble();
      }
      return sum;
    }

    final distance = total('distance'), duration = total('duration');
    if (!distance.isFinite ||
        distance < 0 ||
        !duration.isFinite ||
        duration < 0) {
      throw const AppFailure('Thông tin lộ trình Goong không hợp lệ.');
    }
    final turns = <GoongTurn>[];
    for (final leg in legs) {
      for (final step in leg['steps'] as List? ?? const []) {
        final start = step['start_location'];
        final instruction = step['html_instructions'];
        if (start?['lat'] is! num ||
            start?['lng'] is! num ||
            instruction is! String ||
            instruction.trim().isEmpty) {
          continue;
        }
        final text = _routeText(instruction);
        if (text.isEmpty) continue;
        turns.add(
          GoongTurn(
            Place('', start['lat'].toDouble(), start['lng'].toDouble()),
            text,
            step['maneuver'] as String? ?? '',
          ),
        );
      }
    }
    final summary = data['summary'];
    final text = summary is String ? _routeText(summary) : '';
    final encoded = data['overview_polyline']?['points'] as String?;
    return GoongRoute(
      id: encoded == null || encoded.isEmpty
          ? null
          : sha256.convert(utf8.encode(encoded)).toString(),
      legSeconds: [
        for (final leg in legs)
          ((leg['duration']?['value'] as num?) ?? 0).ceil(),
      ],
      summary: text.isEmpty ? null : text,
      turns: List.unmodifiable(turns),
      points: routeGeometry(data),
      distanceMeters: distance,
      durationSeconds: duration,
    );
  }

  static String _routeText(String value) =>
      value.replaceAll(RegExp('<[^>]*>'), '').replaceAll('&amp;', '&').trim();
}

class GoongService {
  GoongService({
    Dio? dio,
    this.apiKey = const String.fromEnvironment('GOONG_API_KEY'),
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 15),
             ),
           );
  final Dio _dio;
  final String apiKey;
  bool get configured => apiKey.trim().isNotEmpty;

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, dynamic> params,
  ) async {
    if (!configured) throw const AppFailure('Chưa cấu hình Goong API Key.');
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://rsapi.goong.io/$path',
        queryParameters: {...params, 'api_key': apiKey},
      );
      final data = response.data;
      if (data == null) throw const FormatException();
      final status = data['status'];
      if (status != null && status != 'OK' && status != 'ZERO_RESULTS') {
        throw const AppFailure(
          'Goong không xử lý được yêu cầu. Kiểm tra key và hạn mức API.',
        );
      }
      return data;
    } on DioException {
      // Do not surface Dio's request URL: it includes the API key.
      throw const AppFailure(
        'Không kết nối được Goong. Kiểm tra mạng, key và hạn mức API.',
      );
    }
  }

  Future<List<GoongSuggestion>> autocomplete(
    String input, {
    Place? near,
    String? token,
    double? radius,
  }) async {
    if (input.trim().length < 3) return [];
    return _predictions(
      await _get('v2/place/autocomplete', {
        'input': input.trim(),
        'limit': 5,
        if (near != null) 'location': '${near.lat},${near.lng}',
        if (near != null && radius != null) 'radius': radius,
        'sessiontoken': ?token,
      }),
      token,
    );
  }

  Future<List<GoongSuggestion>> children(GoongSuggestion parent) async =>
      _predictions(
        await _get('v2/place/children', {'parent_id': parent.id}),
        parent.token,
      );

  List<GoongSuggestion> _predictions(
    Map<String, dynamic> data,
    String? token,
  ) => [
    for (final p in data['predictions'] as List? ?? [])
      if (p['place_id'] is String && p['description'] is String)
        GoongSuggestion(
          p['place_id'],
          p['description'],
          token: token,
          distance: (p['distance_meters'] as num?)?.toDouble(),
          hasChildren: p['has_children'] == true,
          name: p['structured_formatting']?['main_text'] as String?,
          address: p['structured_formatting']?['secondary_text'] as String?,
        ),
  ];

  Future<Place> detail(GoongSuggestion suggestion) async {
    final data = await _get('v2/place/detail', {
      'place_id': suggestion.id,
      if (suggestion.token != null) 'sessiontoken': suggestion.token,
    });
    final location = data['result']['geometry']['location'];
    return Place(
      suggestion.description,
      (location['lat'] as num).toDouble(),
      (location['lng'] as num).toDouble(),
      name: suggestion.name ?? data['result']['name'] as String?,
      address:
          data['result']['formatted_address'] as String? ?? suggestion.address,
    );
  }

  Future<Place> describePin(Place pin) async {
    final data = await _get('Geocode', {'latlng': '${pin.lat},${pin.lng}'});
    for (final result in (data['results'] as List? ?? const [])) {
      final address = result['formatted_address'];
      if (address is! String || address.trim().isEmpty) continue;
      return Place(
        'Gần $address',
        pin.lat,
        pin.lng,
        name: 'Vị trí đã ghim',
        address: 'Gần $address',
      );
    }
    return pin;
  }

  Future<List<Place>> directions(Place from, Place to) async =>
      (await route(from, to)).points;

  Future<GoongRoute> route(
    Place from,
    Place to, {
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    if (from.lat == to.lat && from.lng == to.lng) {
      return GoongRoute(points: [], distanceMeters: 0, durationSeconds: 0);
    }
    return (await _routes(from, [to], vehicleType, false)).first;
  }

  Future<List<GoongRoute>> alternatives(
    Place from,
    Place to,
    VehicleType type,
  ) => _routes(from, [to], type, true);

  Future<GoongRoute> bookedRoute(
    Place from,
    Place to,
    VehicleType type,
    String id,
  ) async {
    final options = await alternatives(from, to, type);
    return options.where((r) => r.id == id).firstOrNull ?? options.first;
  }

  Future<GoongRoute> itinerary(List<Place> points) async {
    final routes = await _routes(
      points.first,
      points.skip(1).toList(),
      VehicleType.car4,
      false,
    );
    if (routes.first.legSeconds.length != points.length - 1 ||
        routes.first.durationSeconds <= 0 ||
        routes.first.distanceMeters <= 0) {
      throw const AppFailure('Chưa có dữ liệu cho tất cả điểm đón.');
    }
    return routes.first;
  }

  Future<List<GoongRoute>> _routes(
    Place from,
    List<Place> stops,
    VehicleType type,
    bool multiple,
  ) async {
    final data = await _get('Direction', {
      'origin': '${from.lat},${from.lng}',
      'destination': stops.map((p) => '${p.lat},${p.lng}').join(';'),
      'vehicle': type == VehicleType.motorbike ? 'bike' : 'car',
      'alternatives': multiple.toString(),
    });
    final routes = data['routes'] as List? ?? [];
    if (routes.isEmpty) {
      throw const AppFailure('Không tìm thấy tuyến đường cho các điểm này.');
    }
    return [
      for (final r in routes) GoongRoute.fromJson(r as Map<String, dynamic>),
    ];
  }

  Future<List<List<double>>> matrix(List<Place> points) async {
    final coords = points.map((p) => '${p.lat},${p.lng}').join('|');
    final data = await _get('DistanceMatrix', {
      'origins': coords,
      'destinations': coords,
      'vehicle': 'car',
    });
    final rows = data['rows'] as List? ?? [];
    final result = [
      for (final row in rows)
        [
          for (final cell in row['elements'] as List? ?? [])
            if (cell['status'] == 'OK' && cell['duration']?['value'] is num)
              (cell['duration']['value'] as num).toDouble()
            else
              double.infinity,
        ],
    ];
    if (result.length != points.length ||
        result.any((row) => row.length != points.length)) {
      throw const AppFailure('Thiếu thời gian di chuyển giữa các điểm.');
    }
    return result;
  }

  void dispose() => _dio.close(force: true);
}

List<Place> decodePolyline(String encoded) {
  var index = 0, lat = 0, lng = 0;
  int component() {
    var value = 0, shift = 0;
    while (true) {
      if (index >= encoded.length || shift > 30) {
        throw const FormatException('Invalid route geometry');
      }
      final byte = encoded.codeUnitAt(index++) - 63;
      if (byte < 0 || byte > 63) {
        throw const FormatException('Invalid route geometry');
      }
      value |= (byte & 31) << shift;
      if (byte < 32) break;
      shift += 5;
    }
    // Dart web bitwise complement produces an unsigned 32-bit value.
    // Arithmetic zigzag decoding preserves negative deltas on VM and JS.
    final magnitude = value ~/ 2;
    return value.isOdd ? -magnitude - 1 : magnitude;
  }

  final result = <Place>[];
  while (index < encoded.length) {
    lat += component();
    lng += component();
    result.add(Place('', lat / 1e5, lng / 1e5));
  }
  return result;
}

/// Prefer complete step geometry; overview polylines may be simplified.
/// Never connect an incomplete set of steps across a missing section.
List<Place> routeGeometry(Map<String, dynamic> route) {
  final steps = (route['legs'] as List? ?? [])
      .expand((leg) => leg['steps'] as List? ?? [])
      .toList();
  final detailed = <Place>[];
  var complete = steps.isNotEmpty;
  for (final step in steps) {
    final encoded = step['polyline']?['points'];
    if (encoded is! String || encoded.isEmpty) {
      complete = false;
      break;
    }
    final section = decodePolyline(encoded);
    if (section.isEmpty ||
        (detailed.isNotEmpty &&
            ((section.first.lat - detailed.last.lat).abs() > 0.00002 ||
                (section.first.lng - detailed.last.lng).abs() > 0.00002))) {
      complete = false;
      break;
    }
    for (final point in section) {
      if (detailed.isEmpty ||
          detailed.last.lat != point.lat ||
          detailed.last.lng != point.lng) {
        detailed.add(point);
      }
    }
  }
  final points = complete && detailed.length > 1
      ? detailed
      : decodePolyline(route['overview_polyline']['points'] as String);
  if (points.length < 2 ||
      points.any(
        (p) =>
            !p.lat.isFinite ||
            !p.lng.isFinite ||
            p.lat.abs() > 90 ||
            p.lng.abs() > 180,
      )) {
    throw const AppFailure(
      'Goong trả về hình học tuyến đường không hợp lệ. Hãy chọn lại hai điểm.',
    );
  }
  return points;
}
