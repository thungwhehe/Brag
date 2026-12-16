import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/api_transport.dart';
import '../../core/data/mock_brag_repository.dart' show SessionStore;
import '../../core/data/secure_session_store.dart';
import '../../core/models.dart';

typedef Json = Map<String, dynamic>;

class CarpoolPage<T> {
  const CarpoolPage(this.items, this.page, this.totalPages);
  final List<T> items;
  final int page, totalPages;
  bool get hasNext => page + 1 < totalPages;
}

class CarpoolTrip {
  CarpoolTrip.fromJson(Json j)
    : id = j['id'] as int,
      driver = Map<String, dynamic>.from(j['driver'] as Map),
      origin = placeFromJson(j['origin']),
      destination = placeFromJson(j['destination']),
      departure = DateTime.parse(j['departureTime'] as String).toLocal(),
      seats = j['availableSeats'] as int,
      totalSeats = j['totalSeats'] as int,
      price = j['pricePerSeat'] as int,
      status = j['status'] as String;
  final int id, seats, totalSeats, price;
  final Json driver;
  final Place origin, destination;
  final DateTime departure;
  final String status;
  bool get canBook =>
      status == 'OPEN' && seats > 0 && departure.isAfter(DateTime.now());
  bool get canStart => status == 'OPEN' || status == 'FULL';
}

class CarpoolBooking {
  CarpoolBooking.fromJson(Json j)
    : id = j['id'] as int,
      tripId = j['tripId'] as int,
      passenger = Map<String, dynamic>.from(j['passenger'] as Map),
      pickup = placeFromJson(j['pickup']),
      seats = j['seats'] as int,
      totalPrice = j['totalPrice'] as int,
      status = j['status'] as String,
      tripSummary = j['trip'] == null
          ? null
          : Map<String, dynamic>.from(j['trip'] as Map),
      pickedUpAt = j['pickedUpAt'] == null
          ? null
          : DateTime.parse(j['pickedUpAt'] as String).toLocal();
  final int id, tripId, seats, totalPrice;
  final Json passenger;
  final Place pickup;
  final String status;
  final DateTime? pickedUpAt;
  final Json? tripSummary;
  String get routeLabel => tripSummary == null
      ? 'Chuyến #$tripId'
      : '${(tripSummary!['origin'] as Map)['text']} → ${(tripSummary!['destination'] as Map)['text']}';
}

Place placeFromJson(dynamic value) {
  final j = value as Map;
  return Place(
    j['text'] as String,
    (j['lat'] as num).toDouble(),
    (j['lng'] as num).toDouble(),
  );
}

Json placeJson(Place p) => {'text': p.label.trim(), 'lat': p.lat, 'lng': p.lng};

String carpoolStatus(String status) =>
    const {
      'OPEN': 'Đang nhận khách',
      'FULL': 'Đã đủ chỗ',
      'IN_PROGRESS': 'Đang di chuyển',
      'COMPLETED': 'Hoàn thành',
      'CANCELLED': 'Đã hủy',
      'CONFIRMED': 'Đã xác nhận',
      'PICKED_UP': 'Đã đón',
    }[status] ??
    status;

class CarpoolFailure extends AppFailure {
  const CarpoolFailure(super.message, String code) : super(code: code);
  @override
  String get code => super.code!;
}

abstract class CarpoolRepository {
  Account? get user;
  Stream<int> get changes;
  Future<void> restore();
  Future<void> login(String email, String password);
  Future<void> logout();
  Future<CarpoolPage<CarpoolTrip>> trips({
    int page = 0,
    String from = '',
    String to = '',
    bool mine = false,
  });
  Future<CarpoolPage<CarpoolBooking>> myBookings({int page = 0});
  Future<CarpoolTrip> detail(int id);
  Future<CarpoolTrip> create(
    Place from,
    Place to,
    DateTime departure,
    int seats,
    int price,
  );
  Future<CarpoolBooking> book(int id, int seats, Place pickup);
  Future<List<CarpoolBooking>> passengers(int tripId);
  Future<CarpoolTrip> start(int id);
  Future<CarpoolTrip> complete(int id);
  Future<CarpoolBooking> pickup(int id);
  void dispose();
}

