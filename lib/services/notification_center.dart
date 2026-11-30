import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:salguri_core/salguri_core.dart';

import '../core/models/notification.dart';

/// App-wide notification feed + bell badge, on the new API
/// (`/me/notifications`). Titles and bodies come already written in the
/// account's language. Offline, the last copy stays shown, and marking read
/// waits on the phone until back online.
///
/// A single instance lives for the app's lifetime; [start] is idempotent so
/// every screen can call it in `initState` without starting more timers.
class NotificationCenter extends ChangeNotifier {
  NotificationCenter._();

  static final NotificationCenter instance = NotificationCenter._();

  List<AppNotification> _items = <AppNotification>[];

  /// Notifications, newest first.
  List<AppNotification> get items =>
      List.unmodifiable(_items..sort((a, b) => b.time.compareTo(a.time)));

  int get unreadCount => _items.where((n) => !n.read).length;
  bool get hasUnread => unreadCount > 0;

  /// Badge text capped at "9+".
  String get badgeLabel {
    final c = unreadCount;
    return c > 9 ? '9+' : '$c';
  }

  bool _started = false;
  Timer? _poll;

  /// Marked read here but maybe not yet on the server (offline); kept read
  /// when a refresh brings back an older copy.
  final Set<String> _readHere = {};
  bool _allReadHere = false;

  void start() {
    if (_started) return;
    _started = true;
    unawaited(refresh());
    // Push will bring them sooner; until then a refresh every minute.
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  }

  Future<void> refresh() async {
    if (Salguri.instance.account == null) return;
    try {
      final rows = await Salguri.instance.inbox.notifications();
      _items = [
        for (final n in rows.map(AppNotification.fromJson))
          if (!_deletedHere.contains(n.id))
            (_allReadHere || _readHere.contains(n.id)) && !n.read ? n.copyWith(read: true) : n,
      ];
      notifyListeners();
    } catch (e) {
      debugPrint('[notifications] refresh failed: $e');
    }
  }

  Future<void> markRead(String id) async {
    final idx = _items.indexWhere((n) => n.id == id);
    if (idx == -1 || _items[idx].read) return;
    _readHere.add(id);
    _items = [for (final n in _items) n.id == id ? n.copyWith(read: true) : n];
    notifyListeners();
    try {
      await Salguri.instance.inbox.read(id);
    } catch (e) {
      debugPrint('[notifications] markRead failed: $e');
    }
  }

  Future<void> markAllRead() async {
    if (!hasUnread) return;
    _allReadHere = true;
    _items = [for (final n in _items) n.read ? n : n.copyWith(read: true)];
    notifyListeners();
    try {
      await Salguri.instance.inbox.readAll();
    } catch (e) {
      debugPrint('[notifications] markAllRead failed: $e');
    }
  }

  /// Marks the chosen ones read (selection mode).
  Future<void> markManyRead(Iterable<String> ids) async {
    final chosen = {for (final id in ids) if (_items.any((n) => n.id == id && !n.read)) id};
    if (chosen.isEmpty) return;
    _readHere.addAll(chosen);
    _items = [for (final n in _items) chosen.contains(n.id) ? n.copyWith(read: true) : n];
    notifyListeners();
    try {
      await Salguri.instance.inbox.readMany(chosen.toList());
    } catch (e) {
      debugPrint('[notifications] markManyRead failed: $e');
    }
  }

  /// Deletes the chosen ones; offline it waits on the phone like the rest.
  Future<void> delete(Iterable<String> ids) async {
    final chosen = ids.toSet();
    if (chosen.isEmpty) return;
    _deletedHere.addAll(chosen);
    _items = [for (final n in _items) if (!chosen.contains(n.id)) n];
    notifyListeners();
    try {
      await Salguri.instance.inbox.delete(chosen.toList());
    } catch (e) {
      debugPrint('[notifications] delete failed: $e');
    }
  }

  /// Deleted here but maybe not yet on the server: kept out of a refresh.
  final Set<String> _deletedHere = {};

  /// Called on sign-out so a subsequent sign-in starts clean.
  Future<void> reset() async {
    _poll?.cancel();
    _poll = null;
    _started = false;
    _items = [];
    _readHere.clear();
    _deletedHere.clear();
    _allReadHere = false;
    notifyListeners();
  }
}
