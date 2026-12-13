import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/notifications/notifications_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

MockBragRepository mock() => MockBragRepository(
  store: MemorySessionStore(),
  delay: Duration.zero,
  seedDriverOffer: false,
  simulateLocation: false,
);

/// Passenger books, driver accepts and finishes the ride.
Future<String> completedRide(MockBragRepository repo) async {
  await repo.login('ha@brag.demo', 'Brag@123');
  final ride = await repo.book(Place.pickup, Place.destination);
  await repo.login('tuan@brag.demo', 'Brag@123');
  await repo.respond(ride.id, true);
  for (var i = 0; i < 3; i++) {
    await repo.advance(ride.id);
  }
  return ride.id;
}

void main() {
  test(
    'mock notifies the passenger through the ride, like the backend',
    () async {
      final repo = mock();
      final rideId = await completedRide(repo);
      // The driver is told nothing about a ride they finish themselves.
      expect(repo.notifications, isEmpty);
      await repo.login('ha@brag.demo', 'Brag@123');
      expect(repo.notifications.map((n) => n.type), [
        'RIDE_COMPLETED',
        'RIDE_DRIVER_ARRIVED',
        'RIDE_ACCEPTED',
      ]);
      expect(repo.notifications.every((n) => n.rideId == rideId), isTrue);
      expect(
        repo.notifications.last.body,
        'Tài xế Nguyễn Minh Tuấn (30A-123.45) đang tới điểm đón.',
      );
      expect(repo.unreadCount, 3);
      await repo.markNotificationRead(repo.notifications.first.id);
      expect(repo.unreadCount, 2);
      expect(repo.notifications.first.read, isTrue);
      await repo.markAllNotificationsRead();
      expect(repo.unreadCount, 0);
    },
  );

  test(
    'mock tells the driver when the passenger cancels and when approved',
    () async {
      final repo = mock();
      await repo.login('ha@brag.demo', 'Brag@123');
      final ride = await repo.book(Place.pickup, Place.destination);
      await repo.login('tuan@brag.demo', 'Brag@123');
      await repo.respond(ride.id, true);
      await repo.login('ha@brag.demo', 'Brag@123');
      await repo.cancel(ride.id);
      await repo.login('tuan@brag.demo', 'Brag@123');
      expect(repo.notifications.single.title, 'Khách đã hủy chuyến');
      // Another user's notification cannot be marked from this session.
      final id = repo.notifications.single.id;
      await repo.login('ha@brag.demo', 'Brag@123');
      expect(() => repo.markNotificationRead(id), throwsA(isA<AppFailure>()));
      await repo.login('admin@brag.demo', 'Brag@123');
      await repo.approve('d2');
      await repo.approve('d2'); // Approving twice notifies once.
      await repo.login('nam@brag.demo', 'Brag@123');
      expect(repo.notifications.single.type, 'DRIVER_APPROVED');
    },
  );

  test('timeAgo reads naturally in Vietnamese', () {
    final now = DateTime(2026, 12, 13, 15);
    expect(timeAgo(now.subtract(const Duration(seconds: 20)), now), 'Vừa xong');
    expect(
      timeAgo(now.subtract(const Duration(minutes: 5)), now),
      '5 phút trước',
    );
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now), '3 giờ trước');
    expect(timeAgo(DateTime(2026, 12, 10, 8, 5), now), '10/12/2026 · 08:05');
  });

  testWidgets('bell shows unread count and opens the notification centre', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = mock();
    await completedRide(repo);
    final user = await repo.login('ha@brag.demo', 'Brag@123');
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        mapTilesProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    container.read(sessionProvider.notifier).restore(user);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const BragApp()),
    );
    await tester.pumpAndSettle();

    final bell = find.byTooltip('Thông báo, 3 chưa đọc');
    expect(bell, findsOneWidget);
    await tester.tap(bell);
    await tester.pumpAndSettle();

    expect(find.text('3 thông báo chưa đọc'), findsOneWidget);
    expect(find.text('Chuyến đi đã hoàn thành'), findsOneWidget);
    expect(find.text('Tài xế đã nhận chuyến'), findsOneWidget);
    // A finished ride has no screen to open: tapping only marks it read.
    await tester.tap(find.text('Chuyến đi đã hoàn thành'));
    await tester.pumpAndSettle();
    expect(find.text('2 thông báo chưa đọc'), findsOneWidget);
    expect(find.byType(NotificationsScreen), findsOneWidget);

    await tester.tap(find.text('Đánh dấu đã đọc tất cả'));
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa đọc'), findsNothing);
    expect(repo.unreadCount, 0);

    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Thông báo'), findsOneWidget);
  });

  testWidgets('an empty notification centre explains what will appear', (
    tester,
  ) async {
    final repo = mock();
    final user = await repo.login('tuan@brag.demo', 'Brag@123');
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        mapTilesProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    container.read(sessionProvider.notifier).restore(user);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const BragApp()),
    );
    container.read(routerProvider).go('/driver/notifications');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có thông báo'), findsOneWidget);
  });
}
