import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'route_map_demo_data.dart';

const _panel = Color(0xF2182422);
const _border = Color(0xFF384B46);
const _text = Color(0xFFF3FBF8);
const _secondaryText = Color(0xFFC0CDC9);

class RouteDemoOrderCard extends StatelessWidget {
  const RouteDemoOrderCard({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xF221332E), Color(0xF2131C1A)],
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 22,
          offset: Offset(0, 8),
        ),
      ],
    ),
    child: const Padding(
      padding: EdgeInsets.fromLTRB(16, 13, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Order ${RouteDemoData.order}',
                style: TextStyle(color: _text, fontWeight: FontWeight.w600),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFF294039),
                  borderRadius: BorderRadius.all(Radius.circular(20)),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Text(
                    RouteDemoData.status,
                    style: TextStyle(
                      color: Color(0xFFB6EACE),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          Text(
            'Arriving in ${RouteDemoData.etaMinutes} min',
            style: TextStyle(
              color: _text,
              fontSize: 27,
              height: 1.15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.7,
            ),
          ),
          SizedBox(height: 6),
          Text(
            '${RouteDemoData.distanceKm} km away · ${RouteDemoData.courier}',
            style: TextStyle(color: _secondaryText, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

/// A Material bike glyph rendered once for the MapLibre symbol layer.
Future<Uint8List> routeDemoCourierImage() async {
  const icon = Icons.directions_bike_rounded;
  const size = 36.0, scale = 3.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  const center = Offset(size / 2, size / 2);
  canvas
    ..drawCircle(center, 17, Paint()..color = const Color(0xFF143B2E))
    ..drawCircle(center, 15.5, Paint()..color = Colors.white);

  final glyph = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        fontSize: 21,
        color: const Color(0xFF143B2E),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));
  glyph.dispose();

  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(
      (size * scale).round(),
      (size * scale).round(),
    );
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

class RouteDemoZoomControls extends StatelessWidget {
  const RouteDemoZoomControls({super.key, required this.onZoom});

  final ValueChanged<double> onZoom;

  @override
  Widget build(BuildContext context) => Material(
    color: _panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: _border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Zoom in',
          onPressed: () => onZoom(1),
          icon: const Icon(Icons.add, color: _text),
        ),
        const SizedBox(width: 48, child: Divider(height: 1, color: _border)),
        IconButton(
          tooltip: 'Zoom out',
          onPressed: () => onZoom(-1),
          icon: const Icon(Icons.remove, color: _text),
        ),
      ],
    ),
  );
}
