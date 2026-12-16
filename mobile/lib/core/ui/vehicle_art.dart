import 'package:flutter/material.dart';

import '../models.dart';
import 'theme.dart';

/// Small, scalable side profiles shared by booking and trip details.
class VehicleArt extends StatelessWidget {
  const VehicleArt(this.type, {super.key, this.width = 68});
  final VehicleType type;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * .56),
    painter: _VehiclePainter(type),
  );
}

class _VehiclePainter extends CustomPainter {
  const _VehiclePainter(this.type);
  final VehicleType type;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    const dark = Color(0xff163332);
    const glass = Color(0xff315653);
    const light = Color(0xffa5e5ce);
    const mint = Color(0xff23b385);
    final paint = Paint();
    void block(double x, double y, double w, double h, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            const Radius.circular(2),
          ),
          paint..color = color,
        );
    void shape(Path path, Color color) =>
        canvas.drawPath(path, paint..color = color);
    void wheel(double x) {
      for (final (r, color) in [
        (10.0, dark),
        (5.8, Colors.white),
        (3.3, glass),
      ]) {
        canvas.drawCircle(Offset(x, 41), r, paint..color = color);
      }
    }

    canvas.drawOval(
      const Rect.fromLTWH(3, 45, 94, 9),
      paint..color = const Color(0x1c123f36),
    );
    if (type == VehicleType.motorbike) {
      wheel(24);
      wheel(78);
      shape(
        Path()
          ..moveTo(19, 22)
          ..lineTo(43, 22)
          ..lineTo(55, 36)
          ..lineTo(62, 36)
          ..lineTo(70, 16)
          ..lineTo(79, 41)
          ..lineTo(73, 42)
          ..lineTo(70, 30)
          ..lineTo(64, 43)
          ..lineTo(24, 43)
          ..close(),
        dark,
      );
      shape(
        Path()
          ..moveTo(10, 33)
          ..quadraticBezierTo(12, 20, 24, 19)
          ..lineTo(43, 22)
          ..lineTo(54, 38)
          ..lineTo(63, 38)
          ..lineTo(68, 18)
          ..lineTo(62, 10)
          ..lineTo(73, 10)
          ..lineTo(81, 29)
          ..quadraticBezierTo(66, 27, 65, 40)
          ..lineTo(46, 40)
          ..quadraticBezierTo(36, 26, 10, 33),
        mint,
      );
      block(15, 17, 31, 7, dark);
      block(20, 37, 23, 6, glass);
      block(60, 9, 12, 4, dark);
      block(72, 9, 6, 8, const Color(0xffffc455));
      block(12, 25, 5, 4, const Color(0xffff715b));
      return;
    }

    final van = type == VehicleType.car7;
    final body = Path()..moveTo(3, 39);
    if (van) {
      body
        ..lineTo(6, 14)
        ..quadraticBezierTo(7, 7, 16, 7)
        ..lineTo(56, 7)
        ..quadraticBezierTo(62, 7, 77, 23);
    } else {
      body
        ..lineTo(4, 25)
        ..lineTo(16, 22)
        ..lineTo(32, 12)
        ..quadraticBezierTo(37, 9, 53, 10)
        ..quadraticBezierTo(61, 10, 76, 23);
    }
    body
      ..quadraticBezierTo(96, 24, 97, 33)
      ..lineTo(97, 41)
      ..lineTo(4, 41)
      ..close();
    shape(body, van ? glass : mint);
    shape(
      Path()
        ..moveTo(van ? 11 : 23, 22)
        ..lineTo(van ? 12 : 36, van ? 10 : 13)
        ..lineTo(47, van ? 10 : 13)
        ..lineTo(47, 22)
        ..close(),
      van ? light : dark,
    );
    shape(
      Path()
        ..moveTo(51, 22)
        ..lineTo(51, van ? 10 : 13)
        ..quadraticBezierTo(60, 10, 70, 22)
        ..close(),
      van ? light : glass,
    );
    if (van) block(26, 9, 3, 15, glass);
    block(3, 35, 94, 6, van ? dark : brandGreen);
    block(5, 26, 7, 5, const Color(0xffff775f));
    block(86, 28, 10, 4, const Color(0xffffe5a3));
    block(38, 26, 6, 2, light);
    block(52, 26, 6, 2, light);
    wheel(22);
    wheel(78);
  }

  @override
  bool shouldRepaint(_VehiclePainter oldDelegate) => type != oldDelegate.type;
}
