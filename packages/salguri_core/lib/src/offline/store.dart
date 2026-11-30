import 'store_memory.dart' if (dart.library.io) 'store_file.dart' as platform;

/// Where the offline copies live: small JSON documents by key. On phones
/// and desktops, files in the app's private folder; on the web, memory
/// only, so nothing stays behind on a shared computer.
abstract class LocalStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);

  /// Removes every key starting with [prefix] (all of them when empty).
  Future<void> clear([String prefix = '']);

  /// Files on this device where possible, memory otherwise.
  static Future<LocalStore> open() => platform.openStore();
}

/// A store in memory: the web, and tests.
class MemoryStore implements LocalStore {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> remove(String key) async => _values.remove(key);

  @override
  Future<void> clear([String prefix = '']) async => _values.removeWhere((k, _) => k.startsWith(prefix));
}
