import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/goong_ride_map.dart';
import 'package:bragapp/features/driver/driver_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

class _Routes extends GoongService {
  final origins = <Place>[];
  @override
  Future<GoongRoute> route(
    Place from,
    Place to, {
    VehicleType vehicleType = VehicleType.car4,
  }) async {
    origins.add(from);
    return GoongRoute(
      points: [from, to],
      distanceMeters: 200,
      durationSeconds: 30,
    );
  }
}

void main() {
  testWidgets(
    'switches style, perspective and overview without requesting another route',
    (tester) async {
      final service = _Routes();
      addTearDown(service.dispose);
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ride = Ride(
        id: 'demo',
        passengerId: 'p',
        pickup: const Place('A', 21, 105),
        destination: const Place('B', 21.002, 105),
        estimate: const FareEstimate(0.2, 10000),
        createdAt: DateTime(2026),
        status: RideStatus.inProgress,
      );
      var is3d = false;
      var settings = defaultDriverMapSettings;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [goongProvider.overrideWithValue(service)],
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (_, setState) => DriverNavigation(
                  ride: ride,
                  is3d: is3d,
                  mapSettings: settings,
                  onMapSettingsChanged: (value) =>
                      setState(() => settings = value),
                  onViewChanged: (value) => setState(() => is3d = value),
                  tripActionLabel: 'Hoàn thành chuyến',
                  onTripAction: () async {},
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      GoongRideMap map() => tester.widget(find.byType(GoongRideMap));
      expect(map().mapStyle, GoongMapStyle.forTime(DateTime.now()));
      expect(map().navigationTilt, 0);
      await tester.tap(find.text('3D'));
      await tester.pumpAndSettle();
      expect(map().navigationTilt, 55);
      await tester.tap(find.byTooltip('Xem tuyến còn lại'));
      await tester.pumpAndSettle();
      expect(map().navigationOverview, isTrue);
      await tester.tap(find.text('2D'));
      await tester.pumpAndSettle();
      expect(map().navigationOverview, isFalse);
      expect(map().navigationTilt, 0);
      final route = map().navigationPoints;
      await tester.tap(find.byTooltip('Cài đặt bản đồ'));
      await tester.pumpAndSettle();
      final icons = tester.widgetList<MapStyleIcon>(find.byType(MapStyleIcon));
      expect(
        icons.map((i) => i.style.icon).toSet(),
        hasLength(GoongMapStyle.values.length),
      );
      expect(icons.singleWhere((i) => i.selected).style, map().mapStyle);
      await tester.tap(find.byIcon(GoongMapStyle.satellite.icon));
      await tester.pump();
      expect(
        icons.singleWhere((i) => i.selected).style,
        GoongMapStyle.satellite,
      );
      final scale = find.widgetWithText(SwitchListTile, 'Thước tỷ lệ');
      await tester.ensureVisible(scale);
      await tester.tap(scale);
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(map().mapStyle, GoongMapStyle.satellite);
      expect(map().showScale, isTrue);
      expect(map().navigationPoints, same(route));
      expect(service.origins, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'navigation tolerates an isolated GPS deviation and reroutes from the latest confirmed fix',
    (tester) async {
      final service = _Routes();
      addTearDown(service.dispose);
      final ride = Ride(
        id: 'demo',
        passengerId: 'p',
        pickup: const Place('A', 21, 105),
        destination: const Place('B', 21.002, 105),
        estimate: const FareEstimate(0.2, 10000),
        createdAt: DateTime(2026),
        status: RideStatus.inProgress,
      );
      Future<void> fix(double lat, double lng, {bool available = true}) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [goongProvider.overrideWithValue(service)],
            child: MaterialApp(
              home: Scaffold(
                body: DriverNavigation(
                  ride: ride,
                  fix: !available
                      ? null
                      : Position(
                          latitude: lat,
                          longitude: lng,
                          accuracy: 5,
                          timestamp: DateTime.now(),
                          altitude: 0,
                          altitudeAccuracy: 0,
                          heading: 0,
                          headingAccuracy: 0,
                          speed: 3,
                          speedAccuracy: 0,
                        ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      await fix(21, 105);
      await fix(21.001, 105.001);
      await fix(21.001, 105);
      await tester.pump(const Duration(seconds: 7));
      expect(service.origins, hasLength(1));
      await fix(21.001, 105.001);
      await fix(21.0012, 105.0012);
      await tester.pump(const Duration(seconds: 7));
      expect(service.origins, hasLength(2));
      expect(service.origins.last.lat, 21.0012);
      final beforeLoss = tester.widget<GoongRideMap>(find.byType(GoongRideMap));
      await fix(21.0012, 105.0012, available: false);
      final afterLoss = tester.widget<GoongRideMap>(find.byType(GoongRideMap));
      expect(afterLoss.driver?.lat, beforeLoss.driver?.lat);
      expect(afterLoss.driver?.lng, beforeLoss.driver?.lng);
      expect(afterLoss.navigationPositionStale, isTrue);
      expect(find.text('Vị trí cuối · Đang chờ GPS'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
