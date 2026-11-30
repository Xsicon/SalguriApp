import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api/api_client.dart';
import 'api/api_error.dart';
import 'offline/offline_cache.dart';
import 'offline/outbox.dart';
import 'uploads.dart';

/// One message in a support conversation, from the server or still waiting
/// on this device.
class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.seq,
    required this.sender,
    required this.createdAt,
    this.senderName,
    this.text,
    this.imageUrl,
    this.pending = false,
    this.failed = false,
    this.error,
  });

  final String id;

  /// 1, 2, 3... in the conversation; 0 while it is still on this device.
  final int seq;

  /// requester | agent | system
  final String sender;
  final String? senderName;
  final String? text;
  final String? imageUrl;

  /// The server's time once saved; the device's while pending.
  final DateTime createdAt;
  final bool pending;
  final bool failed;
  final String? error;

  bool get mine => sender == 'requester';

  factory SupportMessage.fromJson(Map<String, dynamic> j) => SupportMessage(
        id: j['id'] as String,
        seq: (j['seq'] as num?)?.toInt() ?? 0,
        sender: j['sender'] as String? ?? 'requester',
        senderName: j['sender_name'] as String?,
        text: j['text'] as String?,
        imageUrl: j['image_url'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );
}

/// Support with the Salguri team (`/api/v1/support`): support requests and
/// live chat. Starting, sending, closing and receipts go through the
/// outbox, so they work offline and are sent once back online; each
/// message carries a client id so it is never saved twice.
class SupportApi {
  SupportApi({required ApiClient api, required OfflineCache cache, required Outbox outbox})
      : _api = api,
        _cache = cache,
        _outbox = outbox;

  final ApiClient _api;
  final OfflineCache _cache;
  final Outbox _outbox;
  Outbox get outbox => _outbox;

  static const messageKind = 'support_message';
  static const startKind = 'support_start';

  static String messagesPath(String id) => '/support/conversations/$id/messages';

  /// {live_chat, within_hours, opens_at, closes_at, days, time_zone}. Needs a connection; offline counts as closed.
  Future<Map<String, dynamic>> availability() async {
    try {
      return await _api.get('/public/support/availability') as Map<String, dynamic>;
    } on ApiError {
      return const {'live_chat': false, 'within_hours': false};
    }
  }

  /// The person's conversations, latest activity first (kept for offline).
  Future<List<Map<String, dynamic>>> conversations() async {
    final page = (await _cache.load('support/conversations', () => _api.get('/support/conversations', query: {'limit': 100}))).value;
    return [for (final i in (page as Map<String, dynamic>)['items'] as List) i as Map<String, dynamic>];
  }

  Future<Map<String, dynamic>> conversation(String id) async =>
      await _api.get('/support/conversations/$id') as Map<String, dynamic>;

  /// Starts a [kind] request or live chat with its first message. Returns
  /// {conversation, message}. Offline it is kept and sent later: this then
  /// throws an ApiError that isQueued.
  Future<Map<String, dynamic>> start({
    required String kind,
    required String text,
    String? topic,
    String? subject,
  }) async {
    final clientId = randomClientId();
    return await _outbox.run(
      method: 'POST',
      path: '/support/conversations',
      kind: startKind,
      label: subject ?? text,
      body: {
        'kind': kind,
        'topic': ?topic,
        'subject': ?subject,
        'message': {'client_message_id': clientId, 'text': text},
      },
    ) as Map<String, dynamic>;
  }

  /// Newest first, paged (older with [cursor]); or with [afterSeq], every message after it.
  Future<({List<SupportMessage> items, String? nextCursor})> messages(String id, {int? afterSeq, String? cursor}) async {
    final page = await _api.get('/support/conversations/$id/messages', query: {
      'limit': 100,
      'after_seq': ?afterSeq,
      'cursor': ?cursor,
    }) as Map<String, dynamic>;
    return (
      items: [for (final m in page['items'] as List) SupportMessage.fromJson(m as Map<String, dynamic>)],
      nextCursor: page['next_cursor'] as String?,
    );
  }

  /// Sends a message (and optionally a photo, uploaded first). Kept and sent later when offline.
  Future<OutboxItem> send(String id, {String? text, Uint8List? image, String imageExtension = 'jpg', String label = ''}) {
    final clientId = randomClientId();
    return _outbox.add(
      id: clientId,
      method: 'POST',
      path: messagesPath(id),
      kind: messageKind,
      label: label,
      body: {'client_message_id': clientId, 'text': (text == null || text.trim().isEmpty) ? null : text.trim()},
      file: image == null
          ? null
          : OutboxFile(
              folder: 'support-tickets/$id',
              extension: imageExtension,
              contentType: FileUploads.contentTypeFor(imageExtension),
              field: 'image_path'),
      fileBytes: image,
    );
  }

  /// Messages written for [id] that haven't gone yet (or were refused).
  List<OutboxItem> pending(String id) => [
        for (final item in _outbox.items)
          if (item.kind == messageKind && item.path == messagesPath(id) && item.status != OutboxStatus.sent) item,
      ];

  /// Best effort, never queued: these only matter now.
  Future<void> typing(String id) => _quiet(() => _api.post('/support/conversations/$id/typing'));
  Future<void> heartbeat(String id) => _quiet(() => _api.post('/support/conversations/$id/heartbeat'));
  Future<void> delivered(String id, int upToSeq) => _quiet(() => _api.post('/support/conversations/$id/delivered', body: {'up_to_seq': upToSeq}));

  /// Read up to [upToSeq]; queued offline so the team sees it later.
  Future<void> read(String id, int upToSeq) async {
    await _outbox.add(method: 'POST', path: '/support/conversations/$id/read', body: {'up_to_seq': upToSeq}, kind: 'support_read', label: '');
  }

