// Live check using the ignored local config; never prints credentials or URLs.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';

import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/models.dart';

Future<void> main() async {
  GoongService? service;
  try {
    final config = jsonDecode(
      await File('.env.local.json').readAsString(),
    ) as Map<String, dynamic>;
    service = GoongService(
      apiKey: (config['GOONG_API_KEY'] as String).trim(),
      dio: Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
          headers: {
            'Origin': 'http://localhost:5173',
            'Referer': 'http://localhost:5173/',
          },
        ),
      ),
    );
    final route = await service.route(Place.pickup, Place.destination);
    double gap(Place a, Place b) => sqrt(
      pow((a.lat - b.lat) * 111000, 2) + pow((a.lng - b.lng) * 103700, 2),
    );
    if (route.points.length <= 2 ||
        route.distanceMeters <= 0 ||
        route.durationSeconds <= 0 ||
        gap(route.points.first, Place.pickup) > 500 ||
        gap(route.points.last, Place.destination) > 500) {
      throw const AppFailure('Tuyến trả về không khớp hai điểm kiểm tra.');
    }
    stdout.writeln('Goong Directions: PASS');
    stdout.writeln(
      '${route.points.length} điểm đường đi; ${route.distanceMeters.toStringAsFixed(0)} m; ${route.durationSeconds.toStringAsFixed(0)} giây.',
    );
    stdout.writeln('Điểm đầu/cuối khớp khu vực đã chọn.');
  } catch (error) {
    stderr.writeln(
      error is AppFailure
          ? error.message
          : 'Không hoàn tất kiểm tra Goong. Kiểm tra cấu hình và kết nối.',
    );
    exitCode = 1;
  } finally {
    service?.dispose();
  }
}
