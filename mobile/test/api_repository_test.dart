import 'dart:async';
import 'dart:convert';

import 'package:bragapp/core/data/api_brag_repository.dart';
import 'package:bragapp/core/data/dispatch_connection.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'carpool_repository_test.dart' show Adapter;

typedef Json = Map<String, dynamic>;

Json point(double lat, double lng, String address) => {
  'lat': lat,
  'lng': lng,
  'address': address,
};

Json rideJson({String status = 'SEARCHING', bool driver = false}) => {
  'id': 41,
  'status': status,
  'passenger': {'id': 2, 'fullName': 'Khách Một', 'phone': '0900000002'},
  'driver': driver
      ? {
          'id': 5,
          'fullName': 'Tài xế Một',
          'phone': '0910000001',
          'vehiclePlate': '29A-111.11',
          'vehicleType': 'MOTORBIKE',
        }
      : null,
  'pickup': point(21.0049, 105.8431, 'Bách khoa'),
  'dropoff': point(21.0171, 105.8413, 'Thống Nhất'),
  'distanceKm': 1.37,
  'fare': 25000,
  'createdAt': '2026-12-12T09:00:00Z',
};

Json me(String role, {bool online = true, int? currentRideId}) => {
  'id': role == 'DRIVER' ? 5 : 2,
  'email': 'x@brag.local',
  'fullName': role == 'DRIVER' ? 'Tài xế Một' : 'Khách Một',
  'phone': '0900000002',
  'role': role,
  'active': true,
  if (role == 'DRIVER')
    'driverProfile': {
      'userId': 5,
      'vehiclePlate': '29A-111.11',
      'vehicleType': 'CAR_7',
      'approved': true,
      'online': online,
      'currentRideId': currentRideId,
    },
};

/// A tiny stand-in for the backend: [routes] maps "METHOD /path" to a reply.
(ApiBragRepository, Adapter) build(
  Map<String, (int, Object?) Function(RequestOptions)> routes, {
  DispatchConnection? connection,
  DateTime Function()? clock,
}) {
  final adapter = Adapter((o) {
    final key = '${o.method} ${o.path.replaceFirst('/api/v1', '')}';
    final route = routes[key];
    if (route == null) {
      return (
        404,
        {'code': 'NOT_FOUND', 'message': 'Không tìm thấy đường dẫn'},
      );
    }
    final (status, body) = route(o);
    return (status, body ?? '');
  });
  final dio = Dio(BaseOptions(baseUrl: 'http://api'))
    ..httpClientAdapter = adapter;
  final repo = ApiBragRepository(
    baseUrl: 'http://api',
    store: MemorySessionStore(),
    client: dio,
    pollInterval: null,
    connection: connection,
    now: clock ?? () => DateTime(2026, 12, 12, 16),
  );
  addTearDown(repo.dispose);
  return (repo, adapter);
}

(int, Object?) Function(RequestOptions) ok(Object? body) =>
    (_) => (200, body);
(int, Object?) noContent(RequestOptions _) => (204, null);
Json sent(Adapter a, String path) => jsonDecode(
  jsonEncode(a.requests.lastWhere((r) => r.path.endsWith(path)).data),
);

class TestConnection implements DispatchConnection {
  late DispatchMessage receive;
  late Future<void> Function() reconcile;
  late AppRole role;
  late String token;
  bool active = false;

  @override
  void connect({
    required String baseUrl,
    required String token,
    required AppRole role,
    required DispatchMessage onMessage,
    required void Function(bool connected) onStatus,
    required Future<void> Function() resync,
  }) {
    receive = onMessage;
    reconcile = resync;
    this.role = role;
    this.token = token;
    active = true;
  }

  @override
  void disconnect() => active = false;
}

