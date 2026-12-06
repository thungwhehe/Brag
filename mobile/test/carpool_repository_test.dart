import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/carpool/carpool_repository.dart';

class Adapter implements HttpClientAdapter {
  Adapter(this.handler);
  final (int, Object) Function(RequestOptions) handler;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = handler(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Json tripJson({int id = 3, String status = 'OPEN'}) => {
  'id': id,
  'driver': {
    'id': 5,
    'fullName': 'Tài xế Một',
    'phone': '0910000001',
    'vehiclePlate': '29A-111.11',
    'vehicleType': 'CAR_4',
  },
  'origin': {'text': 'Bách khoa', 'lat': 21, 'lng': 105},
  'destination': {'text': 'Nội Bài', 'lat': 22, 'lng': 106},
  'departureTime': DateTime.now()
      .add(const Duration(days: 2))
      .toUtc()
      .toIso8601String(),
  'availableSeats': 3,
  'totalSeats': 3,
  'pricePerSeat': 120000,
  'status': status,
};
Json bookingJson({String status = 'CONFIRMED'}) => {
  'id': 7,
  'tripId': 3,
  'passenger': {'id': 2, 'fullName': 'Khách Một', 'phone': '0900000002'},
  'pickup': {'text': 'Cổng trường', 'lat': 21, 'lng': 105},
  'seats': 1,
  'totalPrice': 120000,
  'status': status,
  'pickedUpAt': status == 'PICKED_UP' ? '2026-12-06T01:00:00Z' : null,
};
Json userJson = {
  'id': 5,
  'fullName': 'Tài xế Một',
  'email': 'taixe1@brag.local',
  'phone': '0910000001',
  'role': 'DRIVER',
  'driverProfile': {'approved': true},
};

void main() {
  late ApiCarpoolRepository repo;
  late MemorySessionStore store;
  late Adapter adapter;
  void setup((int, Object) Function(RequestOptions) handler) {
    store = MemorySessionStore();
    adapter = Adapter(handler);
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'))
      ..httpClientAdapter = adapter;
    repo = ApiCarpoolRepository(
      baseUrl: 'http://localhost:8080',
      store: store,
      client: dio,
    );
  }

  tearDown(() => repo.dispose());
  test(
    'login stores bearer and restore validates account with backend',
    () async {
      setup(
        (o) => o.path.endsWith('/auth/login')
            ? (200, {'accessToken': 'test-token'})
            : (200, userJson),
      );
      await repo.login(' taixe1@brag.local ', 'Brag@123');
      expect(store.id, 'test-token');
      expect(repo.user!.approved, isTrue);
      expect(
        adapter.requests.last.headers['Authorization'],
        'Bearer test-token',
      );
      await repo.restore();
      expect(repo.user!.id, '5');
      await repo.logout();
      expect(store.id, isNull);
      expect(repo.user, isNull);
    },
  );
  test(
    'create sends coordinates and UTC departure; list sends pagination',
    () async {
      setup(
        (o) => o.method == 'POST'
            ? (200, tripJson())
            : (
                200,
                {
                  'content': [tripJson()],
                  'page': 1,
                  'totalPages': 3,
                },
              ),
      );
      final time = DateTime(2026, 12, 9, 8, 30);
      await repo.create(Place.pickup, Place.destination, time, 3, 120000);
      final data = adapter.requests.single.data as Json;
      expect(data['departureTime'], time.toUtc().toIso8601String());
      expect((data['origin'] as Json)['text'], Place.pickup.label);
      final page = await repo.trips(
        page: 1,
        from: ' Bách khoa ',
        to: 'Nội Bài',
      );
      expect(page.hasNext, isTrue);
      expect(adapter.requests.last.queryParameters['from'], 'Bách khoa');
      expect(adapter.requests.last.queryParameters['page'], 1);
    },
  );
  test('book and lifecycle use contracted paths and responses', () async {
    setup(
      (o) => o.path.endsWith('/pickup') || o.path.endsWith('/bookings')
          ? (
              200,
              bookingJson(
                status: o.path.endsWith('/pickup') ? 'PICKED_UP' : 'CONFIRMED',
              ),
            )
          : (
              200,
              tripJson(
                status: o.path.endsWith('/complete')
                    ? 'COMPLETED'
                    : 'IN_PROGRESS',
              ),
            ),
    );
    expect((await repo.book(3, 1, Place.pickup)).id, 7);
    expect(adapter.requests.last.path, '/api/v1/carpool/trips/3/bookings');
    expect((await repo.start(3)).status, 'IN_PROGRESS');
    expect((await repo.pickup(7)).pickedUpAt, isNotNull);
    expect(adapter.requests.last.path, '/api/v1/carpool/bookings/7/pickup');
    expect((await repo.complete(3)).status, 'COMPLETED');
  });
  test(
    'expired session clears stored token and never returns fake data',
    () async {
      setup((o) => (401, {'code': 'UNAUTHORIZED'}));
      await store.write('expired');
      await expectLater(
        repo.restore(),
        throwsA(
          isA<CarpoolFailure>().having((e) => e.code, 'code', 'UNAUTHORIZED'),
        ),
      );
      expect(store.id, isNull);
      expect(repo.user, isNull);
    },
  );
  test('seat conflict is shown as domain error', () async {
    setup((o) => (409, {'code': 'NOT_ENOUGH_SEATS'}));
    await expectLater(
      repo.book(3, 4, Place.pickup),
      throwsA(
        isA<CarpoolFailure>().having((e) => e.code, 'code', 'NOT_ENOUGH_SEATS'),
      ),
    );
  });
}
