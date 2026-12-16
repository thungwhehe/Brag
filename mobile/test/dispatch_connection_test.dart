@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bragapp/core/data/dispatch_connection.dart';
import 'package:bragapp/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loopback STOMP broker. Exercise the package's real CONNECT, MESSAGE
/// decoding, subscriptions and DISCONNECT receipt, without Spring or a JWT.
class Broker {
  Broker(this.server) {
    server.listen((request) async {
      expect(request.uri.path, '/ws');
      expect(request.headers.value('Authorization'), isNull);
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      await for (final frame in socket.cast<String>()) {
        final lines = frame.split('\n');
        String header(String key) => lines
            .firstWhere((s) => s.startsWith('$key:'))
            .substring(key.length + 1);
        switch (lines.first) {
          case 'CONNECT':
            expect(header('Authorization'), 'Bearer session-token');
            expect(header('heart-beat'), '10000,10000');
            socket.add('CONNECTED\nversion:1.2\nheart-beat:0,0\n\n\x00');
          case 'SUBSCRIBE':
            subscriptions[header('destination')] = header('id');
            if (subscriptions.length == expectedCount) subscribed.complete();
          case 'DISCONNECT':
            socket.add('RECEIPT\nreceipt-id:${header("receipt")}\n\n\x00');
            if (!disconnected.isCompleted) disconnected.complete();
        }
      }
    });
  }

  final HttpServer server;
  final sockets = <WebSocket>[];
  final subscriptions = <String, String>{};
  final disconnected = Completer<void>();
  var subscribed = Completer<void>();
  int expectedCount = 0;

  void send(String channel, String body, {bool binary = false}) {
    final sub = subscriptions['/user/queue/$channel']!;
    final type = binary ? '' : 'content-type:application/json\n';
    final data =
        'MESSAGE\nsubscription:$sub\n${type}content-length:${utf8.encode(body).length}\n\n$body\x00';
    sockets.last.add(binary ? utf8.encode(data) : data);
  }

  Future<void> close() async {
    for (final socket in sockets) {
      await socket.close();
    }
    await server.close(force: true);
  }
}

String frame(String id, String type, {int version = 1}) => jsonEncode({
  'id': id,
  'type': type,
  'version': version,
  'sentAt': '2026-12-13T08:00:00Z',
  'payload': {'title': 'Đã nhận cuốc'},
});

void main() {
  test(
    'socket URL preserves base path and port without query or credentials',
    () {
      expect(
        DispatchConnection.endpoint('https://api.test:8443/brag/?x=a')
            .toString(),
        'wss://api.test:8443/brag/ws',
      );
      expect(
        DispatchConnection.endpoint('http://localhost:8080').toString(),
        'ws://localhost:8080/ws',
      );
    },
  );

  test(
    'a dropped socket resubscribes, reconciles and filters repeated ids',
    () async {
      final broker = Broker(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      )..expectedCount = 2;
      final connection = DispatchConnection();
      addTearDown(broker.close);
      addTearDown(connection.disconnect);
      var syncs = 0;
      final first = Completer<void>(), next = Completer<void>();
      final received = <String>[], states = <bool>[];
      connection.connect(
        baseUrl: 'http://127.0.0.1:${broker.server.port}',
        token: 'session-token',
        role: AppRole.admin,
        onMessage: (type, _) {
          received.add(type);
          if (!first.isCompleted) first.complete();
          if (type == 'ERROR') next.complete();
        },
        onStatus: states.add,
        resync: () async {
          syncs++;
        },
      );
      await broker.subscribed.future.timeout(const Duration(seconds: 3));
      final repeated = frame('a', 'NOTIFICATION_CREATED');
      broker.send('notifications', repeated);
      await first.future.timeout(const Duration(seconds: 3));
      broker.subscriptions.clear();
      broker.subscribed = Completer<void>();
      await broker.sockets.single.close();
      await broker.subscribed.future.timeout(const Duration(seconds: 10));
      broker.send('notifications', repeated);
      broker.send('errors', frame('b', 'ERROR'));
      await next.future.timeout(const Duration(seconds: 3));
      expect(states, [true, false, true]);
      expect(received, ['NOTIFICATION_CREATED', 'ERROR']);
      expect(syncs, 2);
      connection.disconnect();
      await broker.disconnected.future.timeout(const Duration(seconds: 3));
    },
  );

  for (final role in AppRole.values) {
    test(
      '${role.name} subscribes only to its queues and resyncs before delivery',
      () async {
        final destinations = {
          if (role == AppRole.driver) '/user/queue/ride-offers',
          if (role != AppRole.admin) '/user/queue/ride-updates',
          '/user/queue/notifications',
          '/user/queue/errors',
        };
        final broker = Broker(
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        )..expectedCount = destinations.length;
        final connection = DispatchConnection();
        addTearDown(broker.close);
        addTearDown(connection.disconnect);
        final received = <String>[];
        final gate = Completer<void>();
        final done = Completer<void>();
        var ready = false;
        connection.connect(
          baseUrl: 'http://127.0.0.1:${broker.server.port}',
          token: 'session-token',
          role: role,
          onMessage: (type, payload) {
            expect(ready, isTrue);
            expect(payload['title'], 'Đã nhận cuốc');
            received.add(type);
            if (type == 'ERROR') done.complete();
          },
          onStatus: (status) => ready = status,
          resync: () => gate.future,
        );
        await broker.subscribed.future.timeout(const Duration(seconds: 3));
        expect(broker.subscriptions.keys.toSet(), destinations);
        broker.send('notifications', '{');
        broker.send('notifications', frame('bad', 'RIDE_OFFER'));
        broker.send(
          'notifications',
          frame('future', 'NOTIFICATION_CREATED', version: 2),
        );
        broker.send(
          'notifications',
          frame('a', 'NOTIFICATION_CREATED'),
          binary: true,
        );
        expect(ready, isFalse);
        gate.complete();
        broker.send('notifications', frame('a', 'NOTIFICATION_CREATED'));
        broker.send('errors', frame('b', 'ERROR'));
        await done.future.timeout(const Duration(seconds: 3));
        expect(received, ['NOTIFICATION_CREATED', 'ERROR']);
        connection.disconnect();
        await broker.disconnected.future.timeout(const Duration(seconds: 3));
      },
    );
  }
}
