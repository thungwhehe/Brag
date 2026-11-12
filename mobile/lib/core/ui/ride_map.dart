import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../models.dart';
import 'theme.dart';
import 'google_ride_map.dart';

Future<Place> currentPlace() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const AppFailure('Dịch vụ vị trí đang tắt. Hãy bật GPS rồi thử lại.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.deniedForever) {
    throw const AppFailure(
      'Quyền vị trí đã bị từ chối. Hãy bật lại trong cài đặt ứng dụng.',
    );
  }
  if (permission == LocationPermission.denied) {
    throw const AppFailure(
      'Chưa được cấp quyền vị trí. Bạn vẫn có thể chọn điểm trên bản đồ.',
    );
  }
  final p = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 15),
    ),
  );
  return Place('Vị trí hiện tại', p.latitude, p.longitude);
}

class RideMap extends ConsumerStatefulWidget {
  const RideMap({
    super.key,
    this.pickup = Place.pickup,
    this.destination = Place.destination,
    this.driver,
    this.onTap,
  });
  final Place pickup, destination;
  final Place? driver;
  final void Function(Place)? onTap;
  @override
  ConsumerState<RideMap> createState() => _RideMapState();
}

class _RideMapState extends ConsumerState<RideMap> {
  bool tileFailed = false;
  int retry = 0;
  Place get pickup => widget.pickup;
  Place get destination => widget.destination;
  Place? get driver => widget.driver;
  void Function(Place)? get onTap => widget.onTap;
  void reportTileError() {
    if (tileFailed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !tileFailed) setState(() => tileFailed = true);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(mapTilesProvider)) {
      return Semantics(
        label: 'Bản đồ điểm đón, điểm đến và vị trí tài xế',
        child: const ColoredBox(
          color: Color(0xFFE8F0EE),
          child: Center(
            child: Icon(Icons.map_outlined, size: 64, color: brandGreen),
          ),
        ),
      );
    }
    if (kIsWeb) {
      return GoogleRideMap(
        pickup: pickup,
        destination: destination,
        driver: driver,
        onTap: onTap,
      );
    }
    LatLng ll(Place p) => LatLng(p.lat, p.lng);
    Marker pin(Place p, IconData icon, Color color, String label) => Marker(
      point: ll(p),
      width: 48,
      height: 48,
      child: Semantics(
        label: label,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .12),
                blurRadius: 8,
              ),
            ],
          ),
          child: Icon(icon, color: color, size: 28),
        ),
      ),
    );
    return Stack(
      children: [
        FlutterMap(
          key: ValueKey(
            '${pickup.lat},${pickup.lng},${destination.lat},${destination.lng},$retry',
          ),
          options: MapOptions(
            initialCenter: LatLng(
              (pickup.lat + destination.lat) / 2,
              (pickup.lng + destination.lng) / 2,
            ),
            initialZoom: 14,
            onTap: (_, p) => onTap?.call(
              Place(
                'Điểm đã chọn (${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)})',
                p.latitude,
                p.longitude,
              ),
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: const String.fromEnvironment(
                'MAP_TILE_URL',
                // The standard OSM host resolves to loopback on the demo network.
                // Keep this configurable for other environments/providers.
                defaultValue: 'https://tile.openstreetmap.de/{z}/{x}/{y}.png',
              ),
              userAgentPackageName: 'vn.group16.bragapp',
              errorTileCallback: (_, _, _) => reportTileError(),
            ),
            PolylineLayer(
              polylines: [
                Polyline(
                  points: [ll(pickup), ll(destination)],
                  strokeWidth: 2,
                  color: brandGreen.withValues(alpha: .5),
                ),
              ],
            ),
            MarkerLayer(
              markers: [
                pin(
                  pickup,
                  Icons.radio_button_checked,
                  brandGreen,
                  'Điểm đón: ${pickup.label}',
                ),
                pin(
                  destination,
                  Icons.location_on,
                  ink,
                  'Điểm đến: ${destination.label}',
                ),
                if (driver != null)
                  pin(
                    driver!,
                    Icons.directions_car,
                    brandGreen,
                    'Vị trí tài xế',
                  ),
              ],
            ),
            RichAttributionWidget(
              attributions: [
                TextSourceAttribution(
                  '© OpenStreetMap contributors · OSM Deutschland',
                  onTap: () => launchUrl(
                    Uri.parse('https://www.openstreetmap.org/copyright'),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (tileFailed)
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Không tải được nền bản đồ. Kiểm tra mạng và thử lại.',
                        style: TextStyle(color: danger, fontSize: 12),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Thử tải lại bản đồ',
                      icon: const Icon(Icons.refresh),
                      onPressed: () => setState(() {
                        tileFailed = false;
                        retry++;
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
