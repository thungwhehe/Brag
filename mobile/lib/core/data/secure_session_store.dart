import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'mock_brag_repository.dart';

class SecureSessionStore implements SessionStore {
  const SecureSessionStore([this.key = 'brag_mock_session']);
  final String key;
  static const storage = FlutterSecureStorage();
  @override
  Future<String?> read() => storage.read(key: key);
  @override
  Future<void> write(String? id) => id == null
      ? storage.delete(key: key)
      : storage.write(key: key, value: id);
}
