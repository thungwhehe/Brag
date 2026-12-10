import 'dart:async';

import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:bragapp/core/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [360.0, 768.0, 1280.0]) {
    testWidgets(
      'Route editing and fixed action at ${width.toInt()}px, 160% text',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final repo = MockBragRepository(
          store: MemorySessionStore(),
          delay: Duration.zero,
          seedDriverOffer: false,
        );
        await repo.login('ha@brag.demo', 'Brag@123');
        final container = ProviderContainer(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            mapTilesProvider.overrideWithValue(false),
          ],
        );
        container.read(sessionProvider.notifier).restore(repo.currentUser);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const BragApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.text('Xác nhận điểm đón')).bottom,
          lessThan(900),
        );
        tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.pickup);
        await tester.pump();
        await tester.tap(find.text('Xác nhận điểm đón'));
        await tester.pumpAndSettle();
        expect(find.text('Bạn muốn đi đâu?'), findsOneWidget);
        const chosen = Place('Điểm đến mới', 21.03, 105.85);
        tester.widget<RideMap>(find.byType(RideMap)).onTap!(chosen);
        await tester.pump();
        expect(
          tester.getRect(find.text('Xác nhận điểm đến')).bottom,
          lessThan(900),
        );
        await tester.tap(find.text('Xác nhận điểm đến'));
        await tester.pumpAndSettle();
        final swap = find.byTooltip('Đổi điểm đón và điểm đến');
        await tester.ensureVisible(swap);
        await tester.pumpAndSettle();
        await tester.tap(swap);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<RoutePointButton>(find.byType(RoutePointButton).first)
              .place,
          chosen,
        );
        final book = find.textContaining(RegExp(r'^Đặt Ô tô 4 chỗ · '));
        expect(tester.getRect(book).bottom, lessThan(900));
        await tester.tap(book);
        // The searching screen animates, so it never settles.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Đang tìm tài xế'), findsOneWidget);
        expect(find.text(chosen.label), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        container.dispose();
        repo.dispose();
      },
    );
  }
  testWidgets(
    'Pending actions block duplicate requests and recover after failure',
    (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActionButton(
              label: 'Gửi yêu cầu',
              onPressed: () async {
                calls++;
                await pending.future;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Gửi yêu cầu'));
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(calls, 1);
      pending.completeError(const AppFailure('Không có kết nối. Thử lại.'));
      await tester.pump();
      expect(find.text('Không có kết nối. Thử lại.'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
    },
  );
}
