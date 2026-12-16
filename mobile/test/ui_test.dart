import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:bragapp/core/ui/vehicle_art.dart';
import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/features/driver/driver_screens.dart';

class _PickupRoute extends GoongService {
  _PickupRoute() : super(apiKey: 'test');

  @override
  Future<GoongRoute> route(
    Place from,
    Place to, {
    VehicleType vehicleType = VehicleType.car4,
  }) async => GoongRoute(points: [], distanceMeters: 900, durationSeconds: 180);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final name in ['Regular', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/BeVietnamPro-$name.ttf'));
    }
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (var screen = 1; screen <= 14; screen++) {
    testWidgets(
      'S${screen.toString().padLeft(2, '0')}: renders Vietnamese screen at 390px',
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
            if (screen == 6)
              goongProvider.overrideWith((ref) {
                final service = _PickupRoute();
                ref.onDispose(service.dispose);
                return service;
              }),
            mapTilesProvider.overrideWithValue(false),
          ],
        );
        String route = '/login';
        Object? extra;
        if (screen == 2) route = '/register';
        if (screen >= 3 && screen <= 6) {
          await repo.login('ha@brag.demo', 'Brag@123');
          route = '/passenger';
          if (screen >= 5) {
            final ride = await repo.book(Place.pickup, Place.destination);
            route = '/passenger/ride/${ride.id}';
            if (screen == 6) {
              await repo.login('tuan@brag.demo', 'Brag@123');
              await repo.respond(ride.id, true);
              await repo.login('ha@brag.demo', 'Brag@123');
            }
          }
        }
        if (screen >= 7 && screen <= 9) {
          if (screen >= 8) {
            await repo.login('ha@brag.demo', 'Brag@123');
            await repo.book(Place.pickup, Place.destination);
          }
          await repo.login('tuan@brag.demo', 'Brag@123');
          route = '/driver';
          if (screen == 9) await repo.respond(repo.rides.first.id, true);
        }
        if (screen >= 10) {
          await repo.login('admin@brag.demo', 'Brag@123');
          route = switch (screen) {
            11 => '/admin/accounts/create',
            12 => '/admin/accounts/d2',
            13 => '/admin/rides',
            14 => '/admin/rides/BRG-001',
            _ => '/admin/accounts',
          };
        }
        container.read(sessionProvider.notifier).restore(repo.currentUser);
        container.read(routerProvider).go(route, extra: extra);
        final boundaryKey = GlobalKey();
        final name = 'S${screen.toString().padLeft(2, '0')}';
        Future<void> capture(String filename, {double ratio = 2}) async {
          if (!const bool.fromEnvironment('CAPTURE_UI')) return;
          await tester.runAsync(() async {
            const dir = String.fromEnvironment(
              'CAPTURE_DIR',
              defaultValue: '../design/stitch/flutter',
            );
            final boundary =
                boundaryKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: ratio);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('$dir/$filename.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: RepaintBoundary(key: boundaryKey, child: const BragApp()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        if (screen == 3 || screen == 4) await tester.pumpAndSettle();
        if (screen == 4) {
          for (final (place, action) in [
            (Place.pickup, 'Xác nhận điểm đón'),
            (Place.destination, 'Xác nhận điểm đến'),
          ]) {
            tester.widget<RideMap>(find.byType(RideMap)).onTap!(place);
            await tester.pump();
            await tester.tap(find.text(action));
            await tester.pumpAndSettle();
            if (place == Place.pickup) await capture('S03-destination');
          }
          tester.widget<RideMap>(find.byType(RideMap)).onRouteLoaded!(
            GoongRoute(points: [], distanceMeters: 4500, durationSeconds: 660),
          );
          await tester.pumpAndSettle();
          expect(find.byType(VehicleArt), findsNWidgets(3));
          expect(find.text('Ô tô 7 chỗ').hitTestable(), findsOneWidget);
        }
        if (screen == 6) {
          expect(find.text('Chờ vị trí tài xế'), findsOneWidget);
          expect(find.text('Chờ giờ đón'), findsNothing);
          expect(find.text('30A-123.45').hitTestable(), findsOneWidget);
          expect(find.text('Nhắn tin').hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await capture(name);
        if (screen == 6) {
          await repo.login('tuan@brag.demo', 'Brag@123');
          await repo.updateLocation(const Place('Tài xế', 21.01, 105.84));
          await repo.login('ha@brag.demo', 'Brag@123');
          await tester.pumpAndSettle();
          expect(find.text('Tài xế đến trong 3 phút'), findsOneWidget);
          expect(find.text('Chờ vị trí tài xế'), findsNothing);
          await capture('S06-eta');
          await tester.drag(
            find.text('Tài xế đến trong 3 phút'),
            const Offset(0, -310),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Chi tiết hành trình').hitTestable());
          await tester.pumpAndSettle();
          expect(find.text(Place.destination.label), findsOneWidget);
          await capture('S06-details');
        }
        if (const bool.fromEnvironment('CAPTURE_UI') &&
            (screen == 3 || screen == 10)) {
          for (final width in [360.0, 1280.0]) {
            tester.view.physicalSize = Size(width, 900);
            tester.platformDispatcher.textScaleFactorTestValue = width == 360
                ? 1.6
                : 1;
            await tester.pump();
            await capture('$name-${width.toInt()}', ratio: 1);
          }
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          tester.view.physicalSize = const Size(390, 844);
          await tester.pump();
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        container.dispose();
        repo.dispose();
      },
    );
  }
  testWidgets('FR-01: hành khách không vào được Admin bằng URL', (
    tester,
  ) async {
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
      UncontrolledProviderScope(container: container, child: const BragApp()),
    );
    await tester.pump();
    container.read(routerProvider).go('/admin/accounts');
    await tester.pump();
    expect(
      container.read(routerProvider).routeInformationProvider.value.uri.path,
      '/passenger',
    );
    expect(find.text('Quản lý tài khoản'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    repo.dispose();
  });
  testWidgets('FR-10: hết 15 giây thì nút nhận bị vô hiệu hóa', (tester) async {
    var now = DateTime(2026, 10, 24, 9);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OfferCountdown(
            expiresAt: now.add(const Duration(seconds: 15)),
            clock: () => now,
            onAccept: () async {},
          ),
        ),
      ),
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    now = now.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Lời mời đã hết hạn'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
  });
  for (final width in [360.0, 768.0, 1280.0]) {
    testWidgets('Responsive ${width.toInt()}px và phóng chữ 160%', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
        UncontrolledProviderScope(
          container: container,
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 900),
              textScaler: const TextScaler.linear(1.6),
            ),
            child: const BragApp(),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await repo.login('admin@brag.demo', 'Brag@123');
      container.read(sessionProvider.notifier).restore(repo.currentUser);
      await tester.pump();
      await tester.pump();
      container.read(routerProvider).go('/admin/accounts/d2');
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      repo.dispose();
    });
  }
}
