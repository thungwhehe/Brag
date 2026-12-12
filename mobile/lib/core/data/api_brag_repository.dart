import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../models.dart';
import 'api_transport.dart';
import 'brag_repository.dart';
import 'mock_brag_repository.dart' show SessionStore;
import 'preview_json.dart' show Json;

/// [BragRepository] backed by the Spring backend (docs/contracts).
///
/// Ride and offer updates are polled every [pollInterval] while signed in;
/// the screens keep working off [rides] and [accounts] exactly as with the
/// mock. Gaps in the backend, handled here:
/// - Legacy rides may not have a vehicle type.
/// - `PATCH /drivers/me/availability` is not implemented yet (404).
/// - Passenger location is not sent anywhere: sharing stays on the device.
class ApiBragRepository implements BragRepository {
  ApiBragRepository({
    required String baseUrl,
    required this.store,
    Dio? client,
    this.pollInterval = const Duration(seconds: 2),
    DateTime Function()? now,
  }) : now = now ?? DateTime.now {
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

  /// Null turns polling off (tests call [sync] instead).
  final Duration? pollInterval;
  final DateTime Function() now;

  final _events = StreamController<int>.broadcast();
  final _accounts = <String, Account>{};
  final _rides = <String, Ride>{};

  /// What the passenger chose for their own rides; fallback for legacy responses.
  final _vehicleTypes = <String, VehicleType>{};
  final _places = <String, (Place, Place)>{};

  String? _token, _trackedRideId, _offerId, _offerRideId, _signature;
  Account? _user;
  Timer? _poll;
  bool _syncing = false;
  int _revision = 0;

  @override
  Stream<int> get changes => _events.stream;
  @override
  Account? get currentUser => _user;
  @override
  List<Account> get accounts => List.unmodifiable(_accounts.values);
  @override
  List<Ride> get rides => List.unmodifiable(
    _rides.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );
  @override
  Account? account(String id) => _accounts[id];

  void _emit() {
    if (!_events.isClosed) _events.add(++_revision);
  }

  // ---------------------------------------------------------------- HTTP

  Future<dynamic> _request(
    String path, {
    String method = 'GET',
    Json? body,
    Json? query,
  }) async {
    final token = _token;
    try {
      final response = await http.request<dynamic>(
        '/api/v1$path',
        data: body,
        queryParameters: query,
        options: Options(method: method),
      );
      // Signed out or in as someone else meanwhile: drop the answer.
      if (token != _token) {
        throw const AppFailure('Phiên đăng nhập đã thay đổi.');
      }
      return response.statusCode == 204 ? null : response.data;
    } on DioException catch (e) {
      throw await _failure(e, path);
    }
  }

  Future<AppFailure> _failure(DioException e, String path) async {
    final data = e.response?.data;
    final status = e.response?.statusCode;
    if (e.response == null) {
      return const AppFailure(
        'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.',
      );
    }
    final code = data is Map ? data['code']?.toString() : null;
    if ((status == 401 && path != '/auth/login') || code == 'ACCOUNT_LOCKED') {
      await logout();
    }
    const messages = {
      'BAD_CREDENTIALS': 'Email hoặc mật khẩu không đúng.',
      'UNAUTHORIZED': 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
      'ACCOUNT_LOCKED': 'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
      'FORBIDDEN': 'Bạn không có quyền thực hiện thao tác này.',
      'EMAIL_ALREADY_EXISTS': 'Email đã được sử dụng.',
      'PLATE_ALREADY_EXISTS': 'Biển số xe đã được sử dụng.',
      'DRIVER_NOT_APPROVED':
          'Tài khoản cần được quản trị viên duyệt trước khi nhận cuốc.',
      'ACTIVE_RIDE_EXISTS': 'Bạn đã có một chuyến đang hoạt động.',
      'USER_HAS_ACTIVE_RIDE':
          'Hãy hoàn thành chuyến hiện tại trước khi tắt sẵn sàng.',
      'OFFER_NOT_ACTIVE': 'Lời mời đã hết hạn hoặc không còn khả dụng.',
      'INVALID_STATE_TRANSITION':
          'Trạng thái chuyến đã thay đổi. Vui lòng kiểm tra lại.',
      'RATE_LIMITED': 'Bạn thao tác quá nhanh. Vui lòng thử lại sau.',
    };
    final known = messages[code];
    if (known != null) return AppFailure(known);
    final details = data is Map ? data['details'] : null;
    if (details is List && details.isNotEmpty) {
      return AppFailure(
        details
            .whereType<Map>()
            .map((d) => d['message']?.toString() ?? '')
            .where((m) => m.isNotEmpty)
            .join('\n'),
      );
    }
    final message = data is Map ? data['message']?.toString() : null;
    return AppFailure(
      message == null || message.isEmpty
          ? 'Máy chủ gặp lỗi ($status). Vui lòng thử lại.'
          : message,
    );
  }

  // ------------------------------------------------------------- mapping

  static VehicleType _vehicle(Object? code) => VehicleType.values.firstWhere(
    (t) => t.code == code,
    orElse: () => VehicleType.car4,
  );

  static AppRole _role(Object? role) => switch (role) {
    'DRIVER' => AppRole.driver,
    'ADMIN' => AppRole.admin,
    _ => AppRole.passenger,
  };

  static RideStatus _status(Object? status) => switch (status) {
    'SEARCHING' => RideStatus.searching,
    'DISPATCHING' => RideStatus.dispatching,
    'ACCEPTED' => RideStatus.accepted,
    'ARRIVED' => RideStatus.arrived,
    'IN_PROGRESS' => RideStatus.inProgress,
    'COMPLETED' => RideStatus.completed,
    _ => RideStatus.cancelled,
  };

  static DateTime? _time(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

  static Place _place(Object? json, String fallback) {
    final p = json as Json;
    final address = p['address'] as String?;
    return Place(
      address == null || address.isEmpty ? fallback : address,
      (p['lat'] as num).toDouble(),
      (p['lng'] as num).toDouble(),
      address: address,
    );
  }

  static Json _point(Place place) {
    final label = place.meetingLabel;
    return {
      'lat': place.lat,
      'lng': place.lng,
      'address': label.length > 255 ? label.substring(0, 255) : label,
    };
  }

  /// `GET /users/me`, with `driverProfile` for drivers.
  static Account _me(Json json) {
    final profile = json['driverProfile'] as Json?;
    return Account(
      id: '${json['id']}',
      name: json['fullName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      role: _role(json['role']),
      active: json['active'] as bool? ?? true,
      approved: profile?['approved'] as bool? ?? false,
      online: profile?['online'] as bool? ?? false,
      plate: profile?['vehiclePlate'] as String? ?? '',
      vehicle: profile == null
          ? VehicleType.car4.label
          : _vehicle(profile['vehicleType']).label,
    );
  }

  static Account _driverProfile(Json p) => Account(
    id: '${p['userId']}',
    name: p['fullName'] as String? ?? '',
    email: p['email'] as String? ?? '',
    phone: p['phone'] as String? ?? '',
    role: AppRole.driver,
    active: p['active'] as bool? ?? true,
    approved: p['approved'] as bool? ?? false,
    online: p['online'] as bool? ?? false,
    plate: p['vehiclePlate'] as String? ?? '',
    vehicle: _vehicle(p['vehicleType']).label,
  );

  /// Ride payloads only carry part of a person: keep what is already known.
  void _remember(Account a) {
    if (a.id == _user?.id) return;
    final old = _accounts[a.id];
    _accounts[a.id] = old == null
        ? a
        : Account(
            id: a.id,
            name: a.name.isEmpty ? old.name : a.name,
            email: a.email.isEmpty ? old.email : a.email,
            phone: a.phone.isEmpty ? old.phone : a.phone,
            role: a.role,
            active: old.active,
            approved: old.approved || a.approved,
            online: old.online,
            plate: a.plate.isEmpty ? old.plate : a.plate,
            vehicle: a.plate.isEmpty ? old.vehicle : a.vehicle,
          );
  }

  /// `RideResponse` and `AdminRideResponse` share this shape.
  Ride _readRide(Json json) {
    final id = '${json['id']}';
    final passenger = json['passenger'] as Json;
    _remember(
      Account(
        id: '${passenger['id']}',
        name: passenger['fullName'] as String? ?? '',
        email: '',
        phone: passenger['phone'] as String? ?? '',
        role: AppRole.passenger,
      ),
    );
    final driver = json['driver'] as Json?;
    VehicleType? type = json['vehicleType'] == null
        ? _vehicleTypes[id]
        : _vehicle(json['vehicleType']);
    if (driver != null) {
      final driverType = _vehicle(driver['vehicleType']);
      type ??= driverType;
      _remember(
        Account(
          id: '${driver['id']}',
          name: driver['fullName'] as String? ?? '',
          email: '',
          phone: driver['phone'] as String? ?? '',
          role: AppRole.driver,
          approved: true,
          plate: driver['vehiclePlate'] as String? ?? '',
          vehicle: driverType.label,
        ),
      );
    }
    final places = _places[id];
    final old = _rides[id];
    return Ride(
      id: id,
      passengerId: '${passenger['id']}',
      driverId: driver == null ? null : '${driver['id']}',
      pickup: places?.$1 ?? _place(json['pickup'], 'Điểm đón'),
      destination: places?.$2 ?? _place(json['dropoff'], 'Điểm đến'),
      estimate: FareEstimate(
        (json['distanceKm'] as num?)?.toDouble() ?? 0,
        (json['fare'] as num?)?.toInt() ?? 0,
        vehicleType: type ?? VehicleType.car4,
        routeId: json['routeId'] as String?,
      ),
      createdAt: _time(json['createdAt']) ?? now(),
      status: _status(json['status']),
      driverPosition: old?.driverPosition,
      driverPositionAt: old?.driverPositionAt,
      passengerPosition: old?.passengerPosition,
      passengerPositionAt: old?.passengerPositionAt,
    );
  }

  Ride _store(Json json) {
    final ride = _readRide(json);
    _rides[ride.id] = ride;
    if (ride.id == _offerRideId && ride.status != RideStatus.dispatching) {
      _offerRideId = _offerId = null;
    }
    return ride;
  }

  /// `GET /drivers/me/offers/current`. The passenger's id is not sent, so the
  /// offer stands in a placeholder account until the ride is accepted.
  void _storeOffer(Json offer) {
    final user = _user!;
    final rideId = '${offer['rideId']}', offerId = '${offer['offerId']}';
    final passengerId = 'offer-passenger-$rideId';
    _remember(
      Account(
        id: passengerId,
        name: (offer['passenger'] as Json?)?['fullName'] as String? ?? '',
        email: '',
        phone: '',
        role: AppRole.passenger,
      ),
    );
    // Count down from this device's clock: a fresh deadline on every poll
    // would restart the timer, and the server clock may differ.
    final old = _rides[rideId];
    final expiresAt = offerId == _offerId && old?.expiresAt != null
        ? old!.expiresAt!
        : now().add(Duration(seconds: (offer['ttlSeconds'] as num).toInt()));
    if (_offerRideId != null && _offerRideId != rideId) {
      _dropOffer();
    }
    _offerId = offerId;
    _offerRideId = rideId;
    _rides[rideId] = Ride(
      id: rideId,
      passengerId: passengerId,
      pickup: _place(offer['pickup'], 'Điểm đón'),
      destination: _place(offer['dropoff'], 'Điểm đến'),
      estimate: FareEstimate(
        (offer['tripDistanceKm'] as num?)?.toDouble() ?? 0,
        (offer['fare'] as num?)?.toInt() ?? 0,
        vehicleType: user.vehicleType,
      ),
      createdAt: _time(offer['offeredAt']) ?? now(),
      status: RideStatus.dispatching,
      offeredTo: user.id,
      expiresAt: expiresAt,
    );
  }

  void _dropOffer() {
    final id = _offerRideId;
    if (id != null && _rides[id]?.status == RideStatus.dispatching) {
      _rides.remove(id);
    }
    _offerRideId = _offerId = null;
  }

  // ----------------------------------------------------------- polling

  void _startPolling() {
    _poll?.cancel();
    final interval = pollInterval;
    if (interval == null) return;
    _poll = Timer.periodic(interval, (_) => unawaited(_quietSync()));
  }

  Future<void> _quietSync() async {
    try {
      await sync();
    } catch (_) {
      // The next poll retries; screens show their own connection errors.
    }
  }

  /// Pulls what the signed-in user can see and notifies on change.
  @visibleForTesting
  Future<void> sync() async {
    final token = _token, user = _user;
    if (token == null || user == null || _syncing) return;
    _syncing = true;
    try {
      switch (user.role) {
        case AppRole.passenger:
          await _syncPassenger();
        case AppRole.driver:
          await _syncDriver();
        case AppRole.admin:
          await _syncAdmin();
      }
    } finally {
      _syncing = false;
    }
    if (token == _token) _emitIfChanged();
  }

  Future<void> _syncPassenger() async {
    final current = await _request('/rides/current') as Json?;
    final previous = _trackedRideId;
    if (current != null) {
      _trackedRideId = _store(current).id;
    } else {
      _trackedRideId = null;
    }
    // The ride just ended: fetch it once more to show how it ended.
    if (previous != null && previous != _trackedRideId) {
      _store(await _request('/rides/$previous') as Json);
    }
    final id = _trackedRideId;
    if (id != null) await _syncDriverLocation(id);
  }

  Future<void> _syncDriverLocation(String rideId) async {
    final ride = _rides[rideId];
    if (ride == null ||
        ride.driverId == null ||
        ride.status.terminal ||
        ride.status == RideStatus.dispatching) {
      return;
    }
    final json = await _request('/rides/$rideId/driver-location') as Json?;
    final lat = json?['lat'] as num?, lng = json?['lng'] as num?;
    if (lat == null || lng == null) return;
    _rides[rideId] = ride.copyWith(
      driverPosition: Place('Vị trí tài xế', lat.toDouble(), lng.toDouble()),
      driverPositionAt: _time(json!['updatedAt']) ?? now(),
    );
  }

  Future<void> _syncDriver() async {
    final json = await _request('/users/me') as Json;
    final me = _me(json);
    _user = _accounts[me.id] = me;
    final currentId = (json['driverProfile'] as Json?)?['currentRideId'];
    final previous = _trackedRideId;
    _trackedRideId = currentId == null ? null : '$currentId';
    for (final id in {previous, _trackedRideId}.whereType<String>()) {
      _store(await _request('/rides/$id') as Json);
    }
    final offer = await _request('/drivers/me/offers/current') as Json?;
    if (offer == null) {
      _dropOffer();
    } else {
      _storeOffer(offer);
    }
  }

  Future<void> _syncAdmin() async {
    final drivers =
        await _request('/admin/drivers', query: {'size': 100}) as Json;
    for (final d in (drivers['content'] as List).cast<Json>()) {
      final account = _driverProfile(d);
      _accounts[account.id] = account;
    }
    final rides = await _request('/admin/rides', query: {'size': 50}) as Json;
    for (final r in (rides['content'] as List).cast<Json>()) {
      _store(r);
    }
  }

  void _emitIfChanged() {
    final user = _user;
    final signature = [
      '${user?.id}:${user?.online}:${user?.approved}:${user?.active}',
      for (final a in _accounts.values)
        '${a.id}:${a.name}:${a.active}:${a.approved}:${a.online}',
      for (final r in _rides.values)
        '${r.id}:${r.status.name}:${r.driverId}:${r.offeredTo}:'
            '${r.expiresAt}:${r.driverPositionAt}:${r.passengerPositionAt}',
    ].join('|');
    if (signature == _signature) return;
    _signature = signature;
    _emit();
  }

  // ------------------------------------------------------------- session

  Future<Account> _signIn(String token) async {
    _token = token;
    final me = _me(await _request('/users/me') as Json);
    if (!me.active) {
      throw const AppFailure(
        'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
      );
    }
    _user = me;
    _accounts[me.id] = me;
    await _quietSync();
    _startPolling();
    _emit();
    return me;
  }

  @override
  Future<Account?> restoreSession() async {
    String? token;
    try {
      token = await store.read();
    } catch (_) {
      token = null;
    }
    if (token == null) return null;
    try {
      return await _signIn(token);
    } catch (_) {
      _token = _user = null;
      return null;
    }
  }

  @override
  Future<Account> login(String email, String password) async {
    final json = await _request(
      '/auth/login',
      method: 'POST',
      body: {'email': email.trim(), 'password': password},
    ) as Json;
    final token = json['accessToken'] as String;
    try {
      await store.write(token);
    } catch (_) {
      // Signed in for this run only.
    }
    return _signIn(token);
  }

  @override
  Future<void> logout() async {
    _poll?.cancel();
    _poll = null;
    final hadUser = _user != null || _token != null;
    _token = _user = null;
    _trackedRideId = _offerId = _offerRideId = _signature = null;
    _accounts.clear();
    _rides.clear();
    _vehicleTypes.clear();
    _places.clear();
    try {
      await store.write(null);
    } catch (_) {
      // Nothing stored.
    }
    if (hadUser) _emit();
  }

  Account _require([AppRole? role]) {
    final user = _user;
    if (user == null) {
      throw const AppFailure(
        'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
      );
    }
    if (role != null && user.role != role) {
      throw const AppFailure('Bạn không có quyền thực hiện thao tác này.');
    }
    return user;
  }

  // ----------------------------------------------------------- passenger

  @override
  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    await _request(
      '/auth/register',
      method: 'POST',
      body: {
        'email': email.trim(),
        'password': password,
        'fullName': name.trim(),
        'phone': phone.trim(),
      },
    );
  }

  @override
  Future<FareEstimate> estimate(
    Place from,
    Place to, {
    RoadChoice? road,
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    _require(AppRole.passenger);
    final json = await _request(
      '/rides/estimate',
      method: 'POST',
      body: {
        'pickup': _point(from),
        'dropoff': _point(to),
        'vehicleType': vehicleType.code,
        if (road != null) 'routeId': road.id,
      },
    ) as Json;
    return FareEstimate(
      (json['distanceKm'] as num).toDouble(),
      (json['estimatedFare'] as num).toInt(),
      vehicleType: _vehicle(json['vehicleType']),
      routeId: json['routeId'] as String?,
    );
  }

  @override
  Future<Ride> book(
    Place from,
    Place to, {
    FareEstimate? quote,
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    _require(AppRole.passenger);
    final json = await _request(
      '/rides',
      method: 'POST',
      body: {
        'pickup': _point(from),
        'dropoff': _point(to),
        'vehicleType': vehicleType.code,
        if (quote != null) 'expectedFare': quote.fare,
        if (quote?.routeId != null) 'routeId': quote!.routeId,
      },
    ) as Json;
    final id = '${json['id']}';
    _vehicleTypes[id] = vehicleType;
    _places[id] = (from, to);
    final ride = _store(json);
    _trackedRideId = id;
    _emitIfChanged();
    return ride;
  }

  @override
  Future<void> cancel(String rideId) async {
    _require(AppRole.passenger);
    _store(
      await _request(
        '/rides/$rideId/cancel',
        method: 'POST',
        body: {'reason': 'CHANGED_MIND'},
      ) as Json,
    );
    _emitIfChanged();
  }

  @override
  Future<void> refreshRide(String rideId) async {
    final user = _require();
    _store(await _request('/rides/$rideId') as Json);
    if (user.role == AppRole.passenger) await _syncDriverLocation(rideId);
    _emitIfChanged();
  }

  // -------------------------------------------------------------- driver

  @override
  Future<void> setOnline(bool online) async {
    _require(AppRole.driver);
    try {
      await _request(
        '/drivers/me/availability',
        method: 'PATCH',
        body: {'online': online},
      );
    } on AppFailure catch (e) {
      if (e.message == 'Không tìm thấy đường dẫn') {
        throw const AppFailure(
          'Máy chủ chưa hỗ trợ bật/tắt nhận chuyến. '
          'Tài khoản tài xế mẫu luôn ở trạng thái sẵn sàng.',
        );
      }
      rethrow;
    }
    await sync();
  }

  @override
  Future<void> respond(String rideId, bool accept) async {
    _require(AppRole.driver);
    if (accept) {
      final ride = _store(
        await _request('/rides/$rideId/accept', method: 'POST') as Json,
      );
      _trackedRideId = ride.id;
      _offerRideId = _offerId = null;
    } else {
      await _request('/rides/$rideId/reject', method: 'POST');
      _dropOffer();
    }
    _emitIfChanged();
  }

  @override
  Future<void> advance(String rideId) async {
    _require(AppRole.driver);
    final action = switch (_rides[rideId]?.status) {
      RideStatus.accepted => 'arrive',
      RideStatus.arrived => 'start',
      RideStatus.inProgress => 'complete',
      _ => throw const AppFailure('Không thể chuyển trạng thái chuyến này.'),
    };
    _store(await _request('/rides/$rideId/$action', method: 'POST') as Json);
    _emitIfChanged();
  }

  @override
  Future<void> updateLocation(Place position, {String? rideId}) async {
    final user = _require();
    if (!position.lat.isFinite ||
        !position.lng.isFinite ||
        position.lat.abs() > 90 ||
        position.lng.abs() > 180) {
      throw const AppFailure('Tọa độ GPS không hợp lệ.');
    }
    final driver = user.role == AppRole.driver;
    if (driver) {
      await _request(
        '/drivers/me/location',
        method: 'PUT',
        body: {'lat': position.lat, 'lng': position.lng},
      );
    }
    final ride = _rides.values
        .where(
          (r) =>
              !r.status.terminal &&
              (rideId == null || r.id == rideId) &&
              (driver ? r.driverId == user.id : r.passengerId == user.id),
        )
        .firstOrNull;
    if (ride == null) return;
    _rides[ride.id] = driver
        ? ride.copyWith(
            driverPosition: Place('Tài xế', position.lat, position.lng),
            driverPositionAt: now(),
          )
        : ride.copyWith(
            passengerPosition: Place('Hành khách', position.lat, position.lng),
            passengerPositionAt: now(),
          );
    _emitIfChanged();
  }

  @override
  Future<void> stopSharingLocation({String? rideId}) async {
    final user = _require(AppRole.passenger);
    final ride = _rides.values
        .where(
          (r) =>
              r.passengerId == user.id &&
              !r.status.terminal &&
              (rideId == null || r.id == rideId),
        )
        .firstOrNull;
    if (ride == null) return;
    _rides[ride.id] = ride.copyWith(clearPassengerPosition: true);
    _emitIfChanged();
  }

  // --------------------------------------------------------------- admin

  @override
  Future<void> createDriver({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String plate,
    required String vehicle,
  }) async {
    _require(AppRole.admin);
    final json = await _request(
      '/admin/drivers',
      method: 'POST',
      body: {
        'email': email.trim(),
        'password': password,
        'fullName': name.trim(),
        'phone': phone.trim(),
        'vehiclePlate': plate.trim(),
        'vehicleType': VehicleType.values
            .firstWhere(
              (t) => t.label == vehicle,
              orElse: () => VehicleType.car4,
            )
            .code,
      },
    ) as Json;
    final account = _driverProfile(json);
    _accounts[account.id] = account;
    _emitIfChanged();
  }

  @override
  Future<void> approve(String accountId) async {
    _require(AppRole.admin);
    final json = await _request(
      '/admin/drivers/$accountId/approval',
      method: 'PATCH',
      body: {'approved': true},
    ) as Json;
    final account = _driverProfile(json);
    _accounts[account.id] = account;
    _emitIfChanged();
  }

  @override
  Future<void> setActive(String accountId, bool active) async {
    _require(AppRole.admin);
    await _request(
      '/admin/users/$accountId/status',
      method: 'PATCH',
      body: {'active': active},
    );
    final old = _accounts[accountId];
    if (old != null) {
      _accounts[accountId] = old.copyWith(
        active: active,
        online: active ? old.online : false,
      );
    }
    _emitIfChanged();
  }

  @override
  void dispose() {
    _poll?.cancel();
    transport.dispose();
    _events.close();
  }
}
