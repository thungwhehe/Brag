import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Whether the driver's GPS can keep running after the app is sent to the
/// background: an Android foreground service or iOS background location.
/// Browsers suspend hidden tabs, so web cannot.
bool backgroundGpsSupported({TargetPlatform? platform, bool web = kIsWeb}) {
  if (web) return false;
  final target = platform ?? defaultTargetPlatform;
  return target == TargetPlatform.android || target == TargetPlatform.iOS;
}

/// GPS stream settings for an online driver.
///
/// - Android starts a foreground service with a persistent notification, so
///   the system keeps delivering fixes while another app is in front.
/// - iOS keeps updating in the background (UIBackgroundModes `location` in
///   Info.plist) and shows the blue location indicator, as Apple requires.
LocationSettings driverLocationSettings({
  TargetPlatform? platform,
  bool web = kIsWeb,
}) {
  const accuracy = LocationAccuracy.high, distanceFilter = 4;
  if (!backgroundGpsSupported(platform: platform, web: web)) {
    return const LocationSettings(
      accuracy: accuracy,
      distanceFilter: distanceFilter,
    );
  }
  return switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.android => AndroidSettings(
      accuracy: accuracy,
      distanceFilter: distanceFilter,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Brag đang dùng vị trí của bạn',
        notificationText:
            'Vị trí được gửi để bạn nhận cuốc và khách thấy bạn đang tới.',
        notificationChannelName: 'Vị trí tài xế',
        enableWakeLock: true,
        setOngoing: true,
      ),
    ),
    _ => AppleSettings(
      accuracy: accuracy,
      distanceFilter: distanceFilter,
      activityType: ActivityType.automotiveNavigation,
      pauseLocationUpdatesAutomatically: false,
      allowBackgroundLocationUpdates: true,
      showBackgroundLocationIndicator: true,
    ),
  };
}

/// While waiting for an offer the server only needs a recent, rough position
/// to put the driver in the dispatch radius: send on a real move or every
/// [idleInterval], not on every 4 m fix.
const idleInterval = Duration(seconds: 30);
const idleDistanceMeters = 25.0;

bool shouldPublishIdle({
  required ({double lat, double lng, DateTime at})? last,
  required double lat,
  required double lng,
  required DateTime now,
}) {
  if (last == null) return true;
  if (now.difference(last.at) >= idleInterval) return true;
  return Geolocator.distanceBetween(last.lat, last.lng, lat, lng) >=
      idleDistanceMeters;
}
