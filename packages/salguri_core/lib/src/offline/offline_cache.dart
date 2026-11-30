import 'dart:async';
import 'dart:convert';

import '../api/api_error.dart';
import 'store.dart';

/// Data as last seen: the value, and when it came from the server.
class Cached<T> {
  const Cached(this.value, this.savedAt, {required this.fromCache});

  final T value;
  final DateTime savedAt;

  /// True when this is the stored copy (offline, or before the fresh one
  /// arrives): show "last updated [savedAt]".
  final bool fromCache;
}

/// The last copy of what each screen showed, so it opens offline.
///
/// Keys are scoped: everything for a person sits under their uid (and,
/// in the business app, under the business), so signing out or leaving a
/// business wipes exactly that ([clearScope]).
class OfflineCache {
  OfflineCache(this._store);

  final LocalStore _store;
  String _scope = 'signed-out';

  static const _prefix = 'cache/';

  /// Call when someone signs in (their uid), and in the business app when
  /// the business changes ("uid/businessId").
  void useScope(String scope) => _scope = scope;

  String _key(String key) => '$_prefix$_scope/$key';

  Future<Cached<dynamic>?> read(String key) async {
    final text = await _store.read(_key(key));
    if (text == null) return null;
    final json = jsonDecode(text) as Map<String, dynamic>;
    return Cached(json['value'], DateTime.parse(json['saved_at'] as String), fromCache: true);
  }

  Future<void> write(String key, Object? value) =>
      _store.write(_key(key), jsonEncode({'saved_at': DateTime.now().toUtc().toIso8601String(), 'value': value}));

  /// The fresh value (stored for next time); offline, the stored copy.
  /// Offline with nothing stored, the offline error is thrown.
  Future<Cached<dynamic>> load(String key, Future<dynamic> Function() fetch) async {
    try {
      final value = await fetch();
      await write(key, value);
      return Cached(value, DateTime.now(), fromCache: false);
    } on ApiError catch (e) {
      if (!e.isOffline) rethrow;
      return await read(key) ?? (throw e);
    }
  }

  /// The stored copy at once (when there is one), then the fresh value.
  /// Offline, the stored copy is all there is; with nothing stored, the
  /// stream ends with the offline error.
  Stream<Cached<dynamic>> watch(String key, Future<dynamic> Function() fetch) async* {
    final stored = await read(key);
    if (stored != null) yield stored;
    try {
      final value = await fetch();
      await write(key, value);
      yield Cached(value, DateTime.now(), fromCache: false);
    } on ApiError catch (e) {
      if (!e.isOffline || stored == null) rethrow;
    }
  }

  /// A removed member, a lost permission, a left business: drop its copies.
  Future<void> clearScope(String scope) => _store.clear('$_prefix$scope/');

  /// Signing out: drop everything.
  Future<void> clearAll() => _store.clear(_prefix);
}
