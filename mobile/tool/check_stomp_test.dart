// Run explicitly against an isolated Spring database with the demo seed.
// This scenario creates real rides. Regular polling stays off so missing
// STOMP deliveries cannot be hidden by a successful REST refresh.
@TestOn('vm')
library;

import 'package:bragapp/core/data/api_brag_repository.dart';
import 'package:bragapp/core/data/dispatch_connection.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> waitFor(ApiBragRepository repo, bool Function() ready) async {
  if (!ready()) {
    await repo.changes
        .firstWhere((_) => ready())
        .timeout(const Duration(seconds: 5));
  }
}

void main() {
  const baseUrl = String.fromEnvironment('BRAG_API_URL');

  Future<ApiBragRepository> login(String user) async {
    final repo = ApiBragRepository(
      baseUrl: baseUrl,
      store: MemorySessionStore(),
      connection: DispatchConnection(),
      pollInterval: null,
    );
    addTearDown(repo.dispose);
    await repo.login('$user@brag.local', 'Brag@123');
    await waitFor(repo, () => repo.realtimeConnected);
    return repo;
  }

  test(
    'Spring STOMP: offer, cancellation and full ride on two sessions',
    () async {
      final passenger = await login('khach1');
      final driver = await login('taixe1');
      const pickup = Place('Điểm đón', 21.02299, 105.843);
      Future<String> book() async {
        final ride = await passenger.book(pickup, Place.destination);
        await waitFor(
          driver,
          () => driver.rides.any(
            (r) => r.id == ride.id && r.offeredTo == driver.currentUser!.id,
          ),
        );
        await waitFor(
          passenger,
          () => passenger.rides.any(
            (r) => r.id == ride.id && r.status == RideStatus.dispatching,
          ),
        );
        return ride.id;
      }

      final cancelled = await book();
      await passenger.cancel(cancelled);
      await waitFor(driver, () => !driver.rides.any((r) => r.id == cancelled));

      final id = await book();
      final unread = passenger.unreadCount;
      await driver.respond(id, true);
      for (final status in [
        RideStatus.accepted,
        RideStatus.arrived,
        RideStatus.inProgress,
        RideStatus.completed,
      ]) {
        if (status != RideStatus.accepted) await driver.advance(id);
        await waitFor(
          passenger,
          () => passenger.rides.any(
            (r) =>
                r.id == id &&
                r.status == status &&
                r.driverId == driver.currentUser!.id,
          ),
        );
      }
      await waitFor(passenger, () => passenger.unreadCount > unread);
      // Notification centre (FR-30) against the real REST endpoints.
      await passenger.loadNotifications();
      expect(passenger.notifications.first.type, 'RIDE_COMPLETED');
      expect(passenger.notifications.first.rideId, id);
      await passenger.markNotificationRead(passenger.notifications.first.id);
      expect(passenger.notifications.first.read, isTrue);
      await passenger.markAllNotificationsRead();
      await passenger.loadNotifications();
      expect(passenger.unreadCount, 0);
      expect(passenger.notifications.every((n) => n.read), isTrue);
      await driver.logout();
      await passenger.logout();
    },
    skip: baseUrl.isEmpty
        ? 'Set BRAG_API_URL to an isolated seeded backend.'
        : false,
  );
}
