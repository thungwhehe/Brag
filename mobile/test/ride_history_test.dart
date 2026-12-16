import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/brag_repository.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 25 finished rides, served 20 to a page like the backend; the first
/// request can fail to show the retry.
class HistoryRepository extends MockBragRepository {
  HistoryRepository({this.failFirst = false, this.count = 25})
    : super(
        store: MemorySessionStore(),
        delay: Duration.zero,
        seedDriverOffer: false,
      );
  bool failFirst;
  final int count;
  final requested = <int>[];

  Ride ride(int i) => Ride(
    id: 'H$i',
    passengerId: currentUser!.id,
    driverId: i == 0 ? null : 'd1',
    pickup: Place('Đón $i', 21, 105),
    destination: Place('Đến $i', 21.01, 105.01),
    estimate: FareEstimate(
      3,
      30000 + i,
      vehicleType: VehicleType.motorbike,
      surge: i == 1 ? 1.5 : 1,
    ),
    createdAt: DateTime(2026, 12, 15, 9).subtract(Duration(hours: i)),
    status: i == 0 ? RideStatus.cancelled : RideStatus.completed,
  );

  @override
  Future<RideHistoryPage> rideHistory({int page = 0}) async {
    requested.add(page);
    if (failFirst) {
      failFirst = false;
      throw const AppFailure('Không kết nối được máy chủ.');
    }
    final all = [for (var i = 0; i < count; i++) ride(i)];
    final start = page * 20;
    return (
      rides: all.skip(start).take(20).toList(),
      hasMore: start + 20 < all.length,
    );
  }
}

Future<ProviderContainer> open(WidgetTester tester, BragRepository repo) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await repo.login('ha@brag.demo', 'Brag@123');
  final container = ProviderContainer(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      mapTilesProvider.overrideWithValue(false),
    ],
  );
  addTearDown(container.dispose);
  container.read(sessionProvider.notifier).restore(repo.currentUser);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const BragApp()),
  );
  await tester.pumpAndSettle();
  // From the account sheet on the passenger's map.
  await tester.tap(find.byTooltip('Tài khoản'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Chuyến đi của tôi'));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('FR-03: passengers page through their ride history', (
    tester,
  ) async {
    final repo = HistoryRepository();
    await open(tester, repo);
    expect(find.text('Chuyến đi của tôi'), findsOneWidget);
    expect(find.text('Đã hủy'), findsOneWidget);
    expect(find.text('Đón 0'), findsOneWidget);
    expect(find.textContaining('Gồm giá cao điểm ×1,5'), findsOneWidget);
    expect(find.text('Đón 24'), findsNothing);

    final more = find.text('Xem thêm');
    await tester.scrollUntilVisible(more, 400);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(repo.requested, [0, 1]);
    await tester.scrollUntilVisible(find.text('Đón 24'), 400);
    expect(find.text('Đón 24'), findsOneWidget);
    expect(find.text('Xem thêm'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('history shows a retry after an error and an empty state', (
    tester,
  ) async {
    final repo = HistoryRepository(failFirst: true, count: 0);
    await open(tester, repo);
    expect(find.text('Không tải được chuyến đi'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có chuyến đi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('the mock serves the passenger own rides, newest first', () async {
    final repo = MockBragRepository(
      store: MemorySessionStore(),
      delay: Duration.zero,
      seedDriverOffer: false,
    );
    addTearDown(repo.dispose);
    await repo.login('ha@brag.demo', 'Brag@123');
    final booked = await repo.book(Place.pickup, Place.destination);
    final page = await repo.rideHistory();
    expect(page.rides.first.id, booked.id);
    expect(
      page.rides.every((r) => r.passengerId == repo.currentUser!.id),
      isTrue,
    );
    for (var i = 1; i < page.rides.length; i++) {
      expect(
        page.rides[i - 1].createdAt.isBefore(page.rides[i].createdAt),
        isFalse,
      );
    }
  });
}
