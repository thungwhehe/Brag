import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/ui/widgets.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/carpool/carpool_repository.dart';
import 'package:bragapp/features/carpool/carpool_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'carpool_ui_test.dart' show FakeCarpool;

/// Carpool (TV4) must stay reachable from the login screen and from the
/// passenger and driver home screens.
void main() {
  Future<ProviderContainer> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(
          MockBragRepository(
            store: MemorySessionStore(),
            delay: Duration.zero,
            seedDriverOffer: false,
          ),
        ),
        mapTilesProvider.overrideWithValue(false),
        carpoolRepositoryProvider.overrideWithValue(
          FakeCarpool()..account = null,
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const BragApp()),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> login(WidgetTester tester, String email) async {
    await tester.enterText(find.byType(TextFormField).at(0), email);
    await tester.enterText(find.byType(TextFormField).at(1), 'Brag@123');
    await tap(tester, find.widgetWithText(FilledButton, 'Đăng nhập'));
  }

  void expectCarpool(ProviderContainer container) {
    expect(container.read(routerProvider).state.uri.path, '/carpool');
    expect(find.byType(CarpoolHome), findsOneWidget);
  }

  testWidgets('login screen opens carpool', (tester) async {
    final container = await start(tester);
    await tap(tester, find.text('Đi xe ghép'));
    expectCarpool(container);
  });

  testWidgets('passenger home opens carpool', (tester) async {
    final container = await start(tester);
    await login(tester, 'ha@brag.demo');
    expect(find.text('Bạn muốn được đón ở đâu?'), findsOneWidget);
    await tap(tester, find.widgetWithText(CarpoolShortcut, 'Đi xe ghép'));
    expectCarpool(container);
  });

  testWidgets('destination step keeps carpool within reach', (tester) async {
    final container = await start(tester);
    await login(tester, 'ha@brag.demo');
    expect(find.byTooltip('Xóa địa chỉ'), findsNothing);
    tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.pickup);
    await tester.pump();
    await tap(tester, find.text('Xác nhận điểm đón'));
    expect(find.text('Bạn muốn đi đâu?'), findsOneWidget);
    final shortcut = find.text('Đi xe ghép').hitTestable();
    expect(shortcut, findsOneWidget);
    await tap(tester, shortcut);
    expectCarpool(container);
  });

  testWidgets('driver home opens carpool', (tester) async {
    final container = await start(tester);
    await login(tester, 'khoa@brag.demo');
    expect(container.read(routerProvider).state.uri.path, '/driver');
    await tap(tester, find.widgetWithText(CarpoolShortcut, 'Xe ghép'));
    expectCarpool(container);
  });
}
