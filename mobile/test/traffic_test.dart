import 'dart:async';
import 'dart:math' as math;

import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/data/route_traffic.dart';
import 'package:bragapp/core/data/traffic_service.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/passenger/route_choices.dart';
import 'package:bragapp/core/ui/traffic_controller.dart';
import 'package:bragapp/core/ui/traffic_controls.dart';
import 'package:bragapp/core/ui/traffic_layer.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

const _area = TrafficBounds(105.830, 20.995, 105.855, 21.018);
const _other = TrafficBounds(105.860, 20.995, 105.885, 21.018);
TrafficJson _data([String name = 'Đại Cồ Việt']) => {
  'type': 'FeatureCollection',
  'sourceUpdated': '2026-01-01T02:00:00Z',
  'features': [
    {
      'type': 'Feature',
      'properties': <String, dynamic>{'description': name, 'jamFactor': 6},
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          [105.84, 21.0],
          [105.85, 21.01],
        ],
      },
    },
  ],
};

class _Flow extends TrafficService {
  _Flow() : super(null);
  final tokens = <CancelToken>[];
  final work = <Completer<TrafficJson>>[];
  @override
  Future<TrafficJson> fetch(TrafficBounds area, CancelToken cancel) {
    tokens.add(cancel);
    final job = Completer<TrafficJson>();
    work.add(job);
    return job.future;
  }
}

class _View implements TrafficRenderer {
  TrafficBounds area = _area;
  double zoom = 13;
  RouteTrafficIndex? data;
  @override
  Future<TrafficViewport?> viewport() async => (zoom: zoom, bounds: area);
  @override
  Future<void> display(RouteTrafficIndex? collection) async {
    data = collection;
  }
}

class _Map extends Fake implements ml.MapLibreMapController {
  int sources = 0, layers = 0, writes = 0;
  String? source, layer, anchor;
  double? minimum;
  ml.LineLayerProperties? line;
  TrafficJson? data;
  @override
  ml.CameraPosition get cameraPosition =>
      const ml.CameraPosition(target: ml.LatLng(21, 105.84), zoom: 15);
  @override
  Future<ml.LatLng> toLatLng(math.Point p) async =>
      ml.LatLng(21.03 - p.y * .0001, 105.83 + p.x * .0001);
  @override
  Future<void> addSource(
    String sourceId,
    ml.SourceProperties properties,
  ) async {
    source = sourceId;
    sources++;
  }

  @override
  Future<void> addLineLayer(
    String sourceId,
    String layerId,
    ml.LineLayerProperties properties, {
    String? belowLayerId,
    String? sourceLayer,
    double? minzoom,
    double? maxzoom,
    dynamic filter,
    bool enableInteraction = true,
  }) async {
    layer = layerId;
    anchor = belowLayerId;
    minimum = minzoom;
    line = properties;
    layers++;
  }

  @override
  Future<void> setGeoJsonSource(String sourceId, TrafficJson geojson) async {
    data = geojson;
    writes++;
  }
}

