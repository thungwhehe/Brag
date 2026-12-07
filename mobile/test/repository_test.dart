import 'package:flutter_test/flutter_test.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';

void main() {
  late MockBragRepository repo;
  late DateTime clock;
  setUp(() {
    clock = DateTime(2026, 10, 24, 9);
    repo = MockBragRepository(
      store: MemorySessionStore(),
      delay: Duration.zero,
      seedDriverOffer: false,
      clock: () => clock,
    );
  });
  tearDown(() => repo.dispose());
  test('FR-01/08/14: sai mật khẩu, tài khoản khóa, vai trò', () async {
    await expectLater(
      repo.login('ha@brag.demo', 'wrong'),
      throwsA(isA<AppFailure>()),
    );
    await expectLater(
      repo.login('long@brag.demo', 'Brag@123'),
      throwsA(isA<AppFailure>()),
    );
    final user = await repo.login('ha@brag.demo', 'Brag@123');
    expect(user.role, AppRole.passenger);
    await expectLater(repo.approve('d2'), throwsA(isA<AppFailure>()));
  });
  test('FR-02/13: email và biển số duy nhất, đăng ký và tạo tài xế', () async {
    await expectLater(
      repo.register(
        name: 'Hà',
        email: 'ha@brag.demo',
        phone: '0901234567',
        password: 'Brag@123',
      ),
      throwsA(isA<AppFailure>()),
    );
    await repo.register(
      name: 'Khách mới',
      email: 'new@brag.demo',
      phone: '0902223333',
      password: 'Brag@123',
    );
    expect(
      (await repo.login('new@brag.demo', 'Brag@123')).role,
      AppRole.passenger,
    );
    await repo.login('admin@brag.demo', 'Brag@123');
    await expectLater(
      repo.createDriver(
        name: 'Tài xế',
        email: 'driver@brag.demo',
        phone: '0902223333',
        password: 'Brag@123',
        plate: '30A-123.45',
        vehicle: 'Ô tô',
      ),
      throwsA(isA<AppFailure>()),
    );
    await repo.createDriver(
      name: 'Tài xế',
      email: 'driver@brag.demo',
      phone: '0902223333',
      password: 'Brag@123',
      plate: '30A-111.22',
      vehicle: 'Ô tô',
    );
    final driver = repo.accounts.firstWhere(
      (a) => a.email == 'driver@brag.demo',
    );
    expect(driver.approved, false);
    await repo.approve(driver.id);
    expect(repo.account(driver.id)!.approved, true);
  });
  test('FR-03/04: tọa độ sai, trùng điểm, cước mock hữu hạn', () async {
    await expectLater(
      repo.estimate(const Place('Sai', 91, 0), Place.destination),
      throwsA(isA<AppFailure>()),
    );
    await expectLater(
      repo.estimate(Place.pickup, Place.pickup),
      throwsA(isA<AppFailure>()),
    );
    final fare = await repo.estimate(Place.pickup, Place.destination);
    expect(fare.km, inExclusiveRange(1, 2));
    expect(fare.vehicleType, VehicleType.car4);
    expect(fare.fare, 25000);
    final motorbike = await repo.estimate(
      Place.pickup,
      Place.destination,
      vehicleType: VehicleType.motorbike,
    );
    final car7 = await repo.estimate(
      Place.pickup,
      Place.destination,
      vehicleType: VehicleType.car7,
    );
    expect(motorbike.fare, 17000);
    expect(car7.fare, 31000);
  });
  test('FR-05/07: không đặt hai chuyến, hủy trong lúc tìm', () async {
    await repo.login('ha@brag.demo', 'Brag@123');
    final r = await repo.book(Place.pickup, Place.destination);
    await expectLater(
      repo.book(Place.pickup, Place.destination),
      throwsA(isA<AppFailure>()),
    );
    await repo.cancel(r.id);
    expect(repo.rides.first.status, RideStatus.cancelled);
  });
  test(
    'FR-10/11: hạn 15 giây không được gia hạn bởi login, nhận muộn bị từ chối',
    () async {
      await repo.login('ha@brag.demo', 'Brag@123');
      final r = await repo.book(Place.pickup, Place.destination);
      final deadline = r.expiresAt;
      await repo.login('tuan@brag.demo', 'Brag@123');
      expect(repo.rides.first.expiresAt, deadline);
      clock = clock.add(const Duration(seconds: 15));
      await expectLater(repo.respond(r.id, true), throwsA(isA<AppFailure>()));
    },
  );
  test('FR-11/17: từ chối, hết ứng viên thì hủy; không nhận lại', () async {
    await repo.login('ha@brag.demo', 'Brag@123');
    final r = await repo.book(Place.pickup, Place.destination);
    await repo.login('tuan@brag.demo', 'Brag@123');
    await repo.respond(r.id, false);
    expect(repo.rides.first.status, RideStatus.cancelled);
    await expectLater(repo.respond(r.id, true), throwsA(isA<AppFailure>()));
  });
  test(
    'FR-05–12: luồng đặt, nhận, đến, đón, hoàn thành và cấm hủy sau đến',
    () async {
      await repo.login('ha@brag.demo', 'Brag@123');
      final r = await repo.book(Place.pickup, Place.destination);
      await repo.login('tuan@brag.demo', 'Brag@123');
      await repo.respond(r.id, true);
      await expectLater(repo.respond(r.id, true), throwsA(isA<AppFailure>()));
      await repo.advance(r.id);
      expect(repo.rides.first.status, RideStatus.arrived);
      await repo.login('ha@brag.demo', 'Brag@123');
      await expectLater(repo.cancel(r.id), throwsA(isA<AppFailure>()));
      await repo.login('tuan@brag.demo', 'Brag@123');
      await repo.advance(r.id);
      await repo.advance(r.id);
      expect(repo.rides.first.status, RideStatus.completed);
      await expectLater(repo.advance(r.id), throwsA(isA<AppFailure>()));
    },
  );
}
