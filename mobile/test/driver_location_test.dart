import 'dart:async';

import 'package:bragapp/app/app.dart';
import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:bragapp/features/driver/driver_location.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show AndroidSettings, AppleSettings;
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// A GPS that hands out fixes on demand and records how it is used.
class FakeGps extends GeolocatorPlatform with MockPlatformInterfaceMixin {
  final fixes = StreamController<Position>();
  LocationSettings? streamSettings;
  bool get listening => fixes.hasListener;

  static Position at(double lat, double lng) => Position(
    latitude: lat,
    longitude: lng,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => at(21.0049, 105.8431);
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streamSettings = locationSettings;
    return fixes.stream;
  }
}

class RecordingRepository extends MockBragRepository {
  RecordingRepository()
    : super(
        store: MemorySessionStore(),
        delay: Duration.zero,
        seedDriverOffer: false,
        simulateLocation: false,
      );
  final sent = <(Place, String?)>[];
  @override
  Future<void> updateLocation(Place position, {String? rideId}) {
    sent.add((position, rideId));
    return super.updateLocation(position, rideId: rideId);
  }
}

void main() {
  group('driverLocationSettings', () {
    test('Android runs a foreground service with a notification', () {
      final settings = driverLocationSettings(
        platform: TargetPlatform.android,
        web: false,
      );
      expect(settings, isA<AndroidSettings>());
      final config = (settings as AndroidSettings).foregroundNotificationConfig;
      expect(config, isNotNull);
      expect(config!.setOngoing, isTrue);
      expect(config.notificationTitle, 'Brag đang dùng vị trí của bạn');
      expect(settings.distanceFilter, 4);
    });

    test('iOS keeps updating in the background with the indicator', () {
      final settings = driverLocationSettings(
        platform: TargetPlatform.iOS,
        web: false,
      );
      expect(settings, isA<AppleSettings>());
      settings as AppleSettings;
      expect(settings.allowBackgroundLocationUpdates, isTrue);
      expect(settings.showBackgroundLocationIndicator, isTrue);
      expect(settings.pauseLocationUpdatesAutomatically, isFalse);
    });

    test('web and desktop use plain settings and no background GPS', () {
      for (final (platform, web) in [
        (TargetPlatform.android, true),
        (TargetPlatform.linux, false),
      ]) {
        expect(backgroundGpsSupported(platform: platform, web: web), isFalse);
        final settings = driverLocationSettings(platform: platform, web: web);
        expect(settings, isNot(isA<AndroidSettings>()));
        expect(settings, isNot(isA<AppleSettings>()));
      }
    });
  });

  test('an idle driver reports a move of 25 m or every 30 s', () {
    final t = DateTime(2026, 12, 14, 9);
    final last = (lat: 21.0049, lng: 105.8431, at: t);
    bool publish(double lat, Duration after) => shouldPublishIdle(
      last: last,
      lat: lat,
      lng: 105.8431,
      now: t.add(after),
    );
    expect(shouldPublishIdle(last: null, lat: 21, lng: 105, now: t), isTrue);
    // 0.0001° of latitude is about 11 m.
    expect(publish(21.0050, const Duration(seconds: 5)), isFalse);
    expect(publish(21.0052, const Duration(seconds: 5)), isTrue);
    expect(publish(21.0049, const Duration(seconds: 30)), isTrue);
  });

  test('sends are spaced by minSendInterval to stay under 30 per minute', () {
    final t = DateTime(2026, 12, 16, 9);
    expect(sendDelay(lastSent: null, now: t), Duration.zero);
    expect(
      sendDelay(lastSent: t, now: t.add(const Duration(seconds: 1))),
      const Duration(seconds: 2),
    );
    expect(sendDelay(lastSent: t, now: t.add(minSendInterval)), Duration.zero);
    expect(
      Duration(minutes: 1).inSeconds ~/ minSendInterval.inSeconds,
      lessThan(30),
    );
  });

  testWidgets(
    'an online driver waiting for offers sends GPS, also in the background',
    (tester) async {
      final gps = FakeGps();
      final previous = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = gps;
      addTearDown(() => GeolocatorPlatform.instance = previous);
      final repo = RecordingRepository();
      final user = await repo.login('tuan@brag.demo', 'Brag@123');
      await repo.setOnline(false);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          mapTilesProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);
      container.read(sessionProvider.notifier).restore(user);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const BragApp()),
      );
      await tester.pumpAndSettle();
      expect(gps.listening, isFalse);
      RideMap idleMap() {
        final map = tester.widget<RideMap>(find.byType(RideMap));
        expect(map.showRoute, isFalse);
        expect(map.showRouteEstimate, isFalse);
        expect(map.showPickup, isFalse);
        expect(map.showDestination, isFalse);
        return map;
      }

      expect(idleMap().driver, isNull);

      // Going online sends the position first, so dispatch can invite them.
      await tester.tap(find.text('Bật nhận chuyến'));
      await tester.pumpAndSettle();
      expect(repo.currentUser!.online, isTrue);
      expect(idleMap().driver?.lat, repo.sent.single.$1.lat);
      expect(repo.sent, hasLength(1));
      expect(repo.sent.single.$2, isNull);
      expect(gps.listening, isTrue);
      expect(gps.streamSettings, isA<AndroidSettings>());

      // Small moves are not worth a request; a real move is, once the
      // previous send is minSendInterval old.
      gps.fixes.add(FakeGps.at(21.00495, 105.8431));
      await tester.pumpAndSettle();
      expect(repo.sent, hasLength(1));
      gps.fixes.add(FakeGps.at(21.0055, 105.8431));
      await tester.pumpAndSettle();
      expect(repo.sent, hasLength(1));
      await tester.pump(minSendInterval);
      expect(repo.sent, hasLength(2));
      expect(repo.sent.last.$1.lat, 21.0055);

      // A burst of fixes (fast driving) stays under the server's 30/min:
      // only the newest one is sent when the interval ends.
      for (final lat in [21.0060, 21.0063, 21.0066]) {
        gps.fixes.add(FakeGps.at(lat, 105.8431));
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(repo.sent, hasLength(2));
      await tester.pump(minSendInterval);
      expect(repo.sent, hasLength(3));
      expect(repo.sent.last.$1.lat, 21.0066);
      await tester.pump(minSendInterval);

      // Switching to another app keeps the GPS for an online driver.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(gps.listening, isTrue);
      gps.fixes.add(FakeGps.at(21.0076, 105.8431));
      await tester.pump();
      expect(repo.sent, hasLength(4));
      expect(repo.sent.last.$1.lat, 21.0076);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      // Taking a break stops the GPS, so it is not kept in the background.
      await tester.tap(find.text('Tạm nghỉ'));
      await tester.pumpAndSettle();
      expect(repo.currentUser!.online, isFalse);
      expect(gps.listening, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(gps.listening, isFalse);
      expect(repo.sent, hasLength(4));
    },
  );
}
