import 'dart:async';
import 'dart:math';

import '../models.dart';
import 'brag_repository.dart';

abstract class SessionStore {
  Future<String?> read();
  Future<void> write(String? id);
}

class MemorySessionStore implements SessionStore {
  String? id;
  @override
  Future<String?> read() async => id;
  @override
  Future<void> write(String? value) async {
    id = value;
  }
}

/// In-process backend simulator. Never used to assert real authorization/race safety.
class MockBragRepository
    implements BragRepository, NotificationSource, RideHistorySource {
  MockBragRepository({
    SessionStore? store,
    DateTime Function()? clock,
    this.delay = const Duration(milliseconds: 350),
    this.seedDriverOffer = true,
    this.simulateLocation = true,
  }) : store = store ?? MemorySessionStore(),
       now = clock ?? DateTime.now {
    _accounts.addAll(const [
      Account(
        id: 'p1',
        name: 'Trần Thu Hà',
        email: 'ha@brag.demo',
        phone: '0901234567',
        role: AppRole.passenger,
      ),
      Account(
        id: 'd1',
        name: 'Nguyễn Minh Tuấn',
        email: 'tuan@brag.demo',
        phone: '0912345678',
        role: AppRole.driver,
        approved: true,
        online: true,
        plate: '30A-123.45',
      ),
      Account(
        id: 'd2',
        name: 'Lê Hoàng Nam',
        email: 'nam@brag.demo',
        phone: '0923456789',
        role: AppRole.driver,
        plate: '30A-678.90',
      ),
      Account(
        id: 'd3',
        name: 'Phạm Đức Long',
        email: 'long@brag.demo',
        phone: '0934567890',
        role: AppRole.driver,
        active: false,
        approved: true,
        plate: '30A-246.80',
      ),
      Account(
        id: 'a1',
        name: 'Sơn · Quản trị viên',
        email: 'admin@brag.demo',
        phone: '0945678901',
        role: AppRole.admin,
      ),
      Account(
        id: 'd4',
        name: 'Vũ Minh Khoa',
        email: 'khoa@brag.demo',
        phone: '0956789012',
        role: AppRole.driver,
        approved: true,
        online: true,
        plate: '29A1-567.89',
        vehicle: 'Xe máy',
      ),
      Account(
        id: 'd5',
        name: 'Đặng Hoàng Phúc',
        email: 'phuc@brag.demo',
        phone: '0967890123',
        role: AppRole.driver,
        approved: true,
        online: true,
        plate: '30A-456.78',
        vehicle: 'Ô tô 7 chỗ',
      ),
    ]);
    for (final a in _accounts) {
      _passwords[a.id] = 'Brag@123';
    }
    _rides.add(
      Ride(
        id: 'BRG-001',
        passengerId: 'p1',
        driverId: 'd1',
        pickup: Place.pickup,
        destination: Place.destination,
        estimate: const FareEstimate(1.5, 22000),
        createdAt: DateTime(2026, 10, 24, 9, 30),
        status: RideStatus.completed,
      ),
    );
    _rides.add(
      Ride(
        id: 'BRG-002',
        passengerId: 'p1',
        pickup: Place.pickup,
        destination: Place.destination,
        estimate: const FareEstimate(1.5, 22000),
        createdAt: DateTime(2026, 10, 24, 9, 10),
        status: RideStatus.cancelled,
      ),
    );
  }
  final SessionStore store;
  final DateTime Function() now;
  final Duration delay;
  final bool seedDriverOffer, simulateLocation;
  final _accounts = <Account>[];
  final _rides = <Ride>[];
  final _passwords = <String, String>{};
  final _attempts = <String, Set<String>>{};
  final _timers = <String, Timer>{};
  final _events = StreamController<int>.broadcast();
  String? _userId;
  int _revision = 0;
  bool _demoOfferCreated = false;
  @override
  Stream<int> get changes => _events.stream;
  @override
  List<Account> get accounts => List.unmodifiable(_accounts);
  @override
  List<Ride> get rides => List.unmodifiable(_rides.reversed);
  @override
  Account? get currentUser => _userId == null ? null : account(_userId!);
  @override
  Account? account(String id) => _accounts.where((a) => a.id == id).firstOrNull;
  // ------------------------------------------------------- notifications

  /// Newest last; the backend's texts so the demo reads like the real app.
  final _inbox = <AppNotification>[];
  final _inboxOwner = <String, String>{};
  int _notificationId = 0;

  List<AppNotification> get _mine {
    final id = _userId;
    return [
      for (final n in _inbox.reversed)
        if (_inboxOwner[n.id] == id) n,
    ];
  }

  @override
  List<AppNotification> get notifications => List.unmodifiable(_mine);
  @override
  int get unreadCount => _mine.where((n) => !n.read).length;
  @override
  bool get hasMoreNotifications => false;

  @override
  Future<void> loadNotifications({bool more = false}) async {
    _require();
    await _wait();
  }

  static const historyPageSize = 20;

  @override
  Future<RideHistoryPage> rideHistory({int page = 0}) async {
    final user = _require(AppRole.passenger);
    await _wait();
    final mine =
        _rides
            .where((r) => r.passengerId == user.id)
            .map((r) => _ride(r.id))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final start = page * historyPageSize;
    return (
      rides: mine.skip(start).take(historyPageSize).toList(),
      hasMore: start + historyPageSize < mine.length,
    );
  }

  @override
  Future<void> markNotificationRead(String id) async {
    final user = _require();
    final i = _inbox.indexWhere((n) => n.id == id);
    if (i < 0 || _inboxOwner[id] != user.id) {
      throw const AppFailure('Không tìm thấy thông báo.');
    }
    _inbox[i] = _inbox[i].asRead();
    _emit();
  }

  @override
  Future<void> markAllNotificationsRead() async {
    final user = _require();
    for (var i = 0; i < _inbox.length; i++) {
      if (_inboxOwner[_inbox[i].id] == user.id) _inbox[i] = _inbox[i].asRead();
    }
    _emit();
  }

  void _notify(
    String? userId,
    String type,
    String title,
    String body, {
    String? rideId,
  }) {
    if (userId == null) return;
    final n = AppNotification(
      id: 'n${++_notificationId}',
      type: type,
      title: title,
      body: body,
      createdAt: now(),
      refType: rideId == null ? 'DRIVER_PROFILE' : 'RIDE',
      refId: rideId ?? userId,
    );
    _inbox.add(n);
    _inboxOwner[n.id] = userId;
  }

  String _driverLabel(String? id) {
    final d = id == null ? null : account(id);
    if (d == null) return 'Tài xế';
    return d.plate.isEmpty
        ? 'Tài xế ${d.name}'
        : 'Tài xế ${d.name} (${d.plate})';
  }

  Future<void> _wait() => delay == Duration.zero
      ? Future<void>.value()
      : Future<void>.delayed(delay);
  void _emit() {
    if (!_events.isClosed) _events.add(++_revision);
  }

  Account _require([AppRole? role]) {
    final a = currentUser;
    if (a == null || !a.active) {
      throw const AppFailure(
        'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
      );
    }
    if (role != null && a.role != role) {
      throw const AppFailure('Bạn không có quyền thực hiện thao tác này.');
    }
    return a;
  }

  Ride _ride(String id) => _rides.firstWhere(
    (r) => r.id == id,
    orElse: () => throw const AppFailure('Không tìm thấy chuyến đi.'),
  );
  void _save(Ride ride) {
    _rides[_rides.indexWhere((r) => r.id == ride.id)] = ride;
    _emit();
  }

  void _saveAccount(Account a) {
    _accounts[_accounts.indexWhere((x) => x.id == a.id)] = a;
    _emit();
  }

  @override
  Future<Account?> restoreSession() async {
    try {
      _userId = await store.read();
    } catch (_) {
      _userId = null;
    }
    if (currentUser?.active != true) _userId = null;
    return currentUser;
  }

  @override
  Future<Account> login(String email, String password) async {
    await _wait();
    final a = _accounts
        .where((a) => a.email.toLowerCase() == email.trim().toLowerCase())
        .firstOrNull;
    if (a == null || _passwords[a.id] != password) {
      throw const AppFailure('Email hoặc mật khẩu không đúng.');
    }
    if (!a.active) {
      throw const AppFailure(
        'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
      );
    }
    _userId = a.id;
    try {
      await store.write(a.id);
    } catch (_) {
      /* In-memory mock session still works. */
    }
    // One explicit seed request for a driver-only demo. Never resets an existing offer deadline.
    if (seedDriverOffer &&
        a.role == AppRole.driver &&
        a.approved &&
        !_demoOfferCreated &&
        !_rides.any((r) => !r.status.terminal)) {
      _demoOfferCreated = true;
      final fare = _estimate(Place.pickup, Place.destination, a.vehicleType);
      _addRide('p1', Place.pickup, Place.destination, fare);
    }
    _emit();
    return currentUser!;
  }

  @override
  Future<void> logout() async {
    _userId = null;
    _emit();
    try {
      await store.write(null);
    } catch (_) {
      /* mock only */
    }
  }

  void _validateAccount(
    String name,
    String email,
    String phone,
    String password,
  ) {
    if (name.trim().isEmpty ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.trim()) ||
        !RegExp(r'^0\d{9}$').hasMatch(phone) ||
        password.length < 8) {
      throw const AppFailure(
        'Kiểm tra họ tên, email, số điện thoại và mật khẩu.',
      );
    }
    if (_accounts.any(
      (a) => a.email.toLowerCase() == email.trim().toLowerCase(),
    )) {
      throw const AppFailure('Email đã được sử dụng.');
    }
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    await _wait();
    _validateAccount(name, email, phone, password);
    final id = 'p${_accounts.length + 1}';
    _accounts.add(
      Account(
        id: id,
        name: name.trim(),
        email: email.trim(),
        phone: phone,
        role: AppRole.passenger,
      ),
    );
    _passwords[id] = password;
    _emit();
  }

  @override
  Future<FareEstimate> estimate(
    Place from,
    Place to, {
    RoadChoice? road,
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    await _wait();
    return _estimate(from, to, vehicleType, road);
  }

  FareEstimate _estimate(
    Place from,
    Place to,
    VehicleType vehicleType, [
    RoadChoice? road,
  ]) {
    for (final p in [from, to]) {
      if (!p.lat.isFinite ||
          !p.lng.isFinite ||
          p.lat.abs() > 90 ||
          p.lng.abs() > 180) {
        throw const AppFailure('Tọa độ không hợp lệ.');
      }
    }
    double rad(double v) => v * pi / 180;
    final v =
        pow(sin(rad(to.lat - from.lat) / 2), 2) +
        cos(rad(from.lat)) *
            cos(rad(to.lat)) *
            pow(sin(rad(to.lng - from.lng) / 2), 2);
    final km =
        road?.km ??
        6371 * 2 * atan2(sqrt(v.clamp(0, 1)), sqrt((1 - v).clamp(0, 1)));
    if (!km.isFinite || km < .02 || km > 10000) {
      throw const AppFailure('Điểm đón và điểm đến phải khác nhau.');
    }
    // Preview pricing uses the default rates from the backend.
    final (baseFare, perKmRate) = switch (vehicleType) {
      VehicleType.motorbike => (10000, 5000),
      VehicleType.car4 => (12000, 9000),
      VehicleType.car7 => (15000, 11000),
    };
    final fare = ((baseFare + km * perKmRate) / 1000).ceil() * 1000;
    return FareEstimate(km, fare, vehicleType: vehicleType, routeId: road?.id);
  }

  Ride _addRide(String passengerId, Place from, Place to, FareEstimate fare) {
    final ride = Ride(
      id: 'BRG-${(_rides.length + 1).toString().padLeft(3, '0')}',
      passengerId: passengerId,
      pickup: from,
      destination: to,
      estimate: fare,
      createdAt: now(),
      status: RideStatus.searching,
    );
    _rides.add(ride);
    _offerNext(ride.id);
    return _ride(ride.id);
  }

  @override
  Future<Ride> book(
    Place from,
    Place to, {
    FareEstimate? quote,
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    final user = _require(AppRole.passenger);
    final fare = await estimate(
      from,
      to,
      vehicleType: vehicleType,
      road: quote?.routeId == null ? null : (id: quote!.routeId!, km: quote.km),
    );
    if (quote != null && quote.fare != fare.fare) {
      throw const AppFailure('Hãy cập nhật giá cước.');
    }
    _require(AppRole.passenger);
    if (_rides.any((r) => r.passengerId == user.id && !r.status.terminal)) {
      throw const AppFailure('Bạn đã có một chuyến đang hoạt động.');
    }
    return _addRide(user.id, from, to, fare);
  }

  void _offerNext(String id) {
    _timers.remove(id)?.cancel();
    final ride = _ride(id);
    if (ride.status.terminal) return;
    final tried = _attempts.putIfAbsent(id, () => {});
    final driver = _accounts
        .where(
          (a) =>
              a.role == AppRole.driver &&
              a.active &&
              a.approved &&
              a.online &&
              a.vehicleType == ride.estimate.vehicleType &&
              !tried.contains(a.id) &&
              !_rides.any(
                (r) => r.id != id && !r.status.terminal && r.driverId == a.id,
              ),
        )
        .firstOrNull;
    if (driver == null) {
      _notify(
        ride.passengerId,
        'RIDE_NO_DRIVER',
        'Không tìm thấy tài xế',
        'Hiện chưa có tài xế nào gần bạn nhận chuyến. '
            'Bạn hãy đặt lại sau ít phút.',
        rideId: id,
      );
      _save(ride.copyWith(status: RideStatus.cancelled));
      return;
    }
    tried.add(driver.id);
    final expiry = now().add(const Duration(seconds: 15));
    _save(
      ride.copyWith(
        status: RideStatus.dispatching,
        offeredTo: driver.id,
        expiresAt: expiry,
      ),
    );
    _timers[id] = Timer(const Duration(seconds: 15), () {
      if (_ride(id).status == RideStatus.dispatching) _offerNext(id);
    });
  }

  @override
  Future<void> cancel(String rideId) async {
    await _wait();
    final user = _require(AppRole.passenger);
    final ride = _ride(rideId);
    if (ride.passengerId != user.id || !ride.status.canCancel) {
      throw const AppFailure('Chuyến này không còn được phép hủy.');
    }
    _timers.remove(rideId)?.cancel();
    _notify(
      ride.driverId,
      'RIDE_CANCELLED',
      'Khách đã hủy chuyến',
      'Hành khách đã hủy chuyến tại ${ride.pickup.label}. '
          'Bạn có thể nhận cuốc mới.',
      rideId: rideId,
    );
    _save(ride.copyWith(status: RideStatus.cancelled));
  }

  @override
  Future<void> setOnline(bool online) async {
    await _wait();
    final a = _require(AppRole.driver);
    if (!a.approved) {
      throw const AppFailure(
        'Tài khoản cần được quản trị viên duyệt trước khi nhận cuốc.',
      );
    }
    if (_rides.any((r) => r.driverId == a.id && !r.status.terminal)) {
      throw const AppFailure(
        'Hãy hoàn thành chuyến hiện tại trước khi tắt sẵn sàng.',
      );
    }
    _saveAccount(a.copyWith(online: online));
    if (!online) {
      for (final r in List.of(_rides)) {
        if (r.offeredTo == a.id && r.status == RideStatus.dispatching) {
          _offerNext(r.id);
        }
      }
    }
  }

  @override
  Future<void> respond(String rideId, bool accept) async {
    await _wait();
    final a = _require(AppRole.driver);
    final r = _ride(rideId);
    if (!a.approved ||
        !a.online ||
        r.status != RideStatus.dispatching ||
        r.offeredTo != a.id ||
        r.expiresAt == null ||
        !now().isBefore(r.expiresAt!)) {
      throw const AppFailure('Lời mời đã hết hạn hoặc không còn khả dụng.');
    }
    if (!accept) {
      _offerNext(rideId);
      return;
    }
    if (_rides.any(
      (other) => other.driverId == a.id && !other.status.terminal,
    )) {
      throw const AppFailure('Bạn đang có chuyến khác.');
    }
    _timers.remove(rideId)?.cancel();
    _notify(
      r.passengerId,
      'RIDE_ACCEPTED',
      'Tài xế đã nhận chuyến',
      '${_driverLabel(a.id)} đang tới điểm đón.',
      rideId: rideId,
    );
    _save(
      r.copyWith(
        status: RideStatus.accepted,
        driverId: a.id,
        driverPosition: simulateLocation
            ? const Place('Vị trí tài xế', 21.0012, 105.8422)
            : null,
      ),
    );
  }

  @override
  Future<void> advance(String rideId) async {
    await _wait();
    final a = _require(AppRole.driver);
    final r = _ride(rideId);
    if (r.driverId != a.id) {
      throw const AppFailure('Chuyến này không thuộc tài xế hiện tại.');
    }
    final next = switch (r.status) {
      RideStatus.accepted => RideStatus.arrived,
      RideStatus.arrived => RideStatus.inProgress,
      RideStatus.inProgress => RideStatus.completed,
      _ => throw const AppFailure('Không thể chuyển trạng thái chuyến này.'),
    };
    switch (next) {
      case RideStatus.arrived:
        _notify(
          r.passengerId,
          'RIDE_DRIVER_ARRIVED',
          'Tài xế đã tới điểm đón',
          '${_driverLabel(a.id)} đang chờ bạn tại ${r.pickup.label}.',
          rideId: rideId,
        );
      case RideStatus.completed:
        _notify(
          r.passengerId,
          'RIDE_COMPLETED',
          'Chuyến đi đã hoàn thành',
          'Cước chuyến đi: ${money(r.estimate.fare)}. Cảm ơn bạn đã đi cùng Brag.',
          rideId: rideId,
        );
      default:
    }
    _save(r.copyWith(status: next));
  }

  @override
  Future<void> refreshRide(String rideId) async {
    final user = _require();
    final r = _ride(rideId);
    if (user.role != AppRole.admin &&
        user.id != r.passengerId &&
        user.id != r.driverId) {
      throw const AppFailure('Không có quyền xem chuyến.');
    }
    if (simulateLocation &&
        r.status == RideStatus.accepted &&
        r.driverPosition != null &&
        r.driverPositionAt == null) {
      final p = r.driverPosition!;
      _save(
        r.copyWith(
          driverPosition: Place(
            'Vị trí tài xế (mô phỏng)',
            p.lat + (r.pickup.lat - p.lat) * .25,
            p.lng + (r.pickup.lng - p.lng) * .25,
          ),
        ),
      );
    }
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
    final ride = _rides
        .where(
          (r) =>
              r.driverId != null &&
              !r.status.terminal &&
              (rideId == null || r.id == rideId) &&
              (r.driverId == user.id || r.passengerId == user.id),
        )
        .firstOrNull;
    if (ride == null) return;
    _save(
      user.role == AppRole.driver
          ? ride.copyWith(
              driverPosition: Place('Tài xế', position.lat, position.lng),
              driverPositionAt: now(),
            )
          : ride.copyWith(
              passengerPosition: Place(
                'Hành khách',
                position.lat,
                position.lng,
              ),
              passengerPositionAt: now(),
            ),
    );
  }

  @override
  Future<void> stopSharingLocation({String? rideId}) async {
    final user = _require(AppRole.passenger);
    final ride = _rides
        .where(
          (r) =>
              r.passengerId == user.id &&
              !r.status.terminal &&
              (rideId == null || r.id == rideId),
        )
        .firstOrNull;
    if (ride != null) _save(ride.copyWith(clearPassengerPosition: true));
  }

  @override
  Future<void> createDriver({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String plate,
    required String vehicle,
  }) async {
    await _wait();
    _require(AppRole.admin);
    _validateAccount(name, email, phone, password);
    if (plate.trim().isEmpty ||
        _accounts.any(
          (a) => a.plate.toUpperCase() == plate.trim().toUpperCase(),
        )) {
      throw const AppFailure('Biển số xe trống hoặc đã được sử dụng.');
    }
    final id = 'd${_accounts.length + 1}';
    _accounts.add(
      Account(
        id: id,
        name: name.trim(),
        email: email.trim(),
        phone: phone,
        role: AppRole.driver,
        plate: plate.trim().toUpperCase(),
        vehicle: vehicle,
      ),
    );
    _passwords[id] = password;
    _emit();
  }

  @override
  Future<void> approve(String accountId) async {
    await _wait();
    _require(AppRole.admin);
    final a = account(accountId);
    if (a == null || a.role != AppRole.driver) {
      throw const AppFailure('Không tìm thấy tài xế.');
    }
    if (!a.approved) {
      _notify(
        a.id,
        'DRIVER_APPROVED',
        'Tài khoản tài xế đã được duyệt',
        'Bạn có thể bật Sẵn sàng để bắt đầu nhận cuốc.',
      );
    }
    _saveAccount(a.copyWith(approved: true));
  }

  @override
  Future<void> setActive(String accountId, bool active) async {
    await _wait();
    _require(AppRole.admin);
    final a = account(accountId);
    if (a == null) throw const AppFailure('Không tìm thấy tài khoản.');
    _saveAccount(a.copyWith(active: active, online: active ? a.online : false));
  }

  @override
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _events.close();
  }
}
