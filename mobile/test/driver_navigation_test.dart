import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/driver/driver_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

class _Routes extends GoongService {
  final origins = <Place>[];
  @override
  Future<GoongRoute> route(Place from, Place to) async {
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
      Future<void> fix(double lat, double lng) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [goongProvider.overrideWithValue(service)],
            child: MaterialApp(
              home: Scaffold(
                body: DriverNavigation(
                  ride: ride,
                  fix: Position(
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
      await tester.pumpWidget(const SizedBox());
    },
  );
}
