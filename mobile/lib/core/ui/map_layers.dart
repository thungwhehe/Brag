part of 'goong_ride_map.dart';

/// Shared by the passenger style picker and driver navigation settings.
class MapStyleIcon extends StatelessWidget {
  const MapStyleIcon(this.style, {super.key, required this.selected});

  final GoongMapStyle style;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: selected ? brandTint : softFill,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(style.icon, color: selected ? brandGreen : ink, size: 22),
  );
}

const _empty = {'type': 'FeatureCollection', 'features': <dynamic>[]};
// MapLibre Web drops standalone features in setGeoJsonSource.
Map<String, dynamic> _single(Place p, Map<String, dynamic> properties) => {
  'type': 'FeatureCollection',
  'features': [_point(p, properties)],
};
Map<String, dynamic> _point(Place p, [Map<String, dynamic> props = const {}]) =>
    {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [p.lng, p.lat],
      },
      'properties': props,
    };

/// Rasterise once at high DPI so icons do not depend on a particular style's glyph set.
Future<Uint8List> _icon(String name) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(3)
    ..translate(20, 20);
  final paint = Paint();
  void box(double x, double y, double w, double h, double r, Color c) =>
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        paint..color = c,
      );
  if (name == 'turn') {
    canvas.drawPath(
      Path()
        ..moveTo(-5, -5)
        ..lineTo(2, 0)
        ..lineTo(-5, 5),
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
  } else if (name == 'auto' || name == 'bike') {
    final bike = name == 'bike';
    canvas.drawOval(
      const Rect.fromLTWH(-13, -15, 26, 34),
      paint..color = Colors.black26,
    );
    if (bike) box(-3, -18, 6, 36, 3, ink);
    box(bike ? -7 : -11, -17, bike ? 14 : 22, 34, 7, Colors.white);
    box(bike ? -5 : -9, -15, bike ? 10 : 18, 30, 5, brandGreen);
    if (bike) {
      box(-11, -9, 22, 3, 1, ink);
      canvas.drawCircle(Offset.zero, 6, paint..color = Colors.white);
    } else {
      box(-8, -10, 16, 19, 3, const Color(0xff103c37));
      box(-6, -4, 12, 10, 2, const Color(0xff23c198));
      box(-7, 12, 4, 2, 1, Colors.redAccent);
      box(3, 12, 4, 2, 1, Colors.redAccent);
    }
    box(-4, -14, 8, 2, 1, Colors.white);
  } else {
    canvas.drawCircle(Offset.zero, 14, paint..color = Colors.white);
    canvas.drawCircle(Offset.zero, 12, paint..color = brandGreen);
    final t = TextPainter(
      text: TextSpan(
        text: name,
        style: const TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
    t.dispose();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(120, 120);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

extension _RideLayers on _GoongRideMapState {
  Future<void> _installLayers(ml.MapLibreMapController c) async {
    for (final id in [
      'secondary',
      'fix',
      'pulse',
      'vehicle',
      'stops',
      'badge',
    ]) {
      await c.addGeoJsonSource('brag-$id', _empty);
    }
    await c.addLineLayer(
      'brag-secondary',
      'brag-muted',
      const ml.LineLayerProperties(
        lineColor: '#8497ac',
        lineOpacity: .8,
        lineWidth: 5,
        lineCap: 'round',
        lineJoin: 'round',
      ),
      enableInteraction: false,
    );
    await c.addLineLayer(
      'brag-route',
      'brag-border',
      const ml.LineLayerProperties(
        lineColor: '#ffffff',
        lineWidth: 8,
        lineCap: 'round',
        lineJoin: 'round',
      ),
      enableInteraction: false,
    );
    await c.addCircleLayer(
      'brag-pulse',
      'brag-ring',
      const ml.CircleLayerProperties(
        circleColor: '#0ab486',
        circleOpacity: .14,
        circleStrokeColor: '#098c65',
        circleStrokeWidth: 1,
        circleRadius: ['get', 'radius'],
        circleStrokeOpacity: .35,
      ),
      enableInteraction: false,
    );
  }

  Future<void> _installArrows(ml.MapLibreMapController c) async {
    for (final icon in ['turn', 'auto', 'bike']) {
      await c.addImage('brag-$icon', await _icon(icon));
    }
    await c.addSymbolLayer(
      'brag-route',
      'brag-direction',
      const ml.SymbolLayerProperties(
        iconImage: 'brag-turn',
        iconSize: 1 / 3,
        symbolPlacement: 'line',
        symbolSpacing: 96,
        iconRotationAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      enableInteraction: false,
    );
    // The radius of the fix is in metres. A map tile spans 512 logical pixels at zoom 0.
    await c.addCircleLayer(
      'brag-fix',
      'brag-accuracy',
      const ml.CircleLayerProperties(
        circleColor: '#2475ef',
        circleOpacity: .15,
        circleRadius: [
          'interpolate',
          ['exponential', 2],
          ['zoom'],
          0,
          ['get', 'size'],
          22,
          [
            '*',
            ['get', 'size'],
            4194304,
          ],
        ],
      ),
      enableInteraction: false,
    );
    await c.addCircleLayer(
      'brag-fix',
      'brag-blue-dot',
      const ml.CircleLayerProperties(
        circleColor: '#2475ef',
        circleRadius: 6,
        circleStrokeWidth: 2,
        circleStrokeColor: '#ffffff',
      ),
      enableInteraction: false,
    );
    for (final id in ['stops', 'vehicle', 'badge']) {
      await c.addSymbolLayer(
        'brag-$id',
        'brag-$id-icon',
        ml.SymbolLayerProperties(
          iconImage: const ['get', 'image'],
          iconSize: 1 / 3,
          iconRotate: id == 'vehicle' ? const ['get', 'bearing'] : 0,
          iconRotationAlignment: id == 'vehicle' ? 'map' : 'viewport',
          iconOpacity: id == 'vehicle' ? const ['get', 'opacity'] : 1,
          iconOffset: id == 'badge' ? const [0, -99] : const [0, 0],
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
        enableInteraction: false,
      );
    }
  }

  Future<void> _updateLayers(
    ml.MapLibreMapController c,
    MapScene s,
    List<Place> base,
    Place? driver,
    _RideMarker marker,
  ) async {
    final lines = <List<Place>>[
      if (s.collecting || (s.traveling && s.approach != null)) base,
      for (final r in s.alternatives)
        if (r != s.plan) r.points,
    ];
    await c.setGeoJsonSource('brag-secondary', {
      'type': 'FeatureCollection',
      'features': [
        for (final line in lines) ...routeData(line)['features'] as List,
      ],
    });
    final gps = s.gps;
    await c.setGeoJsonSource(
      'brag-fix',
      gps == null
          ? _empty
          : _single(gps, {
              'size':
                  (s.accuracy ?? 0) *
                  512 /
                  (40075017 * math.max(.01, math.cos(gps.lat * math.pi / 180))),
            }),
    );
    for (var i = 1; i <= s.stops.length; i++) {
      if (_stopCount < i) {
        await c.addImage('stop-$i', await _icon('$i'));
        _stopCount = i;
      }
    }
    await c.setGeoJsonSource('brag-stops', {
      'type': 'FeatureCollection',
      'features': [
        for (final (i, p) in s.stops.indexed)
          _point(p, {'image': 'stop-${i + 1}'}),
      ],
    });
    if (c != _controller || !mounted) return;
    final badge = s.stale ? 'GPS cũ' : s.eta ?? 'Tài xế';
    if (driver != null) {
      final key = '${marker.name}-$badge';
      if (!_badges.containsKey(key)) {
        final id = 'brag-time-${_badges.length}';
        await c.addImage(
          id,
          await _GoongRideMapState._drawRideMarker(marker, badge),
        );
        if (!mounted || c != _controller) return;
        _badges[key] = id;
      }
      _badge = _badges[key];
    }
    _animate(c, driver, s);
  }

  void _animate(ml.MapLibreMapController c, Place? target, MapScene s) {
    final start = _displayDriver ?? target;
    final moved = start != null && target != null && !same(start, target);
    if (!moved &&
        _displayDriver == null &&
        target != null &&
        s.approach != null &&
        s.approach!.points.length > 1) {
      _rotation = RouteProgress(s.approach!).match(target).bearing;
    }
    if (moved) {
      _rotation =
          math.atan2(
            (target.lng - start.lng) * math.cos(target.lat * math.pi / 180),
            target.lat - start.lat,
          ) *
          180 /
          math.pi;
    }
    final interpolate =
        moved &&
        !s.stale &&
        (start.lat - target.lat).abs() + (start.lng - target.lng).abs() < .005;
    _motion?.cancel();
    final version = ++_motionId;
    final clock = Stopwatch()..start();
    Future<void> render() async {
      if (_frameBusy || !mounted || version != _motionId || c != _controller) {
        return;
      }
      _frameBusy = true;
      try {
        final t = interpolate
            ? (clock.elapsedMilliseconds / 1000).clamp(0.0, 1.0)
            : 1.0;
        if (s.searching || _pulsing) {
          await c.setGeoJsonSource(
            'brag-pulse',
            s.searching
                ? _single(widget.pickup, {
                    'radius': 18 + clock.elapsedMilliseconds % 2000 / 25,
                  })
                : _empty,
          );
          _pulsing = s.searching;
        }
        if (target != null || _displayDriver != null) {
          final p = target == null
              ? null
              : t == 1
              ? target
              : Place(
                  '',
                  start!.lat + (target.lat - start.lat) * t,
                  start.lng + (target.lng - start.lng) * t,
                );
          _displayDriver = p;
          await c.setGeoJsonSource(
            'brag-vehicle',
            p == null
                ? _empty
                : _single(p, {
                    'image': widget.vehicleType == VehicleType.motorbike
                        ? 'brag-bike'
                        : 'brag-auto',
                    'bearing': _rotation,
                    'opacity': s.stale ? .55 : 1.0,
                  }),
          );
          await c.setGeoJsonSource(
            'brag-badge',
            p == null ? _empty : _single(p, {'image': _badge}),
          );
        }
        if (version == _motionId && !s.searching && t >= 1) _motion?.cancel();
      } catch (_) {
        if (version == _motionId) _motion?.cancel();
      } finally {
        _frameBusy = false;
      }
    }

    _motion = Timer.periodic(const Duration(milliseconds: 60), (_) => render());
    unawaited(render());
  }

  void _pickRoute(Place tap) {
    final options = scene.alternatives;
    double best = 45;
    GoongRoute? choice;
    for (final r in options) {
      final d = RouteProgress(r).match(tap).offset;
      if (d < best) {
        choice = r;
        best = d;
      }
    }
    if (choice != null && choice != scene.plan) scene.choose?.call(choice);
  }

  Widget _mapButtons() => Positioned(
    right: 12,
    bottom: _insets.bottom + 10,
    child: PointerInterceptor(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!scene.simple)
              _control(Icons.layers_outlined, 'Kiểu bản đồ', _styles),
            if (scene.locate != null)
              _control(Icons.my_location_rounded, 'Định vị lại', scene.locate!),
            if (!pinMode && (widget.showRoute || scene.plan != null))
              _control(Icons.fit_screen_rounded, 'Xem toàn tuyến', () {
                _driverFocused = false;
                _draw(fit: true, wholeTrip: true);
              }),
            if (widget.showDriverFocus && widget.driver != null)
              _control(Icons.navigation_rounded, 'Xem vị trí tài xế', () {
                _driverFocused = true;
                _moveTo(widget.driver!);
              }),
          ],
        ),
      ),
    ),
  );

  Widget _control(IconData icon, String label, VoidCallback action) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Material(
      color: Colors.white,
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: label,
        onPressed: _ready ? action : null,
        icon: Icon(icon, color: brandGreen, size: 21),
        style: IconButton.styleFrom(minimumSize: const Size.square(44)),
      ),
    ),
  );

  Future<void> _styles() async {
    final selected = await showModalBottomSheet<GoongMapStyle>(
      context: context,
      useSafeArea: true,
      builder: (context) => PointerInterceptor(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final option in GoongMapStyle.values)
              ListTile(
                title: Text(option.label),
                selected: option == style,
                leading: MapStyleIcon(option, selected: option == style),
                horizontalTitleGap: 12,
                minTileHeight: 56,
                trailing: option == style
                    ? const Icon(Icons.check_circle)
                    : null,
                onTap: () => Navigator.pop(context, option),
              ),
          ],
        ),
      ),
    );
    if (mounted && selected != null && selected != style) {
      _changeStyle(selected);
    }
  }
}
