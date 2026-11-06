import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../models.dart';
import 'google_maps_status.dart';
import 'theme.dart';

class GoogleRideMap extends StatefulWidget {
  const GoogleRideMap({
    super.key,
    required this.pickup,
    required this.destination,
    this.driver,
    this.onTap,
  });

  final Place pickup, destination;
  final Place? driver;
  final void Function(Place)? onTap;

  @override
  State<GoogleRideMap> createState() => _GoogleRideMapState();
}

class _GoogleRideMapState extends State<GoogleRideMap> {
  gm.GoogleMapController? _controller;

  gm.LatLng _position(Place place) => gm.LatLng(place.lat, place.lng);

  @override
  void didUpdateWidget(covariant GoogleRideMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pickup.lat != widget.pickup.lat ||
        oldWidget.pickup.lng != widget.pickup.lng ||
        oldWidget.destination.lat != widget.destination.lat ||
        oldWidget.destination.lng != widget.destination.lng) {
      unawaited(_fitRoute());
    }
  }

  Future<void> _fitRoute() async {
    final controller = _controller;
    if (controller == null) return;
    final from = widget.pickup, to = widget.destination;
    final samePoint = from.lat == to.lat && from.lng == to.lng;
    final update = samePoint
        ? gm.CameraUpdate.newLatLngZoom(_position(from), 14)
        : gm.CameraUpdate.newLatLngBounds(
            gm.LatLngBounds(
              southwest: gm.LatLng(
                math.min(from.lat, to.lat),
                math.min(from.lng, to.lng),
              ),
              northeast: gm.LatLng(
                math.max(from.lat, to.lat),
                math.max(from.lng, to.lng),
              ),
            ),
            56,
          );
    try {
      await controller.animateCamera(update);
    } catch (_) {
      // A pending camera update can finish after the map has been disposed.
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: googleMapsError,
    builder: (context, error, _) {
      if (error != null) {
        return ColoredBox(
          color: const Color(0xFFE8F0EE),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.map_outlined, size: 48, color: brandGreen),
                  const SizedBox(height: 12),
                  const Text(
                    'Chưa tải được Google Maps. Hãy kiểm tra kết nối và thử lại.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: retryGoogleMaps,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Tải lại bản đồ'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          gm.GoogleMap(
            initialCameraPosition: gm.CameraPosition(
              target: gm.LatLng(
                (widget.pickup.lat + widget.destination.lat) / 2,
                (widget.pickup.lng + widget.destination.lng) / 2,
              ),
              zoom: 14,
            ),
            onMapCreated: (controller) {
              _controller = controller;
              unawaited(_fitRoute());
            },
            onTap: widget.onTap == null
                ? null
                : (point) => widget.onTap!(
                    Place(
                      'Điểm đã chọn (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)})',
                      point.latitude,
                      point.longitude,
                    ),
                  ),
            markers: {
              gm.Marker(
                markerId: const gm.MarkerId('pickup'),
                position: _position(widget.pickup),
                infoWindow: gm.InfoWindow(
                  title: 'Điểm đón: ${widget.pickup.label}',
                ),
              ),
              gm.Marker(
                markerId: const gm.MarkerId('destination'),
                position: _position(widget.destination),
                infoWindow: gm.InfoWindow(
                  title: 'Điểm đến: ${widget.destination.label}',
                ),
              ),
              if (widget.driver case final driver?)
                gm.Marker(
                  markerId: const gm.MarkerId('driver'),
                  position: _position(driver),
                  infoWindow: const gm.InfoWindow(title: 'Vị trí tài xế'),
                ),
            },
            polylines: {
              gm.Polyline(
                polylineId: const gm.PolylineId('pickup-destination'),
                points: [
                  _position(widget.pickup),
                  _position(widget.destination),
                ],
                color: brandGreen.withValues(alpha: .6),
                width: 3,
              ),
            },
            myLocationButtonEnabled: false,
            mapToolbarEnabled: false,
            mapTypeControlEnabled: false,
            streetViewControlEnabled: false,
            fullscreenControlEnabled: false,
          ),
          Positioned(
            top: 8,
            left: 8,
            child: PointerInterceptor(
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 2,
                child: IconButton(
                  tooltip: 'Thông tin bản đồ và giấy phép',
                  icon: const Icon(Icons.info_outline),
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'Brag',
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
