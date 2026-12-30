import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:myleaf_core/myleaf_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cross-platform secret storage backed by Keychain / Credential Manager /
/// Android Keystore / Web Crypto via `flutter_secure_storage`.
class FlutterSecretStore implements SecretStore {
  final FlutterSecureStorage _storage;

  const FlutterSecretStore([
    this._storage = const FlutterSecureStorage(),
  ]);

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String? value) async {
    try {
      final trimmed = value?.trim() ?? '';
      if (trimmed.isEmpty) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: trimmed);
      }
    } catch (_) {
      // Ignore secure storage failures in headless/unsigned test environments.
    }
  }
}

/// Cross-platform key-value store backed by `shared_preferences`.
class SharedPreferencesKeyValueStore implements KeyValueStore {
  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<String?> getString(String key) async => (await _instance()).getString(key);

  @override
  Future<void> setString(String key, String? value) async {
    final prefs = await _instance();
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }

  @override
  Future<bool?> getBool(String key) async => (await _instance()).getBool(key);

  @override
  Future<void> setBool(String key, bool value) async {
    await (await _instance()).setBool(key, value);
  }

  @override
  Future<List<String>> getStringList(String key) async {
    return (await _instance()).getStringList(key) ?? const [];
  }

  @override
  Future<void> setStringList(String key, List<String> value) async {
    await (await _instance()).setStringList(key, value);
  }
}

final secretStoreProvider = Provider<SecretStore>((ref) => const FlutterSecretStore());

final keyValueStoreProvider =
    Provider<KeyValueStore>((ref) => SharedPreferencesKeyValueStore());
