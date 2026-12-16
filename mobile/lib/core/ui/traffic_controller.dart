import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../data/traffic_service.dart';
import '../data/route_traffic.dart';

typedef TrafficViewport = ({double zoom, TrafficBounds bounds});

/// One renderer per loaded style. A disabled overlay has an empty source.
abstract interface class TrafficRenderer {
  Future<TrafficViewport?> viewport();
  Future<void> display(RouteTrafficIndex? flow);
}

class TrafficController extends ChangeNotifier {
  TrafficController(
    this.service, {
    this.autoRefresh = const bool.fromEnvironment(
      'TRAFFIC_AUTO_REFRESH',
      defaultValue: true,
    ),
    this.interval = const Duration(
      seconds: int.fromEnvironment(
        'TRAFFIC_REFRESH_SECONDS',
        defaultValue: 300,
      ),
    ),
  });

  final TrafficService Function() service;
  final bool autoRefresh;
  RouteTrafficIndex? _flow;
  RouteTrafficIndex? get flow => _flow;
  final Duration interval;
  TrafficRenderer? _renderer;
  Timer? _refresh;
  CancelToken? _request;
  bool _due = true;
  bool enabled = false, loading = false, _paused = false, _blocked = false;
  String? _message;
  String? get message => enabled && _renderer == null
      ? 'Chọn lộ trình để xem giao thông'
      : _message;
  DateTime? updated, sourceUpdated, _limitUntil;
  int _generation = 0;
  bool get _active => enabled && !_paused && !_blocked && _renderer != null;

  void attach(TrafficRenderer? renderer) {
    if (identical(_renderer, renderer)) return;
    _cancelRequest();
    if (enabled) unawaited(_display(null));
    _renderer = renderer;
    if (!enabled) return;
    // A style change replaces the renderer, not the refresh schedule.
    if (_flow != null) unawaited(_display(_flow));
    scheduleMicrotask(() {
      if (hasListeners) notifyListeners();
    });
    _startIfDue();
  }

  void toggle() {
    enabled = !enabled;
    _cancelRequest();
    _refresh?.cancel();
    _due = true;
    _message = null;
    updated = sourceUpdated = null;
    _flow = null;
    _blocked = false;
    notifyListeners();
    if (enabled) {
      _startIfDue();
    } else {
      unawaited(_display(null));
    }
  }

  void pause(bool value) {
    if (_paused == value) return;
    _paused = value;
    if (value) {
      _cancelRequest();
    } else {
      _startIfDue();
    }
  }

  // Only enabling the overlay or the clock makes a read due. If the map is
  // hidden at that time, resume with one read, never a backlog of missed ticks.
  void _startIfDue() {
    if (!_due || !_active) return;
    _due = false;
    if (autoRefresh && interval >= const Duration(minutes: 1)) {
      _refresh = Timer(interval, () {
        _due = true;
        _startIfDue();
      });
    }
    if (!loading) unawaited(_read());
  }

  void _cancelRequest() {
    _generation++;
    _request?.cancel();
    _request = null;
    loading = false;
  }

  Future<void> _display(RouteTrafficIndex? flow) async {
    try {
      await _renderer?.display(flow);
    } catch (_) {
      /* The style may already be gone. */
    }
  }

  Future<void> _read() async {
    final renderer = _renderer!;
    final id = _generation;
    loading = true;
    try {
      final view = await renderer.viewport();
      if (id != _generation) return;
      if (view == null || view.zoom < 12 || !view.bounds.valid) {
        throw TrafficFailure(
          view == null
              ? 'Không đọc được vùng xem'
              : 'Phóng to để xem giao thông',
        );
      }
      if (_limitUntil?.isAfter(DateTime.now()) == true) {
        throw const TrafficFailure('Đã đạt giới hạn. Thử lại sau');
      }
      final area = view.bounds;
      final token = _request = CancelToken();
      _message = null;
      notifyListeners();
      final data = await service().fetch(area, token);
      if (id != _generation) return;
      // Keep this snapshot's geographic bounds even if the camera has moved.
      final flow = RouteTrafficIndex(data, area);
      await renderer.display(flow);
      if (id != _generation) return;
      _flow = flow;
      updated = DateTime.now();
      sourceUpdated = DateTime.tryParse(data['sourceUpdated']?.toString() ?? '')
          ?.toLocal();
      if ((data['features'] as List).isEmpty) {
        _message = 'Chưa có dữ liệu khu vực này';
      }
    } catch (e) {
      if (id != _generation) return;
      _flow = null;
      updated = sourceUpdated = null;
      final error = e is TrafficFailure
          ? e
          : const TrafficFailure('Không hiển thị được giao thông');
      _blocked = error.block;
      if (error.limited) {
        _limitUntil = DateTime.now().add(const Duration(minutes: 1));
      }
      _message = error.message;
      await _display(null);
    } finally {
      if (id == _generation) {
        _request = null;
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _cancelRequest();
    _flow = null;
    _renderer = null;
    super.dispose();
  }
}
