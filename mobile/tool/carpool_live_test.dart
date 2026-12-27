// Opt-in. Run from mobile/ against a seeded, disposable local Spring Boot DB:
// flutter test tool/carpool_live_test.dart --dart-define=BRAG_CHECK_PORT=8088
import 'package:bragapp/core/data/mock_brag_repository.dart'
    show MemorySessionStore;
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/carpool/carpool_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const port = int.fromEnvironment('BRAG_CHECK_PORT', defaultValue: 8088);
  const origin = Place('Bến xe Mỹ Đình', 21.0285, 105.7786);
  const destination = Place('TP. Hải Phòng', 20.8449, 106.6881);
  const pickup = Place('Cổng Bến xe Mỹ Đình', 21.0285, 105.7786);

  Future<CarpoolRepository> login(String name) async {
    final repo = ApiCarpoolRepository(
      baseUrl: 'http://127.0.0.1:$port',
      store: MemorySessionStore(),
    );
    addTearDown(repo.dispose);
    await repo.login('$name@brag.local', 'Brag@123');
    return repo;
  }

  Matcher failure(String code) =>
      throwsA(isA<CarpoolFailure>().having((e) => e.code, 'code', code));

  test(
    'Real REST: last seat, FULL, passenger list, pickup and completion',
    () async {
      final driver = await login('taixe2');
      final first = await login('khach1');
      final second = await login('khach2');
      final late = await login('khach3');
      final trip = await driver.create(
        origin,
        destination,
        DateTime.now().add(const Duration(hours: 2)),
        3,
        150000,
      );
      final id = trip.id;
      final found = await first.trips(from: 'Mỹ Đình', to: 'Hải Phòng');
      expect(found.items.singleWhere((t) => t.id == id).seats, 3);
      final a = await first.book(id, 2, pickup);
      expect(a.totalPrice, 300000);
      await expectLater(
        second.book(id, 2, pickup),
        failure('NOT_ENOUGH_SEATS'),
      );
      expect((await second.detail(id)).seats, 1);
      final b = await second.book(id, 1, pickup);
      final full = await driver.detail(id);
      expect(full.seats, 0);
      expect(full.status, 'FULL');
      await expectLater(late.book(id, 1, pickup), failure('TRIP_NOT_OPEN'));
      expect((await late.trips()).items.any((t) => t.id == id), isFalse);
      final passengers = await driver.passengers(id);
      expect(passengers.map((p) => p.id), unorderedEquals([a.id, b.id]));
      expect(passengers.map((p) => p.pickup.label), everyElement(pickup.label));
      expect((await driver.start(id)).status, 'IN_PROGRESS');
      for (final booking in passengers) {
        expect((await driver.pickup(booking.id)).status, 'PICKED_UP');
      }
      expect((await driver.complete(id)).status, 'COMPLETED');
      final mine = (await first.myBookings()).items.singleWhere(
        (p) => p.tripId == id,
      );
      expect(mine.id, a.id);
      expect(mine.status, 'PICKED_UP');
      expect(mine.tripSummary?['status'], 'COMPLETED');
    },
  );
}
