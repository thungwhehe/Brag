import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/ride_map.dart';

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
      expect(find.text('Bạn muốn đi đâu?'), findsOneWidget);
      tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.pickup);
      await tester.pump();
      await tapText('Xác nhận điểm đón');
      tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.destination);
      await tester.pump();
      await tapText('Xác nhận điểm đến');
      await tapText('Xem cước ước tính');
      expect(find.text('Xác nhận chuyến đi'), findsOneWidget);
      await tapText('Tìm tài xế');
      expect(find.text('Đang tìm tài xế'), findsOneWidget);
      expect(repo.rides.first.status, RideStatus.dispatching);
      await tester.tap(find.byTooltip('Đăng xuất'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tapText('Xác nhận');
      await login('tuan@brag.demo');
      expect(find.text('Lời mời chuyến mới'), findsOneWidget);
      await tapText('Nhận cuốc');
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
      }
      expect(repo.rides.first.status, RideStatus.completed);
      expect(find.text('Chưa có lời mời mới'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      repo.dispose();
    },
  );
}
