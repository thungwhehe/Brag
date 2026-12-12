import 'dart:convert';

import 'package:bragapp/app/providers.dart';
import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/core/ui/place_search.dart';
import 'package:bragapp/features/carpool/carpool_route.dart';
import 'package:bragapp/features/carpool/carpool_repository.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final calls = <RequestOptions>[];
  late GoongService service;
  const overview = '_p~iF~ps|U_ulLnnqC';
  setUp(() {
    calls.clear();
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          final body = switch (r.uri.path) {
            '/v2/place/autocomplete' => {
              'predictions': [
                {
                  'description': 'Đại học Bách Khoa',
                  'place_id': 'school',
                  'distance_meters': 120,
                  'has_children': true,
                },
              ],
            },
            '/v2/place/children' => {
              'predictions': [
                {'description': 'Cổng Giải Phóng', 'place_id': 'gate'},
              ],
            },
            '/v2/place/detail' => {
              'result': {
                'geometry': {
                  'location': {'lat': 21.0, 'lng': 105.85},
                },
              },
            },
            '/DistanceMatrix' => {
              'rows': [
                {
                  'elements': [
                    {
                      'status': 'OK',
                      'duration': {'value': 1},
                    },
                    {'status': 'NOT_FOUND'},
                  ],
                },
                {
                  'elements': [
                    {
                      'status': 'OK',
                      'duration': {'value': 9},
                    },
                    {
                      'status': 'OK',
                      'duration': {'value': 0},
                    },
                  ],
                },
              ],
            },
            '/Direction' => {
              'routes': [
                {
                  'overview_polyline': {'points': overview},
                  'legs': [
                    for (final s in [60, 120])
                      {
                        'distance': {'value': 500},
                        'duration': {'value': s},
                      },
                  ],
                },
              ],
            },
            _ => throw StateError(r.uri.path),
          };
          h.resolve(Response(requestOptions: r, statusCode: 200, data: body));
        },
      ),
    );
    service = GoongService(dio: dio, apiKey: 'test');
  });
  tearDown(() => service.dispose());

  testWidgets('pickup resolves a chosen gate with a single search session', (
    tester,
  ) async {
    Place? selected;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [goongProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Scaffold(
            body: PlaceSearch(
              pickup: true,
              near: Place.pickup,
              onSelected: (p) => selected = p,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Bách Khoa');
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pumpAndSettle();
    final query = calls.single.queryParameters;
    expect(query['location'], '21.0049,105.8431');
    expect(query['limit'], 5);
    expect(query['sessiontoken'], isNotEmpty);
    await tester.tap(find.text('Đại học Bách Khoa'));
    await tester.pumpAndSettle();
    expect(calls.last.queryParameters['parent_id'], 'school');
    expect(selected, isNull);
    await tester.tap(find.text('Cổng Giải Phóng'));
    await tester.pumpAndSettle();
    expect(calls.last.queryParameters['place_id'], 'gate');
    expect(calls.last.queryParameters['sessiontoken'], query['sessiontoken']);
    expect(selected?.label, 'Cổng Giải Phóng');
    expect(selected?.lng, 105.85);
  });

  test(
    'road digest is stable across vehicle quotes and route lookups',
    () async {
      final route = (await service.alternatives(
        Place.pickup,
        Place.destination,
        VehicleType.motorbike,
      )).single;
      expect(calls.single.queryParameters['alternatives'], 'true');
      expect(calls.single.queryParameters['vehicle'], 'bike');
      expect(route.id, sha256.convert(utf8.encode(overview)).toString());
      final booked = await service.bookedRoute(
        Place.pickup,
        Place.destination,
        VehicleType.car4,
        route.id!,
      );
      expect(booked.id, route.id);
      expect(calls.last.queryParameters['vehicle'], 'car');
    },
  );
  test('multi-stop route requires a leg for every destination', () async {
    const stops = [
      Place.pickup,
      Place.destination,
      Place('Hồ', 21.0286, 105.8543),
    ];
    final route = await service.itinerary(stops);
    expect(
      calls.single.queryParameters['destination'],
      '21.0171,105.8413;21.0286,105.8543',
    );
    expect(route.durationSeconds, 180);
    expect(route.legSeconds, [60, 120]);
    expect(route.distanceMeters, 1000);
    await expectLater(
      service.itinerary([...stops, Place.pickup]),
      throwsA(isA<AppFailure>()),
    );
  });
  test(
    'matrix preserves direction and marks missing edges unreachable',
    () async {
      final times = await service.matrix([Place.pickup, Place.destination]);
      expect(times[0][1], double.infinity);
      expect(times[1][0], 9);
      expect(
        calls.single.queryParameters['origins'],
        calls.single.queryParameters['destinations'],
      );
      await expectLater(
        service.matrix([Place.pickup]),
        throwsA(isA<AppFailure>()),
      );
    },
  );
  test(
    'fixed endpoints, asymmetric costs and a globally cheaper pickup order',
    () {
      expect(
        pickupOrder([
          [0, 1, 2, 0],
          [1, 0, 1, 1],
          [1, 1, 0, 20],
          [0, 2, 1, 0],
        ]),
        [2, 1],
      );
      expect(
        pickupOrder([
          [0, double.infinity, 0],
          [0, 0, 1],
          [0, 0, 0],
        ]),
        isNull,
      );
      expect(
        pickupOrder([
          [0, 1],
          [0],
        ]),
        isNull,
      );
      expect(pickupOrder(List.generate(10, (_) => List.filled(10, 1.0))), [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
      ]);
    },
  );

  test(
    'shared pickups and the two endpoints do not create zero-length detours',
    () async {
      const end = Place('Hồ', 21.0286, 105.8543);
      final trip = CarpoolTrip.fromJson({
        'id': 1,
        'driver': {},
        'origin': placeJson(Place.pickup),
        'destination': placeJson(end),
        'departureTime': '2026-12-15T08:00:00',
        'availableSeats': 0,
        'totalSeats': 4,
        'pricePerSeat': 20000,
        'status': 'FULL',
      });
      final plan = await PoolPlan.load(service, trip, const [
        (name: 'Lan', place: Place.destination),
        (name: 'An', place: Place.pickup),
        (name: 'Hà', place: Place.destination),
        (name: 'Minh', place: end),
      ]);
      expect(plan.stops.map((s) => s.name), ['An', 'Lan, Hà', 'Minh']);
      expect([for (var i = 0; i < 3; i++) plan.secondsTo(i)], [0, 60, 180]);
      expect(calls.length, 2);
      expect(
        calls.last.queryParameters['destination'],
        '21.0171,105.8413;21.0286,105.8543',
      );
    },
  );
}
