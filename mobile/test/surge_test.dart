import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Peak hours: every quote carries [surge], and the first booking finds
/// that surge has risen since the quote, as the backend's FARE_CHANGED.
class SurgeRepository extends MockBragRepository {
  SurgeRepository()
    : super(
        store: MemorySessionStore(),
        delay: Duration.zero,
        seedDriverOffer: false,
      );
  double surge = 1.5;
  int estimates = 0;
  bool raiseOnBook = true;

  @override
  Future<FareEstimate> estimate(
    Place from,
    Place to, {
    RoadChoice? road,
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    estimates++;
    final base = await super.estimate(
      from,
      to,
      road: road,
      vehicleType: vehicleType,
    );
    return FareEstimate(
      base.km,
      (base.fare * surge).round(),
      vehicleType: vehicleType,
      routeId: base.routeId,
      surge: surge,
    );
  }

  @override
  Future<Ride> book(
    Place from,
    Place to, {
    FareEstimate? quote,
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    if (raiseOnBook) {
      raiseOnBook = false;
      surge = 1.8;
      throw const AppFailure(
        'Giá cước vừa tăng vì đang nhiều người đặt xe. '
        'Hãy xem giá mới rồi đặt lại.',
        code: 'FARE_CHANGED',
      );
    }
    return super.book(from, to, quote: quote, vehicleType: vehicleType);
  }
}

void main() {
  test('multipliers read the Vietnamese way', () {
    expect(multiplier(1.5), '×1,5');
    expect(multiplier(1.25), '×1,25');
    expect(multiplier(2), '×2');
    expect(const FareEstimate(3, 30000).surged, isFalse);
    expect(const FareEstimate(3, 45000, surge: 1.5).surged, isTrue);
  });

  testWidgets('FR-28: passengers see surge and agree to a higher fare', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = SurgeRepository();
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
    await tester.pumpAndSettle();
    tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.pickup);
    await tester.pump();
    await tester.tap(find.text('Xác nhận điểm đón'));
    await tester.pumpAndSettle();
    tester.widget<RideMap>(find.byType(RideMap)).onTap!(Place.destination);
    await tester.pump();
    await tester.tap(find.text('Xác nhận điểm đến'));
    await tester.pumpAndSettle();

    // Every vehicle row says the price includes the peak multiplier.
    expect(find.text('Giá cao điểm ×1,5'), findsNWidgets(3));
    final quoted = repo.estimates, rides = repo.rides.length;
    final book = find.text('Đặt xe');
    final price = find.textContaining(RegExp(r'^[0-9.]+ đ$'));
    List<String?> prices() => [
      for (final text in tester.widgetList<Text>(price)) text.data,
    ];
    final firstPrices = prices();

    // Surge rose before booking: the app explains it and fetches new prices
    // instead of booking at a price the passenger has not seen.
    await tester.tap(book);
    await tester.pumpAndSettle();
    expect(find.textContaining('Giá cước vừa tăng'), findsOneWidget);
    expect(repo.estimates, greaterThan(quoted));
    expect(find.text('Giá cao điểm ×1,8'), findsNWidgets(3));
    expect(repo.rides, hasLength(rides));
    // The new prices are shown before the passenger books again.
    expect(prices(), isNot(firstPrices));

    // Booking again at the new price goes through and keeps the multiplier.
    ScaffoldMessenger.of(tester.element(book)).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(book);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Đang tìm tài xế'), findsOneWidget);
    expect(repo.rides, hasLength(rides + 1));
    expect(repo.rides.where((r) => r.estimate.surge == 1.8), hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    repo.dispose();
  });
}