void main() {
  testWidgets(
    'route picker shares a single traffic request and clears on zoom, failure and toggle',
    (tester) async {
      final api = _Flow(), view = _View();
      final ctrl = TrafficController(() => api)..attach(view);
      addTearDown(ctrl.dispose);
      const a = Place('A', 21, 105.84), b = Place('B', 21.01, 105.85);
      final route = GoongRoute(
        points: [a, b],
        distanceMeters: 1520,
        durationSeconds: 300,
      );
      final other = GoongRoute(
        points: [b, a],
        distanceMeters: 1520,
        durationSeconds: 360,
      );
      GoongRoute? picked;
      Widget screen(List<GoongRoute> routes) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RouteChoices(
              traffic: ctrl,
              selected: route,
              alternatives: routes,
              onSelected: (r) => picked = r,
            ),
          ),
        ),
      );
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(screen([route, other]));
      expect(find.byType(ChoiceChip), findsNWidgets(2));
      expect(api.tokens, isEmpty);
      ctrl.toggle();
      await tester.pump();
      api.work.single.complete(_data());
      await tester.pumpAndSettle();
      expect(find.textContaining('Di chuyển chậm'), findsOneWidget);
      expect(find.text('Chưa có dữ liệu'), findsOneWidget);
      await tester.tap(find.text('Tuyến 2 · 6 phút'));
      await tester.pumpAndSettle();
      expect(picked, same(other));
      await tester.tap(
        find.byTooltip('Chi tiết giao thông · Tuyến 1 · 5 phút'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đại Cồ Việt'), findsOneWidget);
      expect(find.textContaining('100% tuyến'), findsOneWidget);
      expect(picked, same(other));
      Navigator.pop(tester.element(find.text('Đại Cồ Việt')));
      await tester.pumpAndSettle();
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(screen([route]));
      await tester.pumpAndSettle();
      expect(find.text('Giao thông'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(api.tokens, hasLength(1));
      view.zoom = 10;
      ctrl.idle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(ctrl.flow, isNull);
      expect(find.text('Phóng to để xem giao thông'), findsOneWidget);
      view.zoom = 14;
      ctrl.idle();
      await tester.pump(const Duration(seconds: 1));
      api.work.last.complete(_data());
      await tester.pumpAndSettle();
      expect(ctrl.flow, isNotNull);
      ctrl.refresh();
      await tester.pump();
      api.work.last.completeError(const TrafficFailure('Lỗi mạng'));
      await tester.pumpAndSettle();
      expect(ctrl.flow, isNull);
      expect(find.text('Lỗi mạng'), findsOneWidget);
      ctrl.toggle();
      await tester.pumpAndSettle();
      expect(find.text('Giao thông'), findsNothing);
      expect(find.text('Lỗi mạng'), findsNothing);
      expect(ctrl.flow, isNull);
    },
  );

  test('all thresholds and unavailable flow values', () {
    for (final entry in <double, String>{
      0: '#22C55E',
      2.99: '#22C55E',
      3: '#FACC15',
      5.99: '#FACC15',
      6: '#F97316',
      7.99: '#F97316',
      8: '#EF4444',
      9.99: '#EF4444',
      10: '#991B1B',
    }.entries) {
      expect(TrafficLevel.from({'jamFactor': entry.key}).hex, entry.value);
    }
    for (final value in [null, -1, 11, '0', double.nan]) {
      expect(TrafficLevel.from({'jamFactor': value}), TrafficLevel.unknown);
    }
    expect(
      TrafficLevel.from({'jamFactor': 10, 'traversability': 'closed'}),
      TrafficLevel.closed,
    );
    expect(TrafficLevel.from({'closed': true}), TrafficLevel.closed);
  });

  testWidgets(
    'only visible corners, one route source across repeated toggles',
    (tester) async {
      final map = _Map(), api = _Flow();
      final layer = TrafficLayer(
        map,
        () => const Rect.fromLTRB(0, 60, 390, 380),
        belowLayer: 'brag-navigation-arrow',
      );
      final area = (await layer.viewport())!.bounds;
      expect(area.bbox, '105.830000,20.992000,105.869000,21.024000');
      await layer.setPath(const [
        Place('A', 21, 105.84),
        Place('B', 21.01, 105.85),
      ]);
      final ctrl = TrafficController(() => api);
      ctrl.toggle();
      await tester.pump(const Duration(seconds: 2));
      expect(api.tokens, isEmpty);
      expect(ctrl.message, contains('Chọn lộ trình'));
      ctrl.toggle();
      ctrl.attach(layer);
      addTearDown(ctrl.dispose);
      expect(ctrl.enabled, isFalse);
      ctrl.idle();
      await tester.pump(const Duration(minutes: 10));
      expect(api.tokens, isEmpty);
      for (var i = 0; i < 3; i++) {
        ctrl.toggle();
        await tester.pump();
        api.work.last.complete(_data());
        await tester.pump();
        expect(
          map.data!['features'][0]['properties']['trafficColor'],
          '#F97316',
        );
        expect(ctrl.updated, isNotNull);
        ctrl.toggle();
        await tester.pump();
        expect(map.data!['features'], isEmpty);
      }
      expect(map.source, 'here-traffic-source');
      expect(map.layer, 'here-traffic-layer');
      expect(map.anchor, 'brag-navigation-arrow');
      expect(map.minimum, 12);
      expect(map.line?.lineCap, 'round');
      expect(map.line?.lineJoin, 'round');
      expect(map.layers, 2);
      expect(map.sources, 1);
      expect(map.writes, 6);
      expect(api.tokens.length, 3);
    },
  );

  testWidgets(
    'zoom, debounce, duplicate suppression, cancellation and stale responses',
    (tester) async {
      final api = _Flow(), view = _View()..zoom = 11;
      final ctrl = TrafficController(() => api)
        ..attach(view)
        ..toggle();
      addTearDown(ctrl.dispose);
      await tester.pump();
      expect(api.tokens, isEmpty);
      view.zoom = 12;
      ctrl.idle();
      await tester.pump(const Duration(milliseconds: 600));
      ctrl.idle();
      await tester.pump(const Duration(milliseconds: 799));
      expect(api.tokens, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(api.tokens.length, 1);
      view.area = const TrafficBounds(105.8301, 20.995, 105.8551, 21.018);
      ctrl.idle();
      await tester.pump(const Duration(seconds: 1));
      expect(api.tokens.length, 1);
      view.area = _other;
      ctrl.idle();
      await tester.pump(const Duration(seconds: 1));
      expect(api.tokens.first.isCancelled, isTrue);
      expect(api.tokens.length, 2);
      final newData = _data('new');
      newData['features'][0]['geometry']['coordinates'] = [
        [105.87, 21.0],
        [105.88, 21.01],
      ];
      api.work.last.complete(newData);
      await tester.pump();
      api.work.first.complete(_data('old'));
      await tester.pump();
      expect(
        view.data!
            .matchPath(const [Place('', 21, 105.87), Place('', 21.01, 105.88)])
            .stretches
            .single
            .street,
        'new',
      );
      await tester.pump(const Duration(minutes: 12));
      expect(api.tokens.length, 2);
      view.zoom = 10;
      ctrl.idle();
      await tester.pump(const Duration(seconds: 1));
      expect(view.data, isNull);
      ctrl.toggle();
      ctrl.idle();
      await tester.pump(const Duration(minutes: 1));
      expect(api.tokens.length, 2);
    },
  );

  testWidgets(
    'background and disposal cancel requests, no retries on denied credentials',
    (tester) async {
      final api = _Flow(), view = _View();
      final ctrl = TrafficController(() => api, autoRefresh: true)
        ..attach(view)
        ..toggle();
      await tester.pump();
      ctrl.pause(true);
      expect(api.tokens.first.isCancelled, isTrue);
      ctrl.idle();
      await tester.pump(const Duration(minutes: 10));
      expect(api.tokens.length, 1);
      ctrl.pause(false);
      await tester.pump(const Duration(seconds: 1));
      expect(api.tokens.length, 2);
      api.work.last.complete(_data());
      await tester.pump();
      await tester.pump(const Duration(minutes: 5));
      expect(api.tokens.length, 3);
      api.work.last.completeError(
        const TrafficFailure('unauthorized', block: true),
      );
      await tester.pump();
      view.area = _other;
      ctrl.idle();
      await tester.pump(const Duration(minutes: 12));
      expect(api.tokens.length, 3);
      ctrl.toggle();
      ctrl.toggle();
      await tester.pump();
      ctrl.dispose();
      expect(api.tokens.last.isCancelled, isTrue);
    },
  );

  test(
    'client sends only the visible bbox to BRAG, handles server failures',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://brag.invalid'));
      addTearDown(dio.close);
      var status = 200;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            expect(o.uri.host, 'brag.invalid');
            expect(o.uri.path, '/api/v1/traffic/flow');
            expect(o.queryParameters, {'bbox': _area.bbox});
            final response = Response<TrafficJson>(
              requestOptions: o,
              data: status == 200 ? _data() : {},
              statusCode: status,
            );
            if (status == 200) {
              h.resolve(response);
            } else {
              h.reject(
                DioException.badResponse(
                  statusCode: status,
                  requestOptions: o,
                  response: response,
                ),
              );
            }
          },
        ),
      );
      final service = TrafficService(dio);
      expect(
        (await service.fetch(_area, CancelToken()))['type'],
        'FeatureCollection',
      );
      for (final code in [400, 401, 403, 429, 500, 504]) {
        status = code;
        await expectLater(
          service.fetch(_area, CancelToken()),
          throwsA(
            isA<TrafficFailure>()
                .having((e) => e.block, 'block', code == 401 || code == 403)
                .having((e) => e.limited, 'limit', code == 429),
          ),
        );
      }
    },
  );

  testWidgets(
    'Vietnamese traffic switch and segment details work on a phone and desktop',
    (tester) async {
      final api = _Flow(), view = _View();
      final ctrl = TrafficController(() => api)..attach(view);
      addTearDown(ctrl.dispose);
      for (final width in [320.0, 760.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Stack(
                  children: [
                    SizedBox(
                      width: width,
                      height: 460,
                      child: TrafficControls(
                        ctrl,
                        insets: EdgeInsets.zero,
                        navigating: false,
                      ),
                    ),
                    TextButton(
                      onPressed: () => showTrafficSegment(context, {
                        'description': 'Bạch Mai',
                        'speedKmh': 12,
                        'freeFlowKmh': 48,
                        'traversability': 'closed',
                      }),
                      child: const Text('Test'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byTooltip('Bật giao thông'));
        await tester.pump();
        api.work.last.complete(_data());
        await tester.pumpAndSettle();
        expect(find.textContaining('Chú giải'), findsOneWidget);
        await tester.tap(find.byTooltip('Tắt giao thông'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Test'));
        await tester.pumpAndSettle();
        for (final text in ['Bạch Mai', '12 km/h', '48 km/h', 'Đường đóng']) {
          expect(find.text(text), findsOneWidget);
        }
        await tester.tapAt(const Offset(380, 40));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'continuous motion suppresses pending reads and empty data clears the layer',
    (tester) async {
      final api = _Flow(), view = _View();
      final ctrl = TrafficController(() => api)
        ..attach(view)
        ..movementStarted()
        ..toggle();
      addTearDown(ctrl.dispose);
      await tester.pump(const Duration(seconds: 2));
      expect(api.tokens, isEmpty);
      ctrl.movementEnded();
      await tester.pump(const Duration(milliseconds: 450));
      ctrl.movementStarted();
      await tester.pump(const Duration(seconds: 1));
      expect(api.tokens, isEmpty);
      ctrl.movementEnded();
      await tester.pump(const Duration(milliseconds: 800));
      api.work.single.complete({'type': 'FeatureCollection', 'features': []});
      await tester.pump();
      expect(ctrl.message, contains('Chưa có dữ liệu'));
      expect(ctrl.updated, isNotNull);
      ctrl.refresh();
      await tester.pump();
      api.work.last.completeError(
        const TrafficFailure('limited', limited: true),
      );
      await tester.pump();
      ctrl.refresh();
      await tester.pump();
      expect(api.tokens.length, 2);
      expect(view.data, isNull);
    },
  );
}