/// REST đúng hợp đồng thư mục 07. Không dùng dữ liệu giả khi server lỗi.
class ApiCarpoolRepository implements CarpoolRepository {
  ApiCarpoolRepository({
    required String baseUrl,
    required this.store,
    Dio? client,
  }) {
    transport = ApiTransport(baseUrl: baseUrl, token: () => _token);
    http = client ?? transport.client;
    if (client != null) {
      http.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            if (_token != null) o.headers['Authorization'] = 'Bearer $_token';
            h.next(o);
          },
        ),
      );
    }
  }
  late final ApiTransport transport;
  late final Dio http;
  final SessionStore store;
  final _events = StreamController<int>.broadcast();
  String? _token;
  Account? _user;
  int _revision = 0;
  @override
  Account? get user => _user;
  @override
  Stream<int> get changes => _events.stream;
  void _notify() {
    if (!_events.isClosed) _events.add(++_revision);
  }

  Future<dynamic> _request(
    String path, {
    String method = 'GET',
    Json? body,
    Json? query,
  }) async {
    try {
      return (await http.request<dynamic>(
        '/api/v1$path',
        data: body,
        queryParameters: query,
        options: Options(method: method),
      )).data;
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map
          ? data['code']?.toString() ?? 'HTTP_ERROR'
          : 'NETWORK_ERROR';
      if ((e.response?.statusCode == 401 && path != '/auth/login') ||
          code == 'ACCOUNT_LOCKED') {
        await logout();
      }
      const messages = {
        'BAD_CREDENTIALS': 'Email hoặc mật khẩu không đúng.',
        'UNAUTHORIZED': 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        'ACCOUNT_LOCKED':
            'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
        'FORBIDDEN': 'Bạn không có quyền thực hiện thao tác này.',
        'DRIVER_NOT_APPROVED': 'Tài khoản tài xế đang chờ duyệt.',
        'TRIP_NOT_OPEN':
            'Chuyến đã đầy hoặc đã bắt đầu. Danh sách sẽ được cập nhật.',
        'TRIP_DEPARTED': 'Chuyến đã đến giờ khởi hành.',
        'NOT_ENOUGH_SEATS': 'Số chỗ còn lại không đủ. Vui lòng chọn lại.',
        'ALREADY_BOOKED': 'Bạn đã đặt chỗ trên chuyến này.',
        'INVALID_STATE_TRANSITION':
            'Trạng thái chuyến đã thay đổi. Vui lòng kiểm tra lại.',
        'NOT_FOUND': 'Không tìm thấy chuyến hoặc đặt chỗ.',
      };
      final details = data is Map ? data['details'] : null;
      final validation = details is List
          ? details
                .whereType<Map>()
                .map((d) => d['message'])
                .whereType<String>()
                .join('\n')
          : '';
      throw CarpoolFailure(
        messages[code] ??
            (validation.isNotEmpty
                ? validation
                : (data is Map ? data['message']?.toString() : null) ??
                      'Không kết nối được máy chủ. Vui lòng thử lại.'),
        code,
      );
    }
  }

  @override
  Future<void> restore() async {
    _token = await store.read();
    if (_token == null) return;
    final j = await _request('/users/me') as Json;
    _user = _account(j);
    _notify();
  }

  Account _account(Json j) => Account(
    id: '${j['id']}',
    name: j['fullName'] as String,
    email: j['email'] as String,
    phone: j['phone'] as String? ?? '',
    role: AppRole.values.byName((j['role'] as String).toLowerCase()),
    approved: (j['driverProfile'] as Map?)?['approved'] == true,
  );

  @override
  Future<void> login(String email, String password) async {
    final j = await _request(
      '/auth/login',
      method: 'POST',
      body: {'email': email.trim(), 'password': password},
    ) as Json;
    _token = j['accessToken'] as String;
    try {
      _user = _account(await _request('/users/me') as Json);
      await store.write(_token);
    } catch (_) {
      _token = null;
      _user = null;
      rethrow;
    }
    _notify();
  }

  @override
  Future<void> logout() async {
    _token = null;
    _user = null;
    await store.write(null);
    _notify();
  }

  @override
  Future<CarpoolPage<CarpoolTrip>> trips({
    int page = 0,
    String from = '',
    String to = '',
    bool mine = false,
  }) async {
    final j = await _request(
      '/carpool/trips${mine ? '/mine' : ''}',
      query: {
        'page': page,
        'size': 20,
        if (!mine && from.trim().isNotEmpty) 'from': from.trim(),
        if (!mine && to.trim().isNotEmpty) 'to': to.trim(),
      },
    ) as Json;
    return CarpoolPage(
      (j['content'] as List)
          .map((v) => CarpoolTrip.fromJson(v as Json))
          .toList(),
      j['page'] as int,
      j['totalPages'] as int,
    );
  }

  @override
  Future<CarpoolPage<CarpoolBooking>> myBookings({int page = 0}) async {
    final j = await _request(
      '/carpool/bookings/mine',
      query: {'page': page, 'size': 20},
    ) as Json;
    return CarpoolPage(
      (j['content'] as List)
          .map((v) => CarpoolBooking.fromJson(v as Json))
          .toList(),
      j['page'] as int,
      j['totalPages'] as int,
    );
  }

  @override
  Future<CarpoolTrip> detail(int id) async =>
      CarpoolTrip.fromJson(await _request('/carpool/trips/$id') as Json);
  @override
  Future<CarpoolTrip> create(
    Place from,
    Place to,
    DateTime departure,
    int seats,
    int price,
  ) async => CarpoolTrip.fromJson(
    await _request(
      '/carpool/trips',
      method: 'POST',
      body: {
        'origin': placeJson(from),
        'destination': placeJson(to),
        'departureTime': departure.toUtc().toIso8601String(),
        'totalSeats': seats,
        'pricePerSeat': price,
      },
    ) as Json,
  );
  @override
  Future<CarpoolBooking> book(int id, int seats, Place pickup) async =>
      CarpoolBooking.fromJson(
        await _request(
          '/carpool/trips/$id/bookings',
          method: 'POST',
          body: {'seats': seats, 'pickup': placeJson(pickup)},
        ) as Json,
      );
  @override
  Future<List<CarpoolBooking>> passengers(int tripId) async =>
      (await _request('/carpool/trips/$tripId/bookings') as List)
          .map((v) => CarpoolBooking.fromJson(v as Json))
          .toList();
  @override
  Future<CarpoolTrip> start(int id) async => CarpoolTrip.fromJson(
    await _request('/carpool/trips/$id/start', method: 'POST') as Json,
  );
  @override
  Future<CarpoolTrip> complete(int id) async => CarpoolTrip.fromJson(
    await _request('/carpool/trips/$id/complete', method: 'POST') as Json,
  );
  @override
  Future<CarpoolBooking> pickup(int id) async => CarpoolBooking.fromJson(
    await _request('/carpool/bookings/$id/pickup', method: 'POST') as Json,
  );
  @override
  void dispose() {
    transport.dispose();
    if (!identical(http, transport.client)) http.close();
    _events.close();
  }
}

final carpoolRepositoryProvider = Provider<CarpoolRepository>((ref) {
  final repo = ApiCarpoolRepository(
    baseUrl: const String.fromEnvironment(
      'BRAG_CARPOOL_API_URL',
      defaultValue: 'http://localhost:8080',
    ),
    store: const SecureSessionStore('brag_carpool_session'),
  );
  ref.onDispose(repo.dispose);
  return repo;
});
final carpoolChangesProvider = StreamProvider<int>(
  (ref) => ref.watch(carpoolRepositoryProvider).changes,
);
