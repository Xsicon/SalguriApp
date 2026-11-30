import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:salguri_core/salguri_core.dart';

import '../data/chat_repository.dart';

/// App-wide unread count for the bottom-nav Inbox badge: unread messages
/// across the customer's conversations, on the new API. Offline, the last
/// copy of the conversations gives the count.
///
/// A single instance lives for the app's lifetime; [start] is idempotent so
/// every screen's bottom nav can call it in `initState` without starting
/// more timers.
class UnreadBadgeController extends ChangeNotifier {
  UnreadBadgeController._();

  static final UnreadBadgeController instance = UnreadBadgeController._();

  int _count = 0;
  int get count => _count;

  bool _started = false;
  Timer? _poll;

  void start() {
    if (_started) return;
    _started = true;
    unawaited(refresh());
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  Future<void> refresh() async {
    if (Salguri.instance.account == null) {
      if (_count != 0) {
        _count = 0;
        notifyListeners();
      }
      return;
    }
    try {
      final conversations = await ChatRepository.instance.getConversations();
      final c = conversations.fold<int>(0, (sum, conv) => sum + conv.unreadCount);
      if (c != _count) {
        _count = c;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[unread-badge] refresh failed: $e');
    }
  }

  /// Called on sign-out so a subsequent sign-in starts clean.
  Future<void> reset() async {
    _poll?.cancel();
    _poll = null;
    _started = false;
    _count = 0;
    notifyListeners();
  }
}
