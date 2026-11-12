import 'package:dio/dio.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';

/// Transport adapters only: no invented endpoints or STOMP destinations.
/// Wire a BragRepository implementation after TV1/2/3 deliver brag-contracts.zip.
class ApiTransport {
  ApiTransport({required String baseUrl, required String? Function() token})
    : client = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        ),
      ) {
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final value = token();
          if (value != null) options.headers['Authorization'] = 'Bearer $value';
          handler.next(options);
        },
      ),
    );
  }
  final Dio client;
  void dispose() => client.close(force: true);
}

class DispatchConnection {
  StompClient? _client;
  void connect({
    required String url,
    required String token,
    required String destination,
    required void Function(String body) onMessage,
    required void Function(bool connected) onStatus,
    required Future<void> Function() resync,
  }) {
    disconnect();
    _client = StompClient(
      config: StompConfig(
        url: url,
        reconnectDelay: const Duration(seconds: 5),
        stompConnectHeaders: {'Authorization': 'Bearer $token'},
        onConnect: (frame) async {
          try {
            await resync();
            onStatus(true);
          } catch (_) {
            onStatus(false);
          }
          _client?.subscribe(
            destination: destination,
            callback: (f) {
              if (f.body != null) onMessage(f.body!);
            },
          );
        },
        onWebSocketError: (_) => onStatus(false),
        onWebSocketDone: () => onStatus(false),
        onDisconnect: (_) => onStatus(false),
      ),
    );
    _client!.activate();
  }

  void disconnect() {
    _client?.deactivate();
    _client = null;
  }
}
