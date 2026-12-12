import 'dart:convert';

import 'package:bragapp/core/data/api_brag_repository.dart';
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
  Map<String, (int, Object?) Function(RequestOptions)> routes,
) {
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
    now: () => DateTime(2026, 12, 12, 16),
  );
  return (repo, adapter);
}

(int, Object?) Function(RequestOptions) ok(Object? body) =>
    (_) => (200, body);
(int, Object?) noContent(RequestOptions _) => (204, null);
Json sent(Adapter a, String path) => jsonDecode(
  jsonEncode(a.requests.lastWhere((r) => r.path.endsWith(path)).data),
);

void main() {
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

  test('turning availability off explains the missing backend API', () async {
    final (repo, _) = build({
      'POST /auth/login': ok({'accessToken': 'jwt-5'}),
      'GET /users/me': ok(me('DRIVER')),
      'GET /drivers/me/offers/current': noContent,
    });
    await repo.login('taixe1@brag.local', 'Brag@123');
    await expectLater(
      repo.setOnline(false),
      throwsA(
        isA<AppFailure>().having(
          (e) => e.message,
          'message',
          contains('chưa hỗ trợ bật/tắt'),
        ),
      ),
    );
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
