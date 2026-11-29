import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:koini/services/koini_storage.dart';

class DeviceStorage implements KoiniStorage {
  static const _key = 'koini-local-v1';
  final _storage = const FlutterSecureStorage();
  String? _memoryFallback;

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } on UnsupportedError {
      return _memoryFallback;
    } catch (error) {
      if (kIsWeb) return _memoryFallback;
      rethrow;
    }
  }

  @override
  Future<void> write(String value) async {
    try {
      await _storage.write(key: _key, value: value);
    } on UnsupportedError {
      _memoryFallback = value;
    } catch (error) {
      if (kIsWeb) {
        _memoryFallback = value;
        return;
      }
      rethrow;
    }
  }
}
