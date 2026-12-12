// Local preview API. The production Spring contract is separate.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bragapp/core/data/mock_brag_repository.dart';
import 'package:bragapp/core/data/preview_json.dart';
import 'package:bragapp/core/models.dart';

final store = MemorySessionStore();
final repo = MockBragRepository(
  store: store,
  delay: Duration.zero,
  simulateLocation: false,
);
final sessions = <String, String>{};
final random = Random.secure();

Json snapshot(Account user) {
  final rides = repo.rides
      .where(
        (ride) =>
            user.role == AppRole.admin ||
            ride.passengerId == user.id ||
            ride.driverId == user.id ||
            (ride.status == RideStatus.dispatching &&
                ride.offeredTo == user.id),
      )
      .toList();
  final visible = {
    user.id,
    for (final ride in rides) ...[ride.passengerId, ride.driverId],
  };
  return {
    'user': accountJson(user),
    'accounts': repo.accounts
        .where((a) => user.role == AppRole.admin || visible.contains(a.id))
        .map(accountJson)
        .toList(),
    'rides': rides
        .map(
          (r) => rideJson(
            r,
            sharePositions: user.id == r.passengerId || user.id == r.driverId,
          ),
        )
        .toList(),
  };
}

Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  stdout.writeln(server.port);
  // Process requests serially. The preview repository's signed-in user is
  // restored for each request, and dispatch timers share the same state.
  await for (final request in server) {
    final response = request.response..headers.contentType = ContentType.json;
    Json result;
    try {
      result = await handle(request);
    } on AppFailure catch (e) {
      response.statusCode = 409;
      result = {'error': e.message};
    } on FormatException {
      response.statusCode = 400;
      result = {'error': 'Dữ liệu không hợp lệ.'};
    } on TypeError {
      response.statusCode = 400;
      result = {'error': 'Dữ liệu không hợp lệ.'};
    } catch (e) {
      response.statusCode = 500;
      result = {'error': 'Máy chủ chạy thử gặp lỗi.'};
    }
    response.write(jsonEncode(result));
    await response.close();
  }
}

Future<Json> handle(HttpRequest request) async {
  if (request.method != 'POST' || request.uri.path != '/preview-api') {
    request.response.statusCode = 404;
    return {'error': 'Không tìm thấy yêu cầu.'};
  }
  final input = jsonDecode(await utf8.decoder.bind(request).join()) as Json;
  final action = input['action'] as String;
  if (action == 'login') {
    final user = await repo.login(input['email'], input['password']);
    final token = base64Url.encode(
      List.generate(32, (_) => random.nextInt(256)),
    );
    sessions[token] = user.id;
    return {...snapshot(user), 'token': token};
  }
  if (action == 'register') {
    await repo.register(
      name: input['name'],
      email: input['email'],
      phone: input['phone'],
      password: input['password'],
    );
    return {};
  }
  final auth = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
  final token = auth.startsWith('Bearer ') ? auth.substring(7) : '';
  await store.write(sessions[token]);
  final user = await repo.restoreSession();
  if (user == null) {
    request.response.statusCode = 401;
    return {'error': 'Phiên chạy thử đã hết hạn. Vui lòng đăng nhập lại.'};
  }

  Json result = {};
  switch (action) {
    case 'snapshot':
      break;
    case 'logout':
      sessions.remove(token);
      if (user.role == AppRole.passenger) await repo.stopSharingLocation();
      await repo.logout();
      return {};
    case 'estimate':
      return fareJson(
        await repo.estimate(
          readPlace(input['from']),
          readPlace(input['to']),
          road: input['routeId'] == null
              ? null
              : (
                  id: input['routeId'] as String,
                  km: (input['roadKm'] as num).toDouble(),
                ),
          vehicleType: readVehicleType(input['vehicleType']),
        ),
      );
    case 'book':
      final ride = await repo.book(
        readPlace(input['from']),
        readPlace(input['to']),
        quote: input['quote'] == null ? null : readFare(input['quote']),
        vehicleType: readVehicleType(input['vehicleType']),
      );
      result = {'rideId': ride.id};
    case 'cancel':
      await repo.cancel(input['id']);
    case 'respond':
      await repo.respond(input['id'], input['accept']);
    case 'advance':
      await repo.advance(input['id']);
    case 'online':
      await repo.setOnline(input['online']);
    case 'position':
      await repo.updateLocation(readPlace(input['place']), rideId: input['id']);
    case 'stopPosition':
      await repo.stopSharingLocation(rideId: input['id']);
    case 'createDriver':
      await repo.createDriver(
        name: input['name'],
        email: input['email'],
        phone: input['phone'],
        password: input['password'],
        plate: input['plate'],
        vehicle: input['vehicle'],
      );
    case 'approve':
      await repo.approve(input['id']);
    case 'active':
      await repo.setActive(input['id'], input['active']);
    default:
      throw const FormatException();
  }
  return {...snapshot(repo.currentUser ?? user), ...result};
}
