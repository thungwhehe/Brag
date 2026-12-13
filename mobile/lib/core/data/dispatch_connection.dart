import 'dart:async';
import 'dart:convert';

import 'package:stomp_dart_client/stomp_dart_client.dart';

import '../models.dart';

typedef DispatchMessage = void Function(
  String type,
  Map<String, dynamic> payload,
);

/// One STOMP client per signed-in session. The library reconnects the socket,
/// while each CONNECTED frame needs fresh subscriptions and a REST snapshot.
class DispatchConnection {
  StompClient? _client;
  Timer? _retry;
  final _seen = <String>{};
  int _generation = 0;

  static Uri endpoint(String baseUrl) {
    final uri = Uri.parse(baseUrl);
    return Uri(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: '${uri.path.replaceFirst(RegExp(r'/+$'), '')}/ws',
    );
  }

  void connect({
    required String baseUrl,
    required String token,
    required AppRole role,
    required DispatchMessage onMessage,
    required void Function(bool connected) onStatus,
    required Future<void> Function() resync,
  }) {
    disconnect();
    final channels = {
      if (role == AppRole.driver) 'ride-offers': {'RIDE_OFFER', 'OFFER_CLOSED'},
      if (role != AppRole.admin) 'ride-updates': {'RIDE_STATUS_CHANGED'},
      'notifications': {'NOTIFICATION_CREATED'},
      'errors': {'ERROR'},
    };

    late final StompClient client;
    void lost() {
      if (_client != client) return;
      _generation++;
      _retry?.cancel();
      onStatus(false);
    }

    void connected(StompFrame _) {
      if (_client != client) return;
      final generation = ++_generation;
      // Subscribe first so a change made during the REST requests isn't lost.
      final pending = <void Function()>[];
      var ready = false;
      for (final channel in channels.entries) {
        client.subscribe(
          destination: '/user/queue/${channel.key}',
          callback: (frame) {
            if (generation != _generation) return;
            if (!ready) {
              if (pending.length == 64) pending.removeAt(0);
              pending.add(() => _receive(frame, channel.value, onMessage));
              return;
            }
            _receive(frame, channel.value, onMessage);
          },
        );
      }

      Future<void> reconcile() async {
        try {
          await resync();
        } catch (_) {
          if (generation == _generation) {
            _retry = Timer(const Duration(seconds: 5), reconcile);
          }
          return;
        }
        if (generation != _generation) return;
        ready = true;
        onStatus(true);
        for (final deliver in pending) {
          if (generation != _generation) return;
          deliver();
        }
        pending.clear();
      }

      unawaited(reconcile());
    }

    client = StompClient(
      config: StompConfig(
        url: endpoint(baseUrl).toString(),
        stompConnectHeaders: {'Authorization': 'Bearer $token'},
        connectionTimeout: const Duration(seconds: 10),
        heartbeatIncoming: const Duration(seconds: 10),
        heartbeatOutgoing: const Duration(seconds: 10),
        reconnectDelay: const Duration(seconds: 5),
        onConnect: connected,
        onWebSocketError: (_) => lost(),
        onWebSocketDone: lost,
        onStompError: (_) => lost(),
        onDisconnect: (_) => lost(),
      ),
    );
    _client = client;
    client.activate();
  }

  void _receive(
    StompFrame frame,
    Iterable<String> allowed,
    DispatchMessage onMessage,
  ) {
    try {
      final body = frame.body ?? utf8.decode(frame.binaryBody ?? const []);
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic> || json['version'] != 1) return;
      final id = json['id'], type = json['type'], payload = json['payload'];
      if (id is! String ||
          id.isEmpty ||
          type is! String ||
          !allowed.contains(type) ||
          payload is! Map<String, dynamic>) {
        return;
      }
      if (!_seen.add(id)) return;
      if (_seen.length > 256) _seen.remove(_seen.first);
      onMessage(type, payload);
    } on FormatException {
      // Invalid JSON or UTF-8 in one frame must not stop the subscription.
    }
  }

  void disconnect() {
    final client = _client;
    _client = null;
    _generation++;
    _retry?.cancel();
    _seen.clear();
    client?.deactivate();
  }
}
