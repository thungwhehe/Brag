import 'package:dio/dio.dart';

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
