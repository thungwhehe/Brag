import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/ui/ride_map.dart';
import 'package:bragapp/core/ui/widgets.dart';
import 'package:bragapp/features/passenger/passenger_screens.dart';
import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/place_search.dart';
import 'package:bragapp/app/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Goong sends encoded search, resolves coordinates and decodes road route',
    () async {
      final dio = Dio();
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            final data = switch (request.path.split('/').last) {
              'autocomplete' => {
                'status': 'OK',
                'predictions': [
                  {'place_id': 'p1', 'description': 'Hà Nội & phố'},
                ],
              },
              'Geocode' => {
                'results': [
                  {
                    'formatted_address': '12 ngõ 45',
                    'geometry': {
                      'location': {'lat': 21.5, 'lng': 105.5},
                    },
                  },
                ],
              },
              'detail' => {
                'status': 'OK',
                'result': {
                  'geometry': {
                    'location': {'lat': 21, 'lng': 105},
                  },
                },
              },
              _ => {
                'routes': [
                  {
                    'overview_polyline': {
                      'points': '_p~iF~ps|U_ulLnnqC_mqNvxq`@',
                    },
                  },
                ],
              },
            };
            handler.resolve(Response(requestOptions: request, data: data));
          },
        ),
      );
      final service = GoongService(dio: dio, apiKey: 'test-only');
      addTearDown(service.dispose);
      expect(await service.autocomplete('ab'), isEmpty);
      expect(requests, isEmpty);
      final suggestions = await service.autocomplete('Hà Nội & phố');
      expect(requests.last.queryParameters['input'], 'Hà Nội & phố');
      expect(requests.last.queryParameters['api_key'], 'test-only');
      final place = await service.detail(suggestions.single);
      expect(place.lat, 21);
      expect(place.lng, 105);
      final pin = await service.describePin(place);
      expect(pin.lat, place.lat);
      expect(pin.lng, place.lng);
      expect(pin.label, 'Gần 12 ngõ 45');
      final route = await service.directions(Place.pickup, Place.destination);
      expect(route.length, 3);
      expect(route.first.lat, 38.5);
      expect(route.last.lng, -126.453);
      expect(requests.last.path, 'https://rsapi.goong.io/Direction');
      expect(requests.last.queryParameters['origin'], '21.0049,105.8431');
      expect(requests.last.queryParameters['destination'], '21.0171,105.8413');
      expect(requests.last.queryParameters['vehicle'], 'car');
      await service.route(
        Place.pickup,
        Place.destination,
        vehicleType: VehicleType.motorbike,
      );
      expect(requests.last.queryParameters['vehicle'], 'bike');
    },
  );

  test(
    'uses detailed steps, deduplicates joins and falls back for missing steps',
    () {
      const first = '_p~iF~ps|U_ulLnnqC';
      const second = '_flwFn`faV_mqNvxq`@';
      final route = <String, dynamic>{
        'overview_polyline': {'points': first},
        'legs': [
          {
            'steps': [
              {
                'polyline': {'points': first},
              },
              {
                'polyline': {'points': second},
              },
            ],
          },
        ],
      };
      final points = routeGeometry(route);
      expect(points.length, 3);
      expect(points.last.lat, 43.252);
      expect(points.last.lng, -126.453);
      route['legs'] = [
        {
          'steps': [
            {
              'polyline': {'points': first},
            },
            <String, dynamic>{},
          ],
        },
      ];
      expect(routeGeometry(route).length, 2);
    },
  );

  test('Directions response retains road geometry and sums real distance and duration', () {
    final route = GoongRoute.fromJson({
      'overview_polyline': {'points': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
      'legs': [
        {
          'distance': {'value': 1000},
          'duration': {'value': 120},
        },
        {
          'distance': {'value': 676},
          'duration': {'value': 317},
        },
      ],
    });
    expect(route.points.length, 3);
    expect(route.distanceMeters, 1676);
    expect(route.durationSeconds, 437);
    expect(() => route.points.clear(), throwsUnsupportedError);
  });

  test('API errors do not expose a key or request URL', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) => h.reject(DioException(requestOptions: r)),
      ),
    );
    final service = GoongService(dio: dio, apiKey: 'secret');
    addTearDown(service.dispose);
    await expectLater(
      service.autocomplete('Hanoi'),
      throwsA(
        isA<AppFailure>().having(
          (e) => e.message.contains('secret'),
          'contains key',
          false,
        ),
      ),
    );
    expect(() => decodePolyline('_'), throwsFormatException);
  });

  testWidgets(
    'asks pickup before destination, keeps one map, supports editing and swapping',
    (tester) async {
      final service = SearchService();
      final repo = MockBragRepository(
        store: MemorySessionStore(),
        delay: Duration.zero,
        seedDriverOffer: false,
      );
      addTearDown(service.dispose);
      addTearDown(repo.dispose);
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goongProvider.overrideWithValue(service),
            repositoryProvider.overrideWithValue(repo),
            mapTilesProvider.overrideWithValue(false),
          ],
          child: const MaterialApp(home: PassengerHome()),
        ),
      );
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Bạn muốn được đón ở đâu?'), findsOneWidget);
      expect(find.text('Bạn muốn đi đâu?'), findsNothing);
      RideMap map() => tester.widget<RideMap>(find.byType(RideMap));
      final mapElement = tester.element(find.byType(RideMap));
      expect(map().showDestination, isFalse);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Xác nhận điểm đón'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'Hanoi');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.tap(find.text('Hanoi result'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn muốn đi đâu?'), findsNothing);
      await tester.tap(find.text('Xác nhận điểm đón'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn muốn đi đâu?'), findsOneWidget);
      expect(tester.element(find.byType(RideMap)), same(mapElement));
      expect(map().pickup.label, 'Hanoi result');
      expect(map().showDestination, isFalse);
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Saigon');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.tap(find.text('Saigon result'));
      await tester.pumpAndSettle();
      expect(map().pickup.label, 'Hanoi result');
      expect(map().destination.label, 'Saigon result');
      expect(map().focus, same(map().destination));
      // The route waits for the confirmed destination, not each pin move.
      expect(map().showRoute, isFalse);
      await tester.tap(find.text('Xác nhận điểm đến'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn loại xe'), findsOneWidget);
      expect(find.text('Đặt xe'), findsOneWidget);
      expect(map().showRoute, isTrue);
      expect(map().showRouteEstimate, isFalse);
      // The points were just confirmed: the vehicle step does not repeat them.
      expect(find.byType(RoutePointButton), findsNothing);
      expect(find.byTooltip('Đổi điểm đón và điểm đến'), findsNothing);
      final arrival = find.textContaining(RegExp(r'^[0-9]{2}:[0-9]{2}$'));
      final steps = find.text('Chỉ đường');
      map().onRouteLoaded!(
        GoongRoute.fromJson({
          'overview_polyline': {'points': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
          'summary': ' ',
          'legs': [
            {
              'distance': {'value': 5400},
              'duration': {'value': 900},
            },
            {},
          ],
        }),
      );
      await tester.pump();
      expect(arrival, findsNothing);
      expect(steps, findsNothing);

      map().onRouteLoaded!(
        GoongRoute.fromJson({
          'overview_polyline': {'points': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
          'summary': '<b>Nguyễn Lương Bằng, Xã Đàn</b>',
          'legs': [
            {
              'distance': {'value': 5400},
              'duration': {'value': 900},
              'steps': [
                {
                  'start_location': {'lat': 21.0144, 'lng': 105.8294},
                  'html_instructions':
                      'Bắt đầu đi từ Ngõ 161 Nguyễn Lương Bằng',
                },
                {
                  'start_location': {'lat': 21.0186, 'lng': 105.827},
                  'html_instructions': 'Rẽ phải vào <b>Xã Đàn</b>',
                },
              ],
            },
          ],
        }),
      );
      await tester.pump();
      final details = find.text('15 phút');
      expect(find.text('5,4 km'), findsOneWidget);
      expect(find.text('Dự kiến đến'), findsOneWidget);
      expect(
        find.byTooltip('Nếu đi ngay, chưa tính thời gian chờ xe'),
        findsOneWidget,
      );
      expect(details, findsOneWidget);
      expect(arrival, findsOneWidget);
      expect(find.text('Nguyễn Lương Bằng, Xã Đàn'), findsOneWidget);
      expect(steps, findsNothing);
      expect(
        find.text('Bắt đầu đi từ Ngõ 161 Nguyễn Lương Bằng'),
        findsNothing,
      );
      expect(find.text('Rẽ phải vào Xã Đàn'), findsNothing);
      expect(find.text('Lộ trình dự kiến'), findsNothing);
      expect(
        find.descendant(of: find.byType(RideMap), matching: details),
        findsNothing,
      );

      final durationLabel = find.text('Thời gian');
      final distanceLabel = find.text('Quãng đường');
      expect(
        tester.getTopLeft(durationLabel).dy,
        tester.getTopLeft(distanceLabel).dy,
      );
      final heading = find
          .ancestor(of: durationLabel, matching: find.byType(Row))
          .first;
      expect(
        tester.getCenter(details).dx,
        closeTo(tester.getCenter(heading).dx, 1),
      );

      map().onRouteLoaded!(
        GoongRoute(points: [], distanceMeters: 900, durationSeconds: 300),
      );
      await tester.pump();
      expect(find.text('900 m'), findsOneWidget);
      expect(find.text('5 phút'), findsOneWidget);
      expect(find.text('5,4 km'), findsNothing);

      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(distanceLabel).dy,
        greaterThan(tester.getBottomLeft(durationLabel).dy),
      );
      expect(tester.takeException(), isNull);
      tester.platformDispatcher.clearTextScaleFactorTestValue();

      map().onRouteLoaded!(
        GoongRoute(points: [], distanceMeters: 5400, durationSeconds: 86400),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(RegExp(r'^Ngày [0-9]+/[0-9]+$')),
        findsOneWidget,
      );
      expect(arrival, findsOneWidget);

      // Going back from the vehicle step edits the destination.
      await tester.tap(find.byTooltip('Đổi điểm đến'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn loại xe'), findsNothing);
      expect(distanceLabel, findsNothing);
      expect(arrival, findsNothing);
      expect(steps, findsNothing);
      expect(map().pickup.label, 'Hanoi result');
      expect(map().focus, same(map().destination));
      await tester.enterText(find.byType(TextField), 'Danang');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.tap(find.text('Danang result'));
      await tester.pumpAndSettle();
      expect(map().focus, same(map().destination));
      expect(map().focus?.lat, 16);
      expect(map().pickup.label, 'Hanoi result');
      map().onTap!(const Place('Điểm trên bản đồ', 10.5, 106.5));
      await tester.pump();
      expect(map().pickup.label, 'Hanoi result');
      expect(map().destination.lat, 10.5);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Điểm trên bản đồ',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('search debounces typing and selects a place', (tester) async {
    final service = SearchService();
    Place? selected;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [goongProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Scaffold(
            body: PlaceSearch(pickup: true, onSelected: (p) => selected = p),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Hanoi');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), 'Saigon');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(service.queries, ['Saigon']);
    await tester.tap(find.text('Saigon result'));
    await tester.pumpAndSettle();
    expect(selected?.lat, 10);
    expect(find.text('Saigon result'), findsOneWidget);
    service.dispose();
  });
}

class SearchService extends GoongService {
  final queries = <String>[];
  @override
  Future<List<GoongSuggestion>> autocomplete(
    String input, {
    Place? near,
    String? token,
    double? radius,
  }) async {
    queries.add(input);
    return [GoongSuggestion('p', '$input result')];
  }

  @override
  Future<Place> detail(GoongSuggestion suggestion) async =>
      Place(suggestion.description, switch (suggestion.description) {
        'Hanoi result' => 21,
        'Danang result' => 16,
        _ => 10,
      }, 106);
}
