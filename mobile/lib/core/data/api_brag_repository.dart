import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../models.dart';
import 'api_transport.dart';
import 'brag_repository.dart';
import 'dispatch_connection.dart';
import 'mock_brag_repository.dart' show SessionStore;
import 'preview_json.dart' show Json;

/// [BragRepository] backed by the Spring backend (docs/contracts).
///
/// STOMP delivers offers and ride updates, with REST for recovery and GPS;
/// the screens keep working off [rides] and [accounts] exactly as with the
/// mock. Gaps in the backend, handled here:
/// - Legacy rides may not have a vehicle type.
/// - Passenger location is not sent anywhere: sharing stays on the device.
class ApiBragRepository
    implements BragRepository, NotificationSource, RideHistorySource {
  ApiBragRepository({
    required String baseUrl,
    required this.store,
    Dio? client,
    DispatchConnection? connection,
    this.pollInterval = const Duration(seconds: 2),
    DateTime Function()? now,
  }) : now = now ?? DateTime.now,
       _connection =
           connection ?? (pollInterval == null ? null : DispatchConnection()) {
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

  final DispatchConnection? _connection;
  final _notices = StreamController<String>.broadcast();
  Stream<String> get notices => _notices.stream;
  int _unreadCount = 0;
  @override
  int get unreadCount => _unreadCount;

  /// Loaded pages of `GET /notifications`, newest first, plus pushed ones.
  final _notifications = <AppNotification>[];
  int _notificationPage = -1, _notificationPages = 0;
  @override
  List<AppNotification> get notifications => List.unmodifiable(_notifications);
  @override
  bool get hasMoreNotifications => _notificationPage + 1 < _notificationPages;
  static const notificationPageSize = 20, historyPageSize = 20;

  /// Null disables background work in tests unless a connection is injected.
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
  Timer? _poll, _expiry;
  Future<void>? _syncing;
  int _session = 0, _offerVersion = 0;
  bool _connected = false;
  bool get realtimeConnected => _connected;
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
    final session = _session;
    try {
      final response = await http.request<dynamic>(
        '/api/v1$path',
        data: body,
        queryParameters: query,
        options: Options(method: method),
      );
      // Signed out or in as someone else meanwhile: drop the answer.
      if (session != _session) {
        throw const AppFailure('Phiên đăng nhập đã thay đổi.');
      }
      return response.statusCode == 204 ? null : response.data;
    } on DioException catch (e) {
      if (session != _session) {
        throw const AppFailure('Phiên đăng nhập đã thay đổi.');
      }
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
      'FARE_CHANGED':
          'Giá cước vừa tăng vì đang nhiều người đặt xe. '
          'Hãy xem giá mới rồi đặt lại.',
    };
    final known = messages[code];
    if (known != null) return AppFailure(known, code: code);
    final details = data is Map ? data['details'] : null;
    if (details is List && details.isNotEmpty) {
      return AppFailure(
        details
            .whereType<Map>()
            .map((d) => d['message']?.toString() ?? '')
            .where((m) => m.isNotEmpty)
            .join('\n'),
        code: code,
      );
    }
    final message = data is Map ? data['message']?.toString() : null;
    return AppFailure(
      message == null || message.isEmpty
          ? 'Máy chủ gặp lỗi ($status). Vui lòng thử lại.'
          : message,
      code: code,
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

  static RideStatus? _status(Object? status) => switch (status) {
    'SEARCHING' => RideStatus.searching,
    'DISPATCHING' => RideStatus.dispatching,
    'ACCEPTED' => RideStatus.accepted,
    'ARRIVED' => RideStatus.arrived,
    'IN_PROGRESS' => RideStatus.inProgress,
    'COMPLETED' => RideStatus.completed,
    'CANCELLED' => RideStatus.cancelled,
    _ => null,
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
        surge: (json['surgeMultiplier'] as num?)?.toDouble() ?? 1,
      ),
      createdAt: _time(json['createdAt']) ?? now(),
      status:
          _status(json['status']) ??
          (throw const FormatException('Unknown ride status')),
      driverPosition: old?.driverPosition,
      driverPositionAt: old?.driverPositionAt,
      passengerPosition: old?.passengerPosition,
      passengerPositionAt: old?.passengerPositionAt,
    );
  }

  Ride _store(Json json) {
    // A POST response or an earlier poll can arrive after a newer STOMP frame.
    final old = _rides['${json['id']}'];
    final next = _status(json['status']);
    if (old != null &&
        next != null &&
        (old.status.terminal || old.status.index > next.index)) {
      return old;
    }
    final ride = _readRide(json);
    if (ride.id == _offerRideId && ride.status != RideStatus.dispatching) {
      _dropOffer();
    }
    _rides[ride.id] = ride;
    return ride;
  }

  /// `GET /drivers/me/offers/current`. The passenger's id is not sent, so the
  /// offer stands in a placeholder account until the ride is accepted.
  void _storeOffer(Json offer) {
    final user = _user!;
    final rideId = '${offer['rideId']}', offerId = '${offer['offerId']}';
    final old = _rides[rideId];
    if (old != null && old.status != RideStatus.dispatching) return;
    // Keep the deadline of an offer already shown: polls must not move it.
    final expiresAt = offerId == _offerId && old?.expiresAt != null
        ? old!.expiresAt!
        : _offerDeadline(offer);
    if (!expiresAt.isAfter(now())) return;
    final pickup = _place(offer['pickup'], 'Điểm đón');
    final destination = _place(offer['dropoff'], 'Điểm đến');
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
    if (_offerRideId != null && _offerRideId != rideId) {
      _dropOffer();
    }
    _offerId = offerId;
    _offerRideId = rideId;
    _rides[rideId] = Ride(
      id: rideId,
      passengerId: passengerId,
      pickup: pickup,
      destination: destination,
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
    _offerVersion++;
    _expiry?.cancel();
    _expiry = Timer(expiresAt.difference(now()), () {
      _dropOffer();
      _emitIfChanged();
    });
  }

  /// The server's `expiresAt`, unless this device's clock disagrees with it.
  /// `ttlSeconds` is the time left when the server answered, so `now + ttl`
  /// is the deadline on the local clock. If the two differ by more than the
  /// skew allowance, a wrong phone clock would hide or stretch the offer:
  /// count down locally instead.
  DateTime _offerDeadline(Json offer) {
    final server = _time(offer['expiresAt']);
    final ttl = offer['ttlSeconds'];
    if (ttl is! num) return server ?? now();
    final local = now().add(Duration(milliseconds: (ttl * 1000).round()));
    if (server == null || server.difference(local).abs() > clockSkewAllowance) {
      return local;
    }
    return server;
  }

  static const clockSkewAllowance = Duration(seconds: 3);

  void _dropOffer() {
    _expiry?.cancel();
    _offerVersion++;
    final id = _offerRideId;
    if (id == null) return;
    _accounts.remove('offer-passenger-$id');
    if (_rides[id]?.status == RideStatus.dispatching) {
      _rides.remove(id);
    }
    _offerRideId = _offerId = null;
  }

  // ----------------------------------------------------------- realtime

  void _handleMessage(String type, Json payload) {
    final user = _user;
    if (user == null) return;
    try {
      switch (type) {
        case 'RIDE_OFFER':
          if (user.role != AppRole.driver ||
              payload['rideId'] is! int ||
              payload['offerId'] is! int ||
              _time(payload['expiresAt']) == null) {
            return;
          }
          _storeOffer(payload);
        case 'OFFER_CLOSED':
          if ('${payload['offerId']}' != _offerId ||
              '${payload['rideId']}' != _offerRideId) {
            return;
          }
          _dropOffer();
        case 'RIDE_STATUS_CHANGED':
          final data = payload['ride'];
          if (data is! Json ||
              data['id'] is! int ||
              data['id'] != payload['rideId'] ||
              data['status'] != payload['status'] ||
              _status(data['status']) == null) {
            return;
          }
          final party =
              data[user.role == AppRole.driver ? 'driver' : 'passenger'];
          if (user.role == AppRole.admin ||
              party is! Json ||
              '${party['id']}' != user.id) {
            return;
          }
          final ride = _store(data);
          if (!ride.status.terminal) {
            _trackedRideId = ride.id;
            if (user.role == AppRole.passenger &&
                ride.status == RideStatus.accepted) {
              unawaited(_refreshPosition(ride.id));
            }
          } else if (ride.id == _trackedRideId) {
            _trackedRideId = null;
          }
        case 'NOTIFICATION_CREATED':
          final title = payload['title'], body = payload['body'];
          if (title is! String || body is! String) return;
          _notices.add('$title\n$body');
          if (payload['id'] is int) {
            _addNotification(_readNotification(payload));
          }
          // The reconnect snapshot may already include this notification.
          unawaited(_syncUnread());
          if (payload['type'] == 'DRIVER_APPROVED' ||
              payload['type'] == 'ACCOUNT_LOCKED') {
            unawaited(_quietSync());
          }
        case 'ERROR':
          final message = payload['message'];
          if (message is String && message.isNotEmpty) _notices.add(message);
          unawaited(_quietSync());
        default:
          return;
      }
      _emitIfChanged();
    } on TypeError {
      // A malformed nested DTO must not break the WebSocket listener.
      unawaited(_quietSync());
    }
  }

  Future<void> _syncUnread() async {
    try {
      final json = await _request('/notifications/unread-count');
      if (json is! Json || json['count'] is! int) return;
      _unreadCount = json['count'] as int;
      _emitIfChanged();
    } on AppFailure {
      // Notification unavailability must not delay ride/offer delivery.
    }
  }

  Future<void> _refreshPosition(String rideId) async {
    try {
      await _syncDriverLocation(rideId);
      _emitIfChanged();
    } on AppFailure {
      // The ride may have ended while the GPS request was in flight.
    }
  }

  // ------------------------------------------------------- notifications

  static AppNotification _readNotification(Json json) => AppNotification(
    id: '${json['id']}',
    type: json['type'] as String? ?? '',
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    refType: json['refType'] as String?,
    refId: json['refId'] == null ? null : '${json['refId']}',
    read: json['read'] == true,
    createdAt: _time(json['createdAt']) ?? DateTime.now(),
  );

  /// Pushed or reloaded: replace an entry with the same id, else keep the
  /// list ordered newest first.
  void _addNotification(AppNotification n) {
    final i = _notifications.indexWhere((x) => x.id == n.id);
    if (i >= 0) {
      _notifications[i] = n;
      return;
    }
    final at = _notifications.indexWhere(
      (x) => x.createdAt.isBefore(n.createdAt),
    );
    _notifications.insert(at < 0 ? _notifications.length : at, n);
  }

  // ------------------------------------------------------------- history

  /// `GET /rides/history` (FR-03). The rides are not kept in [rides], which
  /// holds the rides this session follows.
  @override
  Future<RideHistoryPage> rideHistory({int page = 0}) async {
    _require(AppRole.passenger);
    final json = await _request(
      '/rides/history',
      query: {'page': page, 'size': historyPageSize},
    ) as Json;
    final rides = (json['content'] as List).cast<Json>().map(_readRide);
    final pages = (json['totalPages'] as num?)?.toInt() ?? 0;
    return (rides: rides.toList(), hasMore: page + 1 < pages);
  }

  @override
  Future<void> loadNotifications({bool more = false}) async {
    _require();
    final page = more ? _notificationPage + 1 : 0;
    final json = await _request(
      '/notifications',
      query: {'page': page, 'size': notificationPageSize},
    ) as Json;
    final content = (json['content'] as List).cast<Json>().map(
      _readNotification,
    );
    if (!more) _notifications.clear();
    content.forEach(_addNotification);
    _notificationPage = page;
    _notificationPages = (json['totalPages'] as num?)?.toInt() ?? 0;
    if (!more) await _syncUnread();
    _emitIfChanged();
  }

  @override
  Future<void> markNotificationRead(String id) async {
    _require();
    final json =
        await _request('/notifications/$id/read', method: 'PATCH') as Json;
    final i = _notifications.indexWhere((n) => n.id == id);
    final wasUnread = i >= 0 && !_notifications[i].read;
    _addNotification(_readNotification(json));
    if (wasUnread && _unreadCount > 0) _unreadCount--;
    _emitIfChanged();
  }

  @override
  Future<void> markAllNotificationsRead() async {
    _require();
    await _request('/notifications/read-all', method: 'POST');
    for (var i = 0; i < _notifications.length; i++) {
      _notifications[i] = _notifications[i].asRead();
    }
    _unreadCount = 0;
    _emitIfChanged();
  }

  // ----------------------------------------------------------- polling

  void _startPolling({bool connected = false}) {
    _connected = connected;
    _poll?.cancel();
    final interval = pollInterval;
    if (interval == null) return;
    // GPS remains REST in V1/V2. With STOMP, reconcile every 15s and
    // fetch only GPS between snapshots. Admin lists have no live channel.
    final live = connected && _user?.role != AppRole.admin;
    _poll = Timer.periodic(live ? const Duration(seconds: 5) : interval, (
      timer,
    ) {
      if (_syncing != null) return;
      if (!live && timer.tick % 5 == 0 && _user?.role != AppRole.admin) {
        // No push while disconnected: keep the bell roughly current.
        unawaited(_syncUnread());
      }
      if (!live || timer.tick % 3 == 0) {
        unawaited(_quietSync());
      } else if (_user?.role == AppRole.passenger && _trackedRideId != null) {
        unawaited(_refreshPosition(_trackedRideId!));
      }
    });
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
  Future<void> sync() {
    final user = _user;
    if (user == null) return Future.value();
    final running = _syncing;
    if (running != null) return running;
    // whenComplete always runs in a later microtask, so `_syncing` is set
    // before it is cleared even if `_sync` fails without suspending.
    late final Future<void> future;
    future = _sync(user.role).whenComplete(() {
      // Signing out clears `_syncing`; a new session owns a new future.
      if (!identical(_syncing, future)) return;
      _syncing = null;
      _emitIfChanged();
    });
    return _syncing = future;
  }

  Future<void> _sync(AppRole role) => switch (role) {
    AppRole.passenger => _syncPassenger(),
    AppRole.driver => _syncDriver(),
    AppRole.admin => _syncAdmin(),
  };

  Future<void> _syncPassenger() async {
    final previous = _trackedRideId;
    final current = await _request('/rides/current') as Json?;
    if (previous != _trackedRideId) return;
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
    final latest = _rides[rideId];
    final updated = _time(json!['updatedAt']) ?? now();
    if (latest == null ||
        latest.status.terminal ||
        latest.driverPositionAt?.isAfter(updated) == true) {
      return;
    }
    _rides[rideId] = latest.copyWith(
      driverPosition: Place('Vị trí tài xế', lat.toDouble(), lng.toDouble()),
      driverPositionAt: updated,
    );
  }

  Future<void> _syncDriver() async {
    final previous = _trackedRideId;
    final json = await _request('/users/me') as Json;
    final me = _me(json);
    _user = _accounts[me.id] = me;
    final currentId = (json['driverProfile'] as Json?)?['currentRideId'];
    if (previous != _trackedRideId) return;
    _trackedRideId = currentId == null ? null : '$currentId';
    for (final id in {previous, _trackedRideId}.whereType<String>()) {
      _store(await _request('/rides/$id') as Json);
    }
    final version = _offerVersion;
    final offer = await _request('/drivers/me/offers/current') as Json?;
    if (version != _offerVersion) return;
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
      '${user?.id}:${user?.online}:${user?.approved}:${user?.active}:$_unreadCount',
      for (final n in _notifications) '${n.id}:${n.read}',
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
    _endSession();
    final session = _session;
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
    if (session != _session) {
      throw const AppFailure(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
      );
    }
    _startPolling();
    _connection?.connect(
      baseUrl: transport.client.options.baseUrl,
      token: token,
      role: me.role,
      onMessage: (type, payload) {
        if (session == _session) _handleMessage(type, payload);
      },
      onStatus: (connected) {
        if (session == _session && connected != _connected) {
          _startPolling(connected: connected);
          _emit();
        }
      },
      resync: () async {
        // A poll that started before SUBSCRIBE may have missed a change.
        await _syncing;
        if (session != _session) return;
        await Future.wait([sync(), _syncUnread()]);
      },
    );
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

  void _endSession() {
    _session++;
    _connection?.disconnect();
    _connected = false;
    _unreadCount = 0;
    _notifications.clear();
    _notificationPage = -1;
    _notificationPages = 0;
    _syncing = null;
    _expiry?.cancel();
    _poll?.cancel();
    _token = _user = null;
    _trackedRideId = _offerId = _offerRideId = _signature = null;
    _accounts.clear();
    _rides.clear();
    _vehicleTypes.clear();
    _places.clear();
  }

  @override
  Future<void> logout() async {
    final hadUser = _user != null || _token != null;
    _endSession();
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
      surge: (json['surgeMultiplier'] as num?)?.toDouble() ?? 1,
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
    // Dispatch can publish before POST /rides returns the new id. Keep
    // the newer status while restoring the passenger's local choices.
    final booked = _readRide(json);
    final ride =
        _rides[id]?.copyWith(
          pickup: from,
          destination: to,
          estimate: booked.estimate,
        ) ??
        booked;
    _rides[id] = ride;
    _trackedRideId = ride.status.terminal ? null : id;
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
    // UC-08: 409 DRIVER_NOT_APPROVED / USER_HAS_ACTIVE_RIDE become messages.
    await _request(
      '/drivers/me/availability',
      method: 'PATCH',
      body: {'online': online},
    );
    await sync();
  }

  @override
  Future<void> respond(String rideId, bool accept) async {
    _require(AppRole.driver);
    if (accept) {
      final ride = _store(
        await _request('/rides/$rideId/accept', method: 'POST') as Json,
      );
      _trackedRideId = ride.status.terminal ? null : ride.id;
    } else {
      final offerId = _offerId;
      await _request('/rides/$rideId/reject', method: 'POST');
      if (_offerId == offerId && _offerRideId == rideId) _dropOffer();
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
    _endSession();
    _notices.close();
    transport.dispose();
    _events.close();
  }
}
