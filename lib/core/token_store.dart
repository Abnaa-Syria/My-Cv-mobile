import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Access token lives in memory only. The refresh token is kept in secure storage
/// (Keychain / Keystore) only when the user ticked "Remember me".
class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'mycv.refresh';

  String? access;
  String? refresh;
  bool remember = false;

  Future<void> load() async {
    try {
      refresh = await _storage.read(key: _key);
      remember = refresh != null;
    } catch (_) {
      refresh = null;
    }
  }

  Future<void> save({required String access, required String refresh, bool? remember}) async {
    this.access = access;
    this.refresh = refresh;
    if (remember != null) this.remember = remember;
    try {
      if (this.remember) {
        await _storage.write(key: _key, value: refresh);
      } else {
        await _storage.delete(key: _key);
      }
    } catch (_) {
      // Secure storage can be unavailable (e.g. some browsers); the session still works in memory.
    }
  }

  Future<void> clear() async {
    access = null;
    refresh = null;
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}
