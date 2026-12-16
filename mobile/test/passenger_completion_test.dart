import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:bragapp/core/ui/widgets.dart' show ActionButton;
import 'package:bragapp/features/passenger/passenger_screens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';

import 'driver_location_test.dart' show FakeGps;

void main() {
  testWidgets(
    'completing a ride opens an empty booking even with GPS enabled',
    (tester) async {
      final previous = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = FakeGps();
      addTearDown(() => GeolocatorPlatform.instance = previous);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = MockBragRepository(
        delay: Duration.zero,
        seedDriverOffer: false,
        simulateLocation: false,
      );
      final passenger = await repo.login('ha@brag.demo', 'Brag@123');
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          mapTilesProvider.overrideWithValue(false),
        ],
      );
      container.read(sessionProvider.notifier).restore(passenger);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const BragApp()),
      );
      await tester.pumpAndSettle();
      RideMap map() => tester.widget<RideMap>(find.byType(RideMap));
      // GPS still selects a pickup on the first visit.
      expect(find.text('Bạn muốn đi đâu?'), findsOneWidget);
      map().onTap!(const Place('Điểm đến cũ', 21.025, 105.83));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận điểm đến'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đặt xe'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      final id = repo.rides.first.id;
      expect(find.byType(PassengerRide), findsOneWidget);

      // The mock driver updates the ride while the app stays in the passenger session.
      await repo.login('tuan@brag.demo', 'Brag@123');
      await repo.respond(id, true);
      await repo.advance(id);
      await repo.advance(id);
      await repo.login('ha@brag.demo', 'Brag@123');
      await tester.pumpAndSettle();
      expect(repo.rides.first.status, RideStatus.inProgress);
      expect(find.byType(PassengerRide), findsOneWidget);
      await repo.login('tuan@brag.demo', 'Brag@123');
      await repo.advance(id);
      await repo.login('ha@brag.demo', 'Brag@123');
      await tester.pumpAndSettle();

      expect(container.read(routerProvider).state.uri.path, '/passenger');
      expect(find.byType(PassengerRide), findsNothing);
      expect(find.text('Bạn muốn được đón ở đâu?'), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
      expect(map().focus, isNull);
      expect(map().showPickup, isFalse);
      expect(map().showDestination, isFalse);
      expect(map().showRoute, isFalse);
      expect(map().scene.plan, isNull);
      expect(find.text('Điểm đến cũ'), findsNothing);
      expect(
        tester
            .widget<ActionButton>(
              find.widgetWithText(ActionButton, 'Xác nhận điểm đón'),
            )
            .onPressed,
        isNull,
      );

      // A later refresh must not clear the passenger's new selection.
      map().onTap!(const Place('Điểm đón mới', 21.05, 105.84));
      await tester.pumpAndSettle();
      await repo.markAllNotificationsRead();
      await tester.pumpAndSettle();
      expect(map().focus?.lat, 21.05);
      await tester.tap(find.text('Xác nhận điểm đón'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn muốn đi đâu?'), findsOneWidget);
      expect(map().focus, isNull);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
      expect(repo.rides.first.status, RideStatus.completed);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      repo.dispose();
    },
  );
}
