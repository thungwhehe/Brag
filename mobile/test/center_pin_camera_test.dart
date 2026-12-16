import 'package:bragapp/core/ui/center_pin_camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

class _MapController extends Fake implements ml.MapLibreMapController {
  final moves = <ml.CameraUpdate>[];

  @override
  ml.CameraPosition? cameraPosition;

  @override
  Future<bool?> moveCamera(ml.CameraUpdate update) async {
    moves.add(update);
    return true;
  }
}

void main() {
  const pickup = ml.LatLng(21.0049, 105.8431);
  const destination = ml.LatLng(21.031, 105.812);
  const other = ml.LatLng(21.0171, 105.8413);

  test(
    'sheet resize and old camera stops cannot replace the latest search',
    () async {
      final map = _MapController();
      final pin = CenterPinCamera(map);
      await pin.focus(pickup);
      await pin.focus(destination);
      expect(
        map.moves.last.toJson(),
        ml.CameraUpdate.newLatLngZoom(destination, 16.5).toJson(),
      );

      // Each frame of the sheet closing can send an idle event.
      for (final point in [pickup, other, other, other, pickup, destination]) {
        map.cameraPosition = ml.CameraPosition(target: point);
        expect(pin.onIdle(), isNull);
      }
      await pin.focus(destination);
      expect(map.moves, hasLength(2));
    },
  );

  test(
    'dragging takes over and reporting the new center does not reset zoom',
    () async {
      final map = _MapController();
      final pin = CenterPinCamera(map);
      await pin.focus(destination);
      pin.userTouchedMap();
      map.cameraPosition = const ml.CameraPosition(target: other);
      expect(pin.onIdle(), other);
      await pin.focus(other);
      expect(map.moves, hasLength(1));
      expect(pin.onIdle(), isNull);
    },
  );
}
