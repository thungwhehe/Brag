import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/ui/ride_map.dart';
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
              'AutoComplete' => {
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
              'Detail' => {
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
      expect(find.text('Bạn muốn đến đâu?'), findsNothing);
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
      expect(find.text('Bạn muốn đến đâu?'), findsNothing);
      await tester.tap(find.text('Xác nhận điểm đón'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn muốn đến đâu?'), findsOneWidget);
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
      expect(map().showRoute, isTrue);
      await tester.tap(find.text('Xác nhận điểm đến'));
      await tester.pumpAndSettle();
      expect(find.text('Kiểm tra hành trình'), findsOneWidget);
      expect(find.text('Xem cước ước tính'), findsOneWidget);
      await tester.tap(find.byTooltip('Đổi điểm đón và điểm đến'));
      await tester.pumpAndSettle();
      expect(map().pickup.label, 'Saigon result');
      expect(map().destination.label, 'Hanoi result');
      await tester.tap(find.text('Điểm đến'));
      await tester.pumpAndSettle();
      map().onTap!(const Place('Điểm trên bản đồ', 10.5, 106.5));
      await tester.pump();
      expect(map().pickup.label, 'Saigon result');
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
  Future<List<GoongSuggestion>> autocomplete(String input) async {
    queries.add(input);
    return [GoongSuggestion('p', '$input result')];
  }

  @override
  Future<Place> detail(GoongSuggestion suggestion) async => Place(
    suggestion.description,
    suggestion.description.startsWith('Hanoi') ? 21 : 10,
    106,
  );
}
