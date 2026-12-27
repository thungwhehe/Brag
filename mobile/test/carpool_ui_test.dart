import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/theme.dart';
import 'package:bragapp/features/carpool/carpool_repository.dart';
import 'package:bragapp/features/carpool/carpool_screens.dart';

import 'carpool_repository_test.dart' show tripJson, bookingJson;

class FakeCarpool extends CarpoolRepository {
  FakeCarpool({AppRole role = AppRole.passenger})
    : available = role == AppRole.driver ? 2 : 3,
      account = Account(
        id: role == AppRole.driver ? '5' : '2',
        name: role == AppRole.driver ? 'Tài xế Một' : 'Khách Một',
        email: 'test@brag.local',
        phone: '0900000002',
        role: role,
        approved: true,
      );
  Account? account;
  String status = 'OPEN', bookingStatus = 'CONFIRMED';
  bool fail = false;
  int booked = 0;
  int available;
  CarpoolFailure? bookingFailure;
  @override
  Account? get user => account;
  @override
  Stream<int> get changes => const Stream.empty();
  @override
  Future<void> restore() async {}
  @override
  Future<void> login(String email, String password) async {}
  @override
  Future<void> logout() async {
    account = null;
  }

  @override
  Future<CarpoolPage<CarpoolTrip>> trips({
    int page = 0,
    String from = '',
    String to = '',
    bool mine = false,
  }) async {
    if (fail) {
      throw const CarpoolFailure(
        'Mất kết nối. Vui lòng thử lại.',
        'NETWORK_ERROR',
      );
    }
    return CarpoolPage(
      [if (status == 'OPEN' || mine) await detail(3)],
      page,
      1,
    );
  }

