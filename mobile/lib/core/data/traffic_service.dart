import 'dart:math' as math;

import 'package:dio/dio.dart';

typedef TrafficJson = Map<String, dynamic>;

class TrafficBounds {
  const TrafficBounds(this.west, this.south, this.east, this.north);
  final double west, south, east, north;

  double get width => east - west;
  double get height => north - south;
  bool get valid =>
      west >= -180 &&
      east <= 180 &&
      south >= -90 &&
      north <= 90 &&
      width > 0 &&
      height > 0 &&
      width <= .35 &&
      height <= .35 &&
      width * height <= .05;
  String get bbox =>
      [west, south, east, north].map((d) => d.toStringAsFixed(6)).join(',');
  bool near(TrafficBounds other) =>
      math.max((west - other.west).abs(), (east - other.east).abs()) <
          width * .08 &&
      math.max((south - other.south).abs(), (north - other.north).abs()) <
          height * .08;
}

enum TrafficLevel {
  clear('#22C55E', 'Thông thoáng'),
  moderate('#FACC15', 'Đông xe'),
  slow('#F97316', 'Di chuyển chậm'),
  heavy('#EF4444', 'Ùn tắc'),
  severe('#991B1B', 'Ùn tắc nghiêm trọng'),
  closed('#7C3AED', 'Đường đóng'),
  unknown('#94A3B8', 'Chưa rõ');

  const TrafficLevel(this.hex, this.label);
  final String hex, label;

  static TrafficLevel from(Map props) {
    if (props['closed'] == true || props['traversability'] == 'closed') {
      return closed;
    }
    final jam = props['jamFactor'];
    if (jam is! num || !jam.isFinite || jam < 0 || jam > 10) return unknown;
    if (jam < 3) return clear;
    if (jam < 6) return moderate;
    if (jam < 8) return slow;
    if (jam < 10) return heavy;
    return severe;
  }
}

class TrafficFailure implements Exception {
  const TrafficFailure(
    this.message, {
    this.block = false,
    this.limited = false,
  });
  final String message;
  final bool block, limited;
}

class TrafficService {
  const TrafficService(this.client);
  // The existing authenticated BRAG transport owns the session.
  final Dio? client;
  Future<TrafficJson> fetch(TrafficBounds area, CancelToken cancel) async {
    final http = client;
    if (http == null) {
      throw const TrafficFailure('Cần đăng nhập máy chủ BRAG', block: true);
    }
    try {
      final res = await http.get<TrafficJson>(
        '/api/v1/traffic/flow',
        queryParameters: {'bbox': area.bbox},
        cancelToken: cancel,
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
      final data = res.data;
      if (data == null ||
          data['type'] != 'FeatureCollection' ||
          data['features'] is! List) {
        throw const TrafficFailure('Dữ liệu giao thông không hợp lệ');
      }
      return data;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      final body = e.response?.data;
      final code = body is Map ? body['code'] : null;
      if (code == 'TRAFFIC_CONFIG') {
        throw const TrafficFailure('Chưa cấu hình HERE', block: true);
      }
      if (code == 'TRAFFIC_CREDENTIALS') {
        throw const TrafficFailure('Khóa HERE không hợp lệ', block: true);
      }
      if (code == 'TRAFFIC_PERMISSION') {
        throw const TrafficFailure('Chưa có quyền dùng HERE', block: true);
      }
      if (code == 'TRAFFIC_REGION') {
        throw const TrafficFailure('Khu vực chưa được hỗ trợ');
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.response?.statusCode == 504) {
        throw const TrafficFailure('Quá thời gian chờ');
      }
      throw switch (e.response?.statusCode) {
        400 => const TrafficFailure('Thử phóng to vùng xem'),
        401 => const TrafficFailure('Vui lòng đăng nhập lại', block: true),
        403 => const TrafficFailure('Không có quyền truy cập', block: true),
        429 => const TrafficFailure(
          'Đã đạt giới hạn. Thử lại sau',
          limited: true,
        ),
        null => const TrafficFailure('Không kết nối được máy chủ'),
        _ => const TrafficFailure('Tạm thời không có dữ liệu'),
      };
    }
  }
}
