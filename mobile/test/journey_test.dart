import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/driver/driver_location.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:bragapp/core/ui/widgets.dart';

void main() {
  testWidgets(
    'TV5-E2E-01: khách đặt → đổi phiên tài xế → nhận → đến → đón → hoàn thành',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = MockBragRepository(
        store: MemorySessionStore(),
        delay: Duration.zero,
        seedDriverOffer: false,
      );
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          mapTilesProvider.overrideWithValue(false),
          driverSimulationProvider.overrideWithValue(true),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const BragApp()),
      );
      await tester.pump();
      Future<void> tapText(String text) async {
        final target = find.text(text).last;
        await tester.ensureVisible(target);
        await tester.pump();
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        await tester.pump();
      }

      Future<void> login(String email) async {
        await tester.enterText(find.byType(TextFormField).at(0), email);
        await tester.enterText(find.byType(TextFormField).at(1), 'Brag@123');
        await tapText('Đăng nhập');
      }

      await login('ha@brag.demo');
      // No GPS in tests, so the passenger chooses the pickup first.
      expect(find.text('Bạn muốn được đón ở đâu?'), findsOneWidget);
      tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.pickup);
      await tester.pump();
      await tapText('Xác nhận điểm đón');
      tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.destination);
      await tester.pump();
      await tapText('Xác nhận điểm đến');
      expect(find.text('Ô tô 4 chỗ'), findsOneWidget);
      expect(find.text('Ô tô 7 chỗ'), findsOneWidget);
      await tapText('Xe máy');
      tester.widget<RideMap>(find.byType(RideMap)).onRouteLoaded!(
        GoongRoute(points: [], distanceMeters: 4500, durationSeconds: 660),
      );
      await tester.pump();
      expect(find.text('11 phút'), findsOneWidget);
      expect(find.text('4,5 km'), findsOneWidget);
      expect(find.text('Dự kiến đến'), findsOneWidget);
      // Every vehicle shows its price; booking happens from the same sheet.
      expect(find.textContaining(RegExp(r'^[0-9.]+ đ$')), findsNWidgets(3));
      final book = find.text('Đặt xe');
      expect(book, findsOneWidget);
      await tester.tap(book);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('Đang tìm tài xế'), findsOneWidget);
      // The sheet starts low, but cancelling is always in reach.
      expect(find.text('Hủy tìm xe').hitTestable(), findsOneWidget);
      expect(find.text('Cước ước tính · Xe máy'), findsOneWidget);
      expect(find.byType(FareCard), findsOneWidget);
      // Until route data arrives, only show the search status.
      expect(find.text('Chờ giờ đón'), findsNothing);
      expect(find.text('Đến nơi dự kiến'), findsNothing);
      tester.widget<RideMap>(find.byType(RideMap)).onRouteLoaded!(
        GoongRoute(points: [], distanceMeters: 4500, durationSeconds: 660),
      );
      await tester.pump();
      // No driver yet: no pickup time to give, and no drop-off time instead.
      expect(find.text('Đến nơi dự kiến'), findsNothing);
      expect(find.text('11 phút sau khi đón'), findsNothing);
      expect(find.text('Cước ước tính · Xe máy'), findsOneWidget);
      expect(find.textContaining('Khoảng cách ước tính'), findsNothing);
      expect(find.textContaining('Khoảng cách tính theo tọa độ'), findsNothing);
      // The sheet gives the trip time: no duration chip over the map.
      expect(
        tester.widget<RideMap>(find.byType(RideMap)).showRouteEstimate,
        isFalse,
      );
      expect(repo.rides.first.status, RideStatus.dispatching);
      expect(repo.rides.first.estimate.vehicleType, VehicleType.motorbike);
      expect(
        repo.account(repo.rides.first.offeredTo!)?.email,
        'khoa@brag.demo',
      );
      await tester.tap(find.byTooltip('Tài khoản'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tapText('Đăng xuất');
      await tapText('Xác nhận');
      await login('khoa@brag.demo');
      expect(find.text('Lời mời chuyến mới'), findsOneWidget);
      expect(tester.widget<RideMap>(find.byType(RideMap)).showRoute, isTrue);
      await tapText('Nhận cuốc');
      expect(repo.rides.first.status, RideStatus.accepted);
      Future<RideMap> driverMap() async {
        final map = find.byType(RideMap);
        if (map.evaluate().isEmpty) {
          await tester.scrollUntilVisible(map, -300);
        }
        return tester.widget<RideMap>(map);
      }

      expect((await driverMap()).onTap, isNull);
      await tapText('Mô phỏng vị trí');
      (await driverMap()).onTap!(
        const Place('Chọn vị trí thử', 21.006, 105.843),
      );
      await tester.pump();
      expect((await driverMap()).driver?.lat, 21.006);
      expect(repo.rides.first.driverPosition?.lat, 21.006);
      expect(repo.rides.first.driverPosition?.lng, 105.843);
      expect(repo.rides.first.status, RideStatus.accepted);
      expect(
        find.text('Đã đến điểm đón'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join(' | '),
      );
      for (final label in [
        'Đã đến điểm đón',
        'Đã đón khách',
        'Hoàn thành chuyến',
      ]) {
        await tapText(label);
        await tapText('Xác nhận');
        if (label == 'Đã đón khách') {
          (await driverMap()).onTap!(
            const Place('Chọn điểm tiếp theo', 21.015, 105.844),
          );
          // Sent once the previous fix is minSendInterval old (NFR-08).
          await tester.pump(minSendInterval);
          expect(repo.rides.first.driverPosition?.lat, 21.015);
          expect(repo.rides.first.status, RideStatus.inProgress);
        }
      }
      expect(repo.rides.first.status, RideStatus.completed);
      expect(find.text('Chưa có lời mời mới'), findsOneWidget);
      final waiting = await driverMap();
      expect(waiting.showRoute, isFalse);
      expect(waiting.showPickup, isFalse);
      expect(waiting.showDestination, isFalse);
      expect(waiting.showRouteEstimate, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      repo.dispose();
    },
  );
}