  @override
  Future<CarpoolPage<CarpoolBooking>> myBookings({int page = 0}) async =>
      CarpoolPage([CarpoolBooking.fromJson(bookingJson())], page, 1);
  @override
  Future<CarpoolTrip> detail(int id) async {
    // A real refresh takes at least one frame and disposes the action button.
    if (booked > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return CarpoolTrip.fromJson(
      tripJson(status: status)..['availableSeats'] = available,
    );
  }

  @override
  Future<CarpoolTrip> create(
    Place from,
    Place to,
    DateTime departure,
    int seats,
    int price,
  ) async => detail(3);
  @override
  Future<CarpoolBooking> book(int id, int seats, Place pickup) async {
    booked++;
    if (bookingFailure case final failure?) throw failure;
    available -= seats;
    return CarpoolBooking.fromJson(bookingJson());
  }

  @override
  Future<List<CarpoolBooking>> passengers(int tripId) async => [
    CarpoolBooking.fromJson(bookingJson(status: bookingStatus)),
  ];
  @override
  Future<CarpoolTrip> start(int id) async {
    status = 'IN_PROGRESS';
    return detail(id);
  }

  @override
  Future<CarpoolTrip> complete(int id) async {
    status = 'COMPLETED';
    return detail(id);
  }

  @override
  Future<CarpoolBooking> pickup(int id) async {
    bookingStatus = 'PICKED_UP';
    return CarpoolBooking.fromJson(bookingJson(status: bookingStatus));
  }

  @override
  void dispose() {}
}

void main() {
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
  Future<void> mount(
    WidgetTester tester,
    FakeCarpool repo,
    Widget child,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          carpoolRepositoryProvider.overrideWithValue(repo),
          mapTilesProvider.overrideWithValue(false),
        ],
        child: RepaintBoundary(
          key: const Key('capture'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: bragTheme(),
            home: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).first);
    await tester.pump();
    await tester.tap(find.text(text).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    if (find.byType(AlertDialog).evaluate().isEmpty) {
      await tester.pumpAndSettle();
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('capture')),
      );
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/tv4-screens')..createSync(recursive: true);
      File('${dir.path}/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Finder field(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  testWidgets('carpool sign in and large text on compact phones', (
    tester,
  ) async {
    final repo = FakeCarpool()..account = null;
    await mount(tester, repo, const CarpoolHome());
    await shot(tester, 'carpool-login');
    expect(find.text('Đăng nhập xe ghép').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await mount(tester, FakeCarpool(), const CarpoolHome());
    tester.view.physicalSize = const Size(360, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tap(tester, 'Nội Bài');
    expect(find.text('Chuyến ghép #3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('passenger list, network retry and saved booking navigation', (
    tester,
  ) async {
    final repo = FakeCarpool()..fail = true;
    await mount(tester, repo, const CarpoolHome());
    expect(find.text('Mất kết nối. Vui lòng thử lại.'), findsOneWidget);
    repo.fail = false;
    await tap(tester, 'Thử lại');
    expect(find.text('Bách khoa'), findsOneWidget);
    expect(find.text('Nội Bài'), findsOneWidget);
    expect(find.text('Còn 3/3 chỗ'), findsOneWidget);
    expect(find.text('120.000 đ'), findsOneWidget);
    expect(find.text('mỗi chỗ'), findsOneWidget);
    await shot(tester, 'passenger-list');
    await tap(tester, 'Nội Bài');
    expect(find.text('Chuyến ghép #3'), findsOneWidget);
    await shot(tester, 'passenger-detail');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tap(tester, 'Chỗ đã đặt');
    expect(find.text('Chuyến #3 · 1 chỗ'), findsOneWidget);
    await shot(tester, 'passenger-bookings');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'driver confirms start, pickup and complete, with current state refreshed',
    (tester) async {
      final repo = FakeCarpool(role: AppRole.driver);
      await mount(tester, repo, const CarpoolDetail(id: 3));
      expect(find.text('Hành khách và điểm đón'), findsOneWidget);
      await tap(tester, 'Bắt đầu chuyến');
      await tap(tester, 'Xác nhận');
      expect(repo.status, 'IN_PROGRESS');
      await shot(tester, 'driver-pickups');
      await tap(tester, 'Đã đón Khách Một');
      await tap(tester, 'Xác nhận');
      expect(repo.bookingStatus, 'PICKED_UP');
      await tap(tester, 'Hoàn thành chuyến');
      await tap(tester, 'Xác nhận');
      expect(repo.status, 'COMPLETED');
      expect(find.text('Đã đón Khách Một'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('passenger selects validated pickup and submits one booking', (
    tester,
  ) async {
    final repo = FakeCarpool();
    await mount(tester, repo, const CarpoolDetail(id: 3));
    await tap(tester, 'Chọn điểm đón');
    await tester.enterText(field('Tên điểm / địa chỉ'), 'Cổng trường');
    await tester.enterText(field('Vĩ độ'), '100');
    await tester.enterText(field('Kinh độ'), '105');
    await tap(tester, 'Chọn điểm');
    expect(find.text('Tọa độ từ -90.0 đến 90.0'), findsOneWidget);
    await tester.enterText(field('Vĩ độ'), '21');
    await tap(tester, 'Chọn điểm');
    await tap(tester, 'Xác nhận đặt chỗ');
    await tap(tester, 'Xác nhận');
    expect(find.text('Đặt chỗ thành công'), findsOneWidget);
    await tap(tester, 'Đóng');
    expect(repo.booked, 1);
    expect(find.text('Bạn đã đặt 1 chỗ · Mã #7'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Xác nhận đặt chỗ'),
    );
    expect(button.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
  Future<void> prepareBooking(WidgetTester tester, FakeCarpool repo) async {
    await mount(tester, repo, const CarpoolHome());
    await tap(tester, 'Nội Bài');
    await tap(tester, 'Chọn điểm đón');
    await tester.enterText(field('Tên điểm / địa chỉ'), 'Cổng trường');
    await tester.enterText(field('Vĩ độ'), '21');
    await tester.enterText(field('Kinh độ'), '105');
    await tap(tester, 'Chọn điểm');
  }

  testWidgets(
    '409 NOT_ENOUGH_SEATS keeps pickup and refreshes remaining seats',
    (tester) async {
      final repo = FakeCarpool();
      await prepareBooking(tester, repo);
      // The redesigned booking screen replaces the dropdown with a stepper.
      final addSeat = find.byTooltip('Thêm một chỗ');
      if (addSeat.evaluate().isNotEmpty) {
        await tester.ensureVisible(addSeat);
        await tester.pumpAndSettle();
        await tester.tap(addSeat);
        await tester.pumpAndSettle();
      } else {
        await tap(tester, '1 chỗ');
        await tap(tester, '2 chỗ');
      }
      await tap(tester, 'Xác nhận đặt chỗ');
      expect(find.text('Đặt 2 chỗ?'), findsOneWidget);
      repo.available = 1;
      const message = 'Số chỗ còn lại không đủ. Vui lòng chọn lại.';
      repo.bookingFailure = const CarpoolFailure(message, 'NOT_ENOUGH_SEATS');
      await tap(tester, 'Xác nhận');
      expect(find.text(message), findsOneWidget);
      expect(find.text('Còn 1/3 chỗ'), findsOneWidget);
      expect(find.text('Cổng trường'), findsOneWidget);
      expect(find.text('Chỉ còn 1 chỗ. Vui lòng chọn lại.'), findsOneWidget);
      await shot(tester, 'seat-conflict');
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Xác nhận đặt chỗ'),
      );
      expect(button.onPressed, isNull);
      expect(repo.booked, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('409 TRIP_NOT_OPEN returns to the refreshed list', (
    tester,
  ) async {
    final repo = FakeCarpool();
    await prepareBooking(tester, repo);
    await tap(tester, 'Xác nhận đặt chỗ');
    repo.status = 'FULL';
    repo.available = 0;
    const message =
        'Chuyến đã đầy hoặc đã bắt đầu. Danh sách sẽ được cập nhật.';
    repo.bookingFailure = const CarpoolFailure(message, 'TRIP_NOT_OPEN');
    await tap(tester, 'Xác nhận');
    expect(find.byType(CarpoolHome), findsOneWidget);
    expect(find.byType(CarpoolDetail), findsNothing);
    expect(find.text(message), findsOneWidget);
    expect(find.text('Nội Bài'), findsNothing);
    expect(repo.booked, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('create validates seats and required locations', (tester) async {
    await mount(
      tester,
      FakeCarpool(role: AppRole.driver),
      const CreateCarpoolTrip(),
    );
    await tester.enterText(field('Số chỗ (1–8)'), '0');
    await tap(tester, 'Đăng chuyến');
    expect(find.text('Số chỗ từ 1 đến 8'), findsOneWidget);
    await tester.enterText(field('Số chỗ (1–8)'), '3');
    await tap(tester, 'Đăng chuyến');
    expect(find.text('Chọn điểm đi và điểm đến.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
