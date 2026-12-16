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
    this.autoRefresh = const bool.fromEnvironment('TRAFFIC_AUTO_REFRESH'),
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
  Timer? _debounce, _refresh;
  CancelToken? _request;
  TrafficBounds? _requested;
  bool enabled = false, loading = false, _paused = false, _blocked = false;
  String? _message;
  String? get message => enabled && _renderer == null
      ? 'Chọn lộ trình để xem giao thông'
      : _message;
  DateTime? updated, sourceUpdated, _limitUntil;
  int _generation = 0, _view = 0;
  bool _moving = false;
  bool get _active => enabled && !_paused && !_blocked && _renderer != null;
  bool get canRefresh => enabled && _renderer != null && !_blocked && !loading;

  void attach(TrafficRenderer? renderer) {
    _stop();
    if (_renderer != null && enabled) unawaited(_clear());
    _renderer = renderer;
    if (!_blocked) _message = null;
    _moving = false;
    _requested = null;
    updated = sourceUpdated = null;
    _flow = null;
    if (enabled) {
      // Changing a map style can detach the renderer during widget build.
      scheduleMicrotask(() {
        if (hasListeners) notifyListeners();
      });
    }
    if (_active) idle();
  }

  void toggle() {
    enabled = !enabled;
    _stop();
    _requested = null;
    _message = null;
    updated = sourceUpdated = null;
    _flow = null;
    _blocked = false;
    notifyListeners();
    if (enabled) {
      unawaited(_read());
    } else {
      unawaited(_clear());
    }
  }

  void pause(bool value) {
    if (_paused == value) return;
    _paused = value;
    if (value) {
      if (loading) _requested = null;
      _stop();
    } else if (_active) {
      idle();
      _schedule();
    }
  }

  // Movement only invalidates pending reads. Fetching is driven by moveend.
  void movementStarted() {
    if (_moving) return;
    _moving = true;
    _view++;
    _debounce?.cancel();
  }

  void movementEnded() {
    _moving = false;
    idle();
  }

  void idle() {
    if (!_active || _moving) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _read);
  }

  void refresh() {
    if (!canRefresh) return;
    _debounce?.cancel();
    if (_paused) {
      _requested = null;
      return;
    }
    unawaited(_read(force: true));
  }

  void _schedule() {
    _refresh?.cancel();
    if (autoRefresh && _active && interval >= const Duration(minutes: 1)) {
      _refresh = Timer(interval, refresh);
    }
  }

  void _stop() {
    _view++;
    _generation++;
    _debounce?.cancel();
    _refresh?.cancel();
    _request?.cancel();
    _request = null;
    loading = false;
  }

  Future<void> _clear() async {
    try {
      await _renderer?.display(null);
    } catch (_) {
      /* The style may already be gone. */
    }
  }

  Future<void> _read({bool force = false}) async {
    if (!_active || _moving) return;
    final renderer = _renderer!;
    final check = ++_view;
    TrafficViewport? view;
    try {
      view = await renderer.viewport();
    } catch (_) {
      /* handled below */
    }
    if (check != _view || !_active) return;
    if (view == null || view.zoom < 12 || !view.bounds.valid) {
      _stop();
      _requested = null;
      updated = sourceUpdated = null;
      _flow = null;
      _message = view == null
          ? 'Không đọc được vùng xem'
          : 'Phóng to để xem giao thông';
      notifyListeners();
      await _clear();
      return;
    }
    final area = view.bounds;
    if (_limitUntil?.isAfter(DateTime.now()) == true) {
      _flow = null;
      _message = 'Đã đạt giới hạn. Thử lại sau';
      notifyListeners();
      await _clear();
      return;
    }
    if (!force && _requested?.near(area) == true) return;
    _stop();
    final id = _generation;
    _requested = area;
    final token = _request = CancelToken();
    _flow = null;
    loading = true;
    _message = null;
    notifyListeners();
    try {
      final data = await service().fetch(area, token);
      if (id != _generation) return;
      // A response can arrive while a new camera idle event is being debounced.
      final visible = await renderer.viewport();
      if (id != _generation) return;
      if (_moving ||
          visible == null ||
          visible.zoom < 12 ||
          !area.near(visible.bounds)) {
        _requested = null;
        idle();
        return;
      }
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
      await _clear();
    } finally {
      if (id == _generation) {
        _request = null;
        loading = false;
        _schedule();
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _stop();
    _flow = null;
    _renderer = null;
    super.dispose();
  }
}
