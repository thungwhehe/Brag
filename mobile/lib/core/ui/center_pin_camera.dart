import 'package:maplibre_gl/maplibre_gl.dart' as ml;

/// Keeps camera updates from being reported back as new map selections.
class CenterPinCamera {
  CenterPinCamera(this._controller);

  final ml.MapLibreMapController _controller;
  ml.LatLng? _target;
  bool _waitingForTarget = false;

  Future<void> focus(ml.LatLng point) async {
    if (_target == point) return;
    _target = point;
    _waitingForTarget = true;
    // Each keyboard/sheet inset update can interrupt an animation. Jump to
    // the chosen coordinates so the pin stays there throughout the resize.
    await _controller.moveCamera(ml.CameraUpdate.newLatLngZoom(point, 16.5));
  }

  void userTouchedMap() => _waitingForTarget = false;

  ml.LatLng? onIdle() {
    final center = _controller.cameraPosition?.target;
    if (center == null) return null;
    final target = _target;
    if (target != null &&
        (target.latitude - center.latitude).abs() < 2e-5 &&
        (target.longitude - center.longitude).abs() < 2e-5) {
      _waitingForTarget = false;
      return null;
    }
    // An earlier camera move or inset change can still deliver a late idle.
    if (_waitingForTarget) return null;
    _target = center;
    return center;
  }
}
