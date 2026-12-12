import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../models.dart';
import 'brag_repository.dart';
import 'mock_brag_repository.dart';
import 'preview_json.dart';

class PreviewRepository implements BragRepository {
  PreviewRepository(this.url, this.store);
  final String url;
  final SessionStore store;
  final _http = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 4),
    ),
  );
  final _changes = StreamController<int>.broadcast();
  String? _token, _lastSnapshot;
  Account? _user;
  List<Account> _accounts = const [];
  List<Ride> _rides = const [];
  Future<void> _pending = Future.value();
  Timer? _poll;
  int _revision = 0;
  bool _polling = false;

  @override
  Account? get currentUser => _user;
  @override
  List<Account> get accounts => _accounts;
  @override
  List<Ride> get rides => _rides;
  @override
  Stream<int> get changes => _changes.stream;
  @override
  Account? account(String id) => accounts.where((a) => a.id == id).firstOrNull;

  void _notify() {
    if (!_changes.isClosed) _changes.add(++_revision);
  }

  void _clear() {
    _token = null;
    _lastSnapshot = null;
    _user = null;
    _accounts = [];
    _rides = [];
    _poll?.cancel();
    _notify();
  }

  Future<Json> _request(String action, [Json args = const {}]) {
    final operation = _pending.then((_) async {
      try {
        final response = await _http.post<Json>(
          url,
          data: {'action': action, ...args},
          options: Options(
            headers: {if (_token != null) 'Authorization': 'Bearer $_token'},
          ),
        );
        final data = response.data!;
        if (data['user'] != null) {
          final snapshot = jsonEncode([
            data['user'],
            data['accounts'],
            data['rides'],
          ]);
          if (snapshot != _lastSnapshot) {
            _user = readAccount(data['user']);
            _accounts = List.unmodifiable(
              (data['accounts'] as List).map((a) => readAccount(a)),
            );
            _rides = List.unmodifiable(
              (data['rides'] as List).map((r) => readRide(r)),
            );
            _lastSnapshot = snapshot;
            _notify();
          }
        }
        if (action == 'login') _token = data['token'];
        if (action == 'logout') _clear();
        return data;
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) {
          _clear();
          await store.write(null);
        }
        final data = e.response?.data;
        throw AppFailure(
          data is Map && data['error'] is String
              ? data['error']
              : 'Không kết nối được máy chủ chạy thử BRAG.',
        );
      }
    });
    _pending = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (_polling || _token == null) return;
      _polling = true;
      try {
        await _request('snapshot');
      } on AppFailure {
        // A transient disconnect will retry on the next poll.
      } finally {
        _polling = false;
      }
    });
  }

  @override
  Future<Account?> restoreSession() async {
    try {
      _token = await store.read();
      if (_token == null) return null;
      await _request('snapshot');
      _startPolling();
      return _user;
    } catch (_) {
      _clear();
      return null;
    }
  }

  @override
  Future<Account> login(String email, String password) async {
    await _request('login', {'email': email, 'password': password});
    await store.write(_token);
    _startPolling();
    return _user!;
  }

  @override
  Future<void> logout() async {
    await _request('logout');
    await store.write(null);
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async => _request('register', {
    'name': name,
    'email': email,
    'phone': phone,
    'password': password,
  });

  Json _points(Place from, Place to, VehicleType vehicleType) => {
    'vehicleType': vehicleType.code,
    'from': placeJson(from),
    'to': placeJson(to),
  };

  @override
  Future<FareEstimate> estimate(
    Place from,
    Place to, {
    RoadChoice? road,
    VehicleType vehicleType = VehicleType.car4,
  }) async => readFare(
    await _request('estimate', {
      ..._points(from, to, vehicleType),
      if (road != null) ...{'routeId': road.id, 'roadKm': road.km},
    }),
  );

  @override
  Future<Ride> book(
    Place from,
    Place to, {
    FareEstimate? quote,
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    final data = await _request('book', {
      ..._points(from, to, vehicleType),
      if (quote != null) 'quote': fareJson(quote),
    });
    return rides.firstWhere((ride) => ride.id == data['rideId']);
  }

  @override
  Future<void> cancel(String rideId) async =>
      _request('cancel', {'id': rideId});
  @override
  Future<void> setOnline(bool online) async =>
      _request('online', {'online': online});
  @override
  Future<void> respond(String rideId, bool accept) async =>
      _request('respond', {'id': rideId, 'accept': accept});
  @override
  Future<void> advance(String rideId) async =>
      _request('advance', {'id': rideId});
  @override
  Future<void> refreshRide(String rideId) async => _request('snapshot');
  @override
  Future<void> updateLocation(Place position, {String? rideId}) async =>
      _request('position', {'place': placeJson(position), 'id': rideId});
  @override
  Future<void> stopSharingLocation({String? rideId}) async =>
      _request('stopPosition', {'id': rideId});

  @override
  Future<void> createDriver({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String plate,
    required String vehicle,
  }) async => _request('createDriver', {
    'name': name,
    'email': email,
    'phone': phone,
    'password': password,
    'plate': plate,
    'vehicle': vehicle,
  });

  @override
  Future<void> approve(String accountId) async =>
      _request('approve', {'id': accountId});
  @override
  Future<void> setActive(String accountId, bool active) async =>
      _request('active', {'id': accountId, 'active': active});

  @override
  void dispose() {
    _poll?.cancel();
    _http.close(force: true);
    _changes.close();
  }
}