  Future<void> close(String id) async {
    await _outbox.add(method: 'POST', path: '/support/conversations/$id/close', kind: 'support_close', label: '');
  }

  Future<void> _quiet(Future<dynamic> Function() call) async {
    try {
      await call();
    } on ApiError {
      // Offline or refused: these are only hints.
    }
  }

  static int _counter = 0;

  /// A unique id for a message, made on this device before sending.
  static String randomClientId() =>
      'm${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_counter++).toRadixString(36)}';
}

/// One open support chat. While the screen is open it refreshes every 3
/// seconds (only what is new, by seq), tells the team the person is still
/// there every 30 seconds, and reports what was received and read. Pending
/// messages from the outbox are shown with the others.
class SupportSession extends ChangeNotifier {
  SupportSession(this.api, this.id) {
    api.outbox.addListener(_onOutbox);
  }

  final SupportApi api;
  final String id;

  Map<String, dynamic>? conversation;
  final List<SupportMessage> _messages = [];
  bool loading = true;

  /// The last refresh couldn't reach Salguri.
  bool offline = false;
  String? error;

  Timer? _refresh;
  Timer? _heartbeat;
  bool _visible = true;
  bool _busy = false;
  DateTime _lastTyping = DateTime.fromMillisecondsSinceEpoch(0);
  int _reportedRead = 0;

  static const refreshEvery = Duration(seconds: 3);
  static const heartbeatEvery = Duration(seconds: 30);

  String get status => conversation?['status'] as String? ?? 'waiting';
  String get kind => conversation?['kind'] as String? ?? 'request';
  bool get closed => status == 'closed';
  String? get agentName => (conversation?['assigned_member'] as Map<String, dynamic>?)?['name'] as String?;
  int get teamReadSeq => (conversation?['team_read_seq'] as num?)?.toInt() ?? 0;
  int get teamDeliveredSeq => (conversation?['team_delivered_seq'] as num?)?.toInt() ?? 0;
  int get lastSeq => _messages.isEmpty ? 0 : _messages.last.seq;

  bool get agentTyping {
    final until = DateTime.tryParse(conversation?['agent_typing_until'] as String? ?? '');
    return until != null && until.isAfter(DateTime.now().toUtc());
  }

  /// Saved messages in order, then the ones still on this device.
  List<SupportMessage> get messages => [
        ..._messages,
        for (final item in api.pending(id))
          SupportMessage(
            id: item.id,
            seq: 0,
            sender: 'requester',
            text: (item.body as Map<String, dynamic>?)?['text'] as String?,
            createdAt: item.createdAt.toLocal(),
            pending: item.status != OutboxStatus.failed,
            failed: item.status == OutboxStatus.failed,
            error: item.errorMessage,
          ),
      ];

  Future<void> open() async {
    await _load();
    _refresh = Timer.periodic(refreshEvery, (_) => _poll());
    _heartbeat = Timer.periodic(heartbeatEvery, (_) => api.heartbeat(id));
    unawaited(api.heartbeat(id));
  }

  /// Whether the chat is on screen: read receipts are only sent while it is.
  set visible(bool value) {
    _visible = value;
    if (value) _report();
  }

  Future<void> _load() async {
    try {
      conversation = await api.conversation(id);
      final page = await api.messages(id);
      _messages
        ..clear()
        ..addAll(page.items.reversed);
      offline = false;
      error = null;
    } on ApiError catch (e) {
      offline = e.isOffline;
      error = e.isOffline ? null : e.message;
    }
    loading = false;
    notifyListeners();
    _report();
  }

  Future<void> _poll() async {
    if (_busy) return;
    _busy = true;
    try {
      conversation = await api.conversation(id);
      final fresh = await api.messages(id, afterSeq: lastSeq);
      final known = {for (final m in _messages) m.seq};
      _messages.addAll(fresh.items.where((m) => !known.contains(m.seq)));
      _messages.sort((a, b) => a.seq.compareTo(b.seq));
      offline = false;
      notifyListeners();
      _report();
    } on ApiError catch (e) {
      if (offline != e.isOffline) {
        offline = e.isOffline;
        notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  void _report() {
    final last = lastSeq;
    if (last == 0 || closed) return;
    unawaited(api.delivered(id, last));
    if (_visible && last > _reportedRead) {
      _reportedRead = last;
      unawaited(api.read(id, last));
    }
  }

  void _onOutbox() {
    notifyListeners();
    unawaited(_poll());
  }

  /// Call on each keystroke; tells the team at most every 3 seconds.
  void typing() {
    final now = DateTime.now();
    if (now.difference(_lastTyping) < const Duration(seconds: 3) || closed) return;
    _lastTyping = now;
    unawaited(api.typing(id));
  }

  Future<void> send({String? text, Uint8List? image, String imageExtension = 'jpg'}) async {
    if ((text == null || text.trim().isEmpty) && image == null) return;
    _lastTyping = DateTime.fromMillisecondsSinceEpoch(0);
    await api.send(id, text: text, image: image, imageExtension: imageExtension, label: text ?? '');
    notifyListeners();
  }

  /// Try a refused message again, or drop it.
  Future<void> retry(String outboxId) => api.outbox.retry(outboxId);
  Future<void> discard(String outboxId) => api.outbox.discard(outboxId);

  Future<void> close() async {
    await api.close(id);
    conversation = {...?conversation, 'status': 'closed'};
    notifyListeners();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _heartbeat?.cancel();
    api.outbox.removeListener(_onOutbox);
    super.dispose();
  }
}