/// [from] is the server's clock when it answers: `ttlSeconds` is the time
/// left until [deadline] from there, rounded up like the backend does.
Json offerJson(DateTime deadline, {required DateTime from, int id = 9}) => {
  'offerId': id,
  'rideId': 41,
  'pickup': point(21, 105, 'A'),
  'dropoff': point(21.01, 105, 'B'),
  'passenger': {'fullName': 'Khách Một'},
  'fare': 25000,
  'expiresAt': deadline.toUtc().toIso8601String(),
  'ttlSeconds': (deadline.difference(from).inMilliseconds / 1000).ceil(),
};

Json update(String status) => {
  'rideId': 41,
  'status': status,
  'ride': rideJson(status: status, driver: true),
};

void main() {
  test(
    'STOMP offers use the server deadline and close only the matching offer',
    () async {
      final socket = TestConnection();
      final now = DateTime.utc(2026, 12, 12, 9);
      final (repo, _) = build(
        {
          'POST /auth/login': ok({'accessToken': 'jwt'}),
          'GET /users/me': ok(me('DRIVER')),
          'GET /drivers/me/offers/current': noContent,
        },
        connection: socket,
        clock: () => now,
      );
      await repo.login('a@b.c', 'x');
      expect((socket.role, socket.token), (AppRole.driver, 'jwt'));
      socket.receive(
        'RIDE_OFFER',
        offerJson(now.subtract(const Duration(seconds: 1)), from: now),
      );
      expect(repo.rides, isEmpty);
      final deadline = now.add(const Duration(seconds: 7));
      socket.receive('RIDE_OFFER', offerJson(deadline, from: now));
      expect(repo.rides.single.expiresAt, deadline.toLocal());
      expect(repo.rides.single.offeredTo, '5');
      socket.receive('OFFER_CLOSED', {'offerId': 8, 'rideId': 41});
      expect(repo.rides, hasLength(1));
      socket.receive('OFFER_CLOSED', {'offerId': 9, 'rideId': 41});
      expect(repo.rides, isEmpty);
      socket.receive('RIDE_OFFER', offerJson(deadline, from: now, id: 10));
      socket.receive('RIDE_STATUS_CHANGED', update('ACCEPTED'));
      socket.receive('OFFER_CLOSED', {'offerId': 10, 'rideId': 41});
      expect(repo.rides.single.status, RideStatus.accepted);
      expect(repo.rides.single.offeredTo, isNull);
      expect(repo.account('5')!.role, AppRole.driver);
    },
  );

  test('a pushed offer expires locally if the close frame is lost', () async {
    final socket = TestConnection();
    final now = DateTime.utc(2026);
    final (repo, _) = build(
      {
        'POST /auth/login': ok({'accessToken': 'jwt'}),
        'GET /users/me': ok(me('DRIVER')),
        'GET /drivers/me/offers/current': noContent,
      },
      connection: socket,
      clock: () => now,
    );
    await repo.login('a@b.c', 'x');
    socket.receive(
      'RIDE_OFFER',
      offerJson(now.add(const Duration(milliseconds: 30)), from: now),
    );
    expect(repo.rides.single.id, '41');
    await repo.changes
        .firstWhere((_) => repo.rides.isEmpty)
        .timeout(const Duration(seconds: 2));
  });

  test(
    'ride events respect ownership, ordering and session boundaries',
    () async {
      final socket = TestConnection();
      final (repo, _) = build({
        'POST /auth/login': ok({'accessToken': 'jwt'}),
        'GET /users/me': ok(me('PASSENGER')),
        'GET /rides/current': noContent,
        'GET /rides/41/driver-location': noContent,
      }, connection: socket);
      await repo.login('a@b.c', 'x');
      final oldSession = socket.receive;
      final other = update('ACCEPTED');
      other['ride']['passenger']['id'] = 8;
      socket.receive('RIDE_STATUS_CHANGED', other);
      socket.receive('RIDE_STATUS_CHANGED', update('UNKNOWN'));
      expect(repo.rides, isEmpty);
      socket.receive('RIDE_STATUS_CHANGED', update('ACCEPTED'));
      socket.receive('RIDE_STATUS_CHANGED', update('ARRIVED'));
      socket.receive('RIDE_STATUS_CHANGED', update('ACCEPTED'));
      expect(repo.rides.single.status, RideStatus.arrived);
      socket.receive('RIDE_STATUS_CHANGED', update('COMPLETED'));
      socket.receive('RIDE_STATUS_CHANGED', update('IN_PROGRESS'));
      expect(repo.rides.single.status, RideStatus.completed);
      await repo.logout();
      expect(socket.active, isFalse);
      await repo.login('a@b.c', 'x');
      oldSession('RIDE_STATUS_CHANGED', update('ACCEPTED'));
      expect(repo.rides, isEmpty);
    },
  );

  test('REST after reconnect recovers a missed offer, unread count and restored login', () async {
    final socket = TestConnection();
    final now = DateTime.utc(2026);
    var unread = 3;
    var active = false;
    final (repo, adapter) = build(
      {
        'POST /auth/login': ok({'accessToken': 'jwt'}),
        'GET /users/me': ok(me('DRIVER')),
        'GET /drivers/me/offers/current': (_) => active
            ? (200, offerJson(now.add(const Duration(seconds: 7)), from: now))
            : (204, null),
        'GET /notifications/unread-count': (_) => (200, {'count': unread}),
      },
      connection: socket,
      clock: () => now,
    );
    await repo.login('a@b.c', 'x');
    await repo.restoreSession();
    expect(socket.active, isTrue);
    active = true;
    await socket.reconcile();
    expect(repo.unreadCount, 3);
    expect(repo.rides.single.offeredTo, '5');
    expect(adapter.requests.last.headers['Authorization'], 'Bearer jwt');
    unread++;
    final notice = repo.notices.first;
    final changed = repo.changes.firstWhere((_) => repo.unreadCount == 4);
    socket.receive('NOTIFICATION_CREATED', {
      'title': 'Đã duyệt',
      'body': 'Sẵn sàng',
    });
    expect(await notice, 'Đã duyệt\nSẵn sàng');
    await changed.timeout(const Duration(seconds: 2));
    final failure = repo.notices.first;
    socket.receive('ERROR', {'message': 'Không có quyền'});
    expect(await failure, 'Không có quyền');
    await repo.logout();
    expect(repo.unreadCount, 0);
  });

  test(
    'dispatch before the booking response preserves vehicle and landmark',
    () async {
      final socket = TestConnection();
      final (repo, _) = build({
        'POST /auth/login': ok({'accessToken': 'jwt'}),
        'GET /users/me': ok(me('PASSENGER')),
        'GET /rides/current': noContent,
        'POST /rides': (_) {
          socket.receive('RIDE_STATUS_CHANGED', {
            'rideId': 41,
            'status': 'DISPATCHING',
            'ride': rideJson(status: 'DISPATCHING'),
          });
          return (201, rideJson());
        },
      }, connection: socket);
      await repo.login('a@b.c', 'x');
      const pickup = Place('A', 21, 105, landmark: 'Cổng trường');
      final ride = await repo.book(
        pickup,
        Place.destination,
        vehicleType: VehicleType.motorbike,
      );
      expect(ride.status, RideStatus.dispatching);
      expect(ride.estimate.vehicleType, VehicleType.motorbike);
      expect(repo.rides.single.pickup.landmark, 'Cổng trường');
    },
  );

  test('a stale in-flight REST poll cannot remove a new STOMP offer', () async {
    final socket = TestConnection();
    final now = DateTime.utc(2026);
    final (repo, _) = build(
      {
        'POST /auth/login': ok({'accessToken': 'jwt'}),
        'GET /users/me': ok(me('DRIVER')),
        'GET /drivers/me/offers/current': noContent,
      },
      connection: socket,
      clock: () => now,
    );
    await repo.login('a@b.c', 'x');
    final started = Completer<void>(), release = Completer<void>();
    repo.http.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.path.endsWith('/offers/current')) {
            started.complete();
            await release.future;
          }
          handler.next(response);
        },
      ),
    );
    final poll = repo.sync();
    await started.future;
    socket.receive(
      'RIDE_OFFER',
      offerJson(now.add(const Duration(seconds: 7)), from: now),
    );
    release.complete();
    await poll;
    expect(repo.rides.single.offeredTo, '5');
  });

  for (final skew in [
    const Duration(minutes: 1),
    const Duration(minutes: -1),
  ]) {
    test(
      'a phone clock off by ${skew.inSeconds}s still counts down 15s',
      () async {
        final socket = TestConnection();
        final server = DateTime.utc(2026, 12, 12, 9);
        var phone = server.add(skew);
        final deadline = server.add(const Duration(seconds: 15));
        Json? polled;
        final (repo, _) = build(
          {
            'POST /auth/login': ok({'accessToken': 'jwt'}),
            'GET /users/me': ok(me('DRIVER')),
            'GET /drivers/me/offers/current': (_) =>
                polled == null ? (204, null) : (200, polled),
          },
          connection: socket,
          clock: () => phone,
        );
        await repo.login('a@b.c', 'x');
        socket.receive('RIDE_OFFER', offerJson(deadline, from: server));
        final shown = phone.add(const Duration(seconds: 15));
        expect(repo.rides.single.expiresAt, shown);
        // A later poll of the same offer must not move the countdown.
        phone = phone.add(const Duration(seconds: 5));
        polled = offerJson(
          deadline,
          from: server.add(const Duration(seconds: 5)),
        );
        await repo.sync();
        expect(repo.rides.single.expiresAt, shown);
      },
    );
  }

  test('a clock within the skew allowance keeps the server deadline', () async {
    final socket = TestConnection();
    final server = DateTime.utc(2026, 12, 12, 9);
    final phone = server.add(const Duration(seconds: 2));
    final (repo, _) = build(
      {
        'POST /auth/login': ok({'accessToken': 'jwt'}),
        'GET /users/me': ok(me('DRIVER')),
        'GET /drivers/me/offers/current': noContent,
      },
      connection: socket,
      clock: () => phone,
    );
    await repo.login('a@b.c', 'x');
    final deadline = server.add(const Duration(seconds: 15));
    socket.receive('RIDE_OFFER', offerJson(deadline, from: server));
    expect(repo.rides.single.expiresAt, deadline.toLocal());
  });

  test('sync shares one run and recovers after a failed run', () async {
    var calls = 0;
    var fail = false;
    final (repo, _) = build({
      'POST /auth/login': ok({'accessToken': 'jwt'}),
      'GET /users/me': ok(me('PASSENGER')),
      'GET /rides/current': (_) {
        calls++;
        return fail
            ? (500, {'code': 'INTERNAL_ERROR', 'message': 'Lỗi máy chủ'})
            : (204, null);
      },
    });
    await repo.login('a@b.c', 'x');
    calls = 0;
    await Future.wait([repo.sync(), repo.sync()]);
    expect(calls, 1);
    fail = true;
    await expectLater(repo.sync(), throwsA(isA<AppFailure>()));
    fail = false;
    await repo.sync();
    expect(calls, 3);
  });

  Json notice(int id, {bool read = false, int minute = 0}) => {
    'id': id,
    'type': 'RIDE_ACCEPTED',
    'title': 'Thông báo $id',
    'body': 'Nội dung $id',
    'refType': 'RIDE',
    'refId': 41,
    'read': read,
    'createdAt': DateTime.utc(2026, 12, 12, 9, minute).toIso8601String(),
  };

  test('notification centre pages, merges pushes and marks read', () async {
    final socket = TestConnection();
    var unread = 2;
    final (repo, adapter) = build({
      'POST /auth/login': ok({'accessToken': 'jwt'}),
      'GET /users/me': ok(me('PASSENGER')),
      'GET /rides/current': noContent,
      'GET /notifications/unread-count': (_) => (200, {'count': unread}),
      'GET /notifications': (o) => o.queryParameters['page'] == 0
          ? (
              200,
              {
                'content': [notice(3, minute: 3), notice(2, minute: 2)],
                'page': 0,
                'size': 20,
                'totalElements': 3,
                'totalPages': 2,
              },
            )
          : (
              200,
              {
                // A push shifted the pages: notification 2 comes again.
                'content': [notice(2, minute: 2), notice(1, read: true)],
                'page': 1,
                'size': 20,
                'totalElements': 4,
                'totalPages': 2,
              },
            ),
      'PATCH /notifications/3/read': ok(notice(3, read: true, minute: 3)),
      'POST /notifications/read-all': ok({'updated': 1}),
    }, connection: socket);
    await repo.login('a@b.c', 'x');
    await repo.loadNotifications();
    expect(adapter.requests.last.path, endsWith('/unread-count'));
    expect(repo.notifications.map((n) => n.id), ['3', '2']);
    expect(repo.unreadCount, 2);
    expect(repo.hasMoreNotifications, isTrue);

    unread = 3;
    socket.receive('NOTIFICATION_CREATED', notice(4, minute: 4));
    await repo.changes
        .firstWhere((_) => repo.unreadCount == 3)
        .timeout(const Duration(seconds: 2));
    expect(repo.notifications.first.id, '4');

    await repo.loadNotifications(more: true);
    expect(repo.notifications.map((n) => n.id), ['4', '3', '2', '1']);
    expect(repo.hasMoreNotifications, isFalse);
    expect(repo.notifications.first.rideId, '41');

    await repo.markNotificationRead('3');
    expect(repo.notifications[1].read, isTrue);
    expect(repo.unreadCount, 2);
    await repo.markAllNotificationsRead();
    expect(repo.notifications.every((n) => n.read), isTrue);
    expect(repo.unreadCount, 0);

    await repo.logout();
    expect(repo.notifications, isEmpty);
    expect(repo.hasMoreNotifications, isFalse);
  });

  test('login stores the token and maps the driver profile', () async {
    final (repo, adapter) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-1'}),
      'GET /users/me': ok(me('DRIVER')),
      'GET /drivers/me/offers/current': noContent,
    });
    final user = await repo.login(' taixe1@brag.local ', 'Brag@123');
    expect(sent(adapter, '/auth/login')['email'], 'taixe1@brag.local');
    expect(adapter.requests.last.headers['Authorization'], 'Bearer jwt-1');
    expect(user.role, AppRole.driver);
    expect(user.plate, '29A-111.11');
    expect(user.vehicleType, VehicleType.car7);
    expect(user.approved && user.online, isTrue);
  });

  test('wrong password shows the backend reason', () async {
    final (repo, _) = build({
      'POST /auth/login': (_) => (401, {'code': 'BAD_CREDENTIALS'}),
    });
    await expectLater(
      repo.login('a@b.c', 'x'),
      throwsA(
        isA<AppFailure>().having(
          (e) => e.message,
          'message',
          'Email hoặc mật khẩu không đúng.',
        ),
      ),
    );
  });

  test('server pricing receives route identity and expected price, never client distance', () async {
    final id = 'a' * 64;
    final (repo, adapter) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-2'}),
      'GET /users/me': ok(me('PASSENGER')),
      'GET /rides/current': (_) => (204, null),
      'POST /rides/estimate': ok({
        'distanceKm': 4.15,
        'vehicleType': 'CAR_4',
        'estimatedFare': 50000,
        'routeId': id,
      }),
      'POST /rides': (_) => (
        201,
        {
          ...rideJson(),
          'routeId': id,
          'vehicleType': 'CAR_4',
          'fare': 50000,
          'distanceKm': 4.15,
        },
      ),
    });
    await repo.login('khach1@brag.local', 'Brag@123');
    final fare = await repo.estimate(
      Place.pickup,
      Place.destination,
      road: (id: id, km: 0.01),
    );
    expect(fare.km, 4.15);
    final ride = await repo.book(Place.pickup, Place.destination, quote: fare);
    for (final path in ['/rides/estimate', '/rides']) {
      final body = sent(adapter, path);
      expect(body['routeId'], id);
      expect(body.keys, isNot(contains('roadKm')));
      expect(body.keys, isNot(contains('distanceKm')));
    }
    expect(sent(adapter, '/rides')['expectedFare'], 50000);
    expect(ride.estimate.routeId, id);
    repo.dispose();
  });

  test(
    'FR-28: surge is read from quotes and rides, FARE_CHANGED keeps its code',
    () async {
      var raise = true;
      final (repo, _) = build({
        'POST /auth/login': ok({'accessToken': 'jwt-2'}),
        'GET /users/me': ok(me('PASSENGER')),
        'GET /rides/current': (_) => (204, null),
        'POST /rides/estimate': ok({
          'distanceKm': 4.15,
          'vehicleType': 'CAR_4',
          'surgeMultiplier': 1.5,
          'estimatedFare': 75000,
        }),
        'POST /rides': (_) {
          if (raise) {
            raise = false;
            return (409, {'code': 'FARE_CHANGED', 'message': 'Cước đã tăng.'});
          }
          return (201, {...rideJson(), 'fare': 75000, 'surgeMultiplier': 1.5});
        },
      });
      await repo.login('khach1@brag.local', 'Brag@123');
      final fare = await repo.estimate(Place.pickup, Place.destination);
      expect((fare.fare, fare.surge, fare.surged), (75000, 1.5, true));
      await expectLater(
        repo.book(Place.pickup, Place.destination, quote: fare),
        throwsA(
          isA<AppFailure>()
              .having((e) => e.code, 'code', 'FARE_CHANGED')
              .having(
                (e) => e.message,
                'message',
                contains('Giá cước vừa tăng'),
              ),
        ),
      );
      final ride = await repo.book(
        Place.pickup,
        Place.destination,
        quote: fare,
      );
      expect(ride.estimate.surge, 1.5);
    },
  );

  test('FR-03: ride history pages come from GET /rides/history', () async {
    final pages = <String>[];
    final (repo, _) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-2'}),
      'GET /users/me': ok(me('PASSENGER')),
      'GET /rides/current': (_) => (204, null),
      'GET /rides/history': (o) {
        pages.add('${o.queryParameters['page']}/${o.queryParameters['size']}');
        final page = o.queryParameters['page'] as int;
        return (
          200,
          {
            'content': [
              {
                ...rideJson(status: 'COMPLETED', driver: true),
                'id': 41 - page,
                'surgeMultiplier': 1.2,
              },
            ],
            'page': page,
            'size': 20,
            'totalElements': 2,
            'totalPages': 2,
          },
        );
      },
    });
    await repo.login('khach1@brag.local', 'Brag@123');
    final first = await repo.rideHistory();
    expect(first.hasMore, isTrue);
    final ride = first.rides.single;
    expect(
      (ride.id, ride.status, ride.estimate.surge),
      ('41', RideStatus.completed, 1.2),
    );
    expect(repo.account(ride.driverId!)?.name, 'Tài xế Một');
    final second = await repo.rideHistory(page: 1);
    expect(second.hasMore, isFalse);
    expect(second.rides.single.id, '40');
    expect(pages, ['0/20', '1/20']);
    // History is not mixed into the rides this session follows.
    expect(repo.rides, isEmpty);
  });

  test('passenger estimate, book and follow the ride to completion', () async {
    var status = 'SEARCHING';
    var current = true;
    final (repo, adapter) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-2'}),
      'GET /users/me': ok(me('PASSENGER')),
      'POST /rides/estimate': ok({
        'distanceKm': 1.37,
        'vehicleType': 'MOTORBIKE',
        'estimatedFare': 17000,
      }),
      'POST /rides': (_) => (201, rideJson()),
      'GET /rides/current': (_) => current
          ? (200, rideJson(status: status, driver: status != 'DISPATCHING'))
          : (204, null),
      'GET /rides/41': (_) => (200, rideJson(status: status, driver: true)),
      'GET /rides/41/driver-location': ok({
        'lat': 21.006,
        'lng': 105.843,
        'updatedAt': '2026-12-12T09:01:00Z',
      }),
    });
    await repo.login('khach1@brag.local', 'Brag@123');
    final from = Place(
      'Cổng Parabol',
      21.0049,
      105.8431,
      landmark: 'Cạnh bốt bảo vệ',
    );
    final fare = await repo.estimate(
      from,
      Place.destination,
      vehicleType: VehicleType.motorbike,
    );
    expect(
      (fare.km, fare.fare, fare.vehicleType),
      (1.37, 17000, VehicleType.motorbike),
    );

    final ride = await repo.book(
      from,
      Place.destination,
      vehicleType: VehicleType.motorbike,
    );
    final body = sent(adapter, '/rides');
    expect(body['vehicleType'], 'MOTORBIKE');
    expect(body['pickup']['address'], 'Cổng Parabol · Cạnh bốt bảo vệ');
    // The backend does not return the type or the landmark: keep ours.
    expect(ride.estimate.vehicleType, VehicleType.motorbike);
    expect(ride.pickup.landmark, 'Cạnh bốt bảo vệ');
    expect(ride.passengerId, repo.currentUser!.id);

    status = 'ACCEPTED';
    await repo.sync();
    final accepted = repo.rides.single;
    expect(accepted.status, RideStatus.accepted);
    expect(repo.account(accepted.driverId!)!.plate, '29A-111.11');
    expect(accepted.driverPosition!.lat, 21.006);
    expect(accepted.estimate.vehicleType, VehicleType.motorbike);

    status = 'COMPLETED';
    current = false;
    await repo.sync();
    expect(repo.rides.single.status, RideStatus.completed);
  });

  test(
    'driver sees an offer, keeps its deadline, accepts and advances',
    () async {
      var offer = true;
      int? currentRideId;
      var status = 'ACCEPTED';
      final (repo, adapter) = build({
        'POST /auth/login': ok({'accessToken': 'jwt-3'}),
        'GET /users/me': (_) =>
            (200, me('DRIVER', currentRideId: currentRideId)),
        'GET /drivers/me/offers/current': (_) => offer
            ? (
                200,
                {
                  'offerId': 9,
                  'rideId': 41,
                  'pickup': point(21.0049, 105.8431, 'Bách khoa'),
                  'dropoff': point(21.0171, 105.8413, 'Thống Nhất'),
                  'tripDistanceKm': 1.37,
                  'fare': 25000,
                  'passenger': {'fullName': 'Khách Một'},
                  'offeredAt': '2026-12-12T09:00:00Z',
                  'ttlSeconds': 14,
                },
              )
            : (204, null),
        'POST /rides/41/accept': (_) =>
            (200, rideJson(status: 'ACCEPTED', driver: true)),
        'POST /rides/41/arrive': (_) =>
            (200, rideJson(status: status = 'ARRIVED', driver: true)),
        'GET /rides/41': (_) => (200, rideJson(status: status, driver: true)),
        'PUT /drivers/me/location': noContent,
      });
      final user = await repo.login('taixe1@brag.local', 'Brag@123');
      final pending = repo.rides.single;
      expect(pending.status, RideStatus.dispatching);
      expect(pending.offeredTo, user.id);
      expect(pending.expiresAt, DateTime(2026, 12, 12, 16, 0, 14));
      expect(repo.account(pending.passengerId)!.name, 'Khách Một');
      await repo.sync();
      expect(repo.rides.single.expiresAt, pending.expiresAt);

      await repo.respond('41', true);
      offer = false;
      currentRideId = 41;
      await repo.sync();
      final ride = repo.rides.single;
      expect((ride.status, ride.driverId), (RideStatus.accepted, user.id));
      expect(repo.account(ride.passengerId)!.phone, '0900000002');

      await repo.updateLocation(
        const Place('GPS', 21.006, 105.843),
        rideId: '41',
      );
      expect(sent(adapter, '/drivers/me/location'), {
        'lat': 21.006,
        'lng': 105.843,
      });
      await repo.advance('41');
      expect(repo.rides.single.status, RideStatus.arrived);
    },
  );

  test('an offer that expires or goes elsewhere disappears', () async {
    var offer = true;
    final (repo, _) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-4'}),
      'GET /users/me': ok(me('DRIVER')),
      'GET /drivers/me/offers/current': (_) => offer
          ? (
              200,
              {
                'offerId': 9,
                'rideId': 41,
                'pickup': point(21, 105, 'A'),
                'dropoff': point(21.01, 105, 'B'),
                'fare': 25000,
                'ttlSeconds': 10,
              },
            )
          : (204, null),
    });
    await repo.login('taixe1@brag.local', 'Brag@123');
    expect(repo.rides, hasLength(1));
    offer = false;
    await repo.sync();
    expect(repo.rides, isEmpty);
  });

  test('a driver turns availability on and off (UC-08)', () async {
    var online = false;
    final (repo, adapter) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-5'}),
      'GET /users/me': (_) => (200, me('DRIVER', online: online)),
      'GET /drivers/me/offers/current': noContent,
      'PATCH /drivers/me/availability': (o) {
        online = (o.data as Map)['online'] as bool;
        return (200, {'online': online, 'updatedAt': '2026-12-16T09:00:00Z'});
      },
    });
    await repo.login('taixe1@brag.local', 'Brag@123');
    expect(repo.currentUser!.online, isFalse);
    await repo.setOnline(true);
    expect(sent(adapter, '/drivers/me/availability'), {'online': true});
    expect(repo.currentUser!.online, isTrue);
    await repo.setOnline(false);
    expect(sent(adapter, '/drivers/me/availability'), {'online': false});
    expect(repo.currentUser!.online, isFalse);
  });

  test('availability conflicts are explained to the driver', () async {
    final (repo, _) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-5'}),
      'GET /users/me': ok(me('DRIVER')),
      'GET /drivers/me/offers/current': noContent,
      'PATCH /drivers/me/availability': (o) => (
        409,
        (o.data as Map)['online'] == true
            ? {'code': 'DRIVER_NOT_APPROVED', 'message': 'x'}
            : {'code': 'USER_HAS_ACTIVE_RIDE', 'message': 'x'},
      ),
    });
    await repo.login('taixe1@brag.local', 'Brag@123');
    Matcher failure(String text) => throwsA(
      isA<AppFailure>().having((e) => e.message, 'message', contains(text)),
    );
    await expectLater(repo.setOnline(false), failure('hoàn thành chuyến'));
    await expectLater(
      repo.setOnline(true),
      failure('được quản trị viên duyệt'),
    );
    expect(repo.currentUser!.online, isTrue);
  });

  test('an expired token signs the user out', () async {
    final (repo, _) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-6'}),
      'GET /users/me': ok(me('PASSENGER')),
      'GET /rides/current': noContent,
      'GET /rides/41': (_) => (401, {'code': 'UNAUTHORIZED'}),
    });
    await repo.login('khach1@brag.local', 'Brag@123');
    await expectLater(
      repo.refreshRide('41'),
      throwsA(
        isA<AppFailure>().having(
          (e) => e.message,
          'message',
          'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        ),
      ),
    );
    expect(repo.currentUser, isNull);
    expect(await repo.restoreSession(), isNull);
  });
}
