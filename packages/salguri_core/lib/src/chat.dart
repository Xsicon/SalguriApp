import 'dart:typed_data';

import 'api/api_client.dart';
import 'offline/offline_cache.dart';
import 'offline/outbox.dart';
import 'uploads.dart';

/// Chat between customers and businesses, for either side: [base] is
/// `/me` for a customer, `/businesses/{id}` for a business. Conversations
/// and messages keep an offline copy; sending goes through the outbox, so
/// a message written offline is sent once back online (and shows as
/// pending until then). JSON is the API's, for each app to map.
///
/// Group chats (one per lease, job or service request, with everyone on
/// it) work the same way: pass `group: true` for their messages.
/// Blocking is between a customer and a business, from either side.
class ChatApi {
  ChatApi({required this.base, required ApiClient api, required OfflineCache cache, required Outbox outbox, this.threads = 'conversations'})
      : _api = api,
        _cache = cache,
        _outbox = outbox;

  final String base;

  /// The one-to-one threads under [base]: conversations, or support-tickets
  /// for the person's chats with Salguri's support team.
  final String threads;
  final ApiClient _api;
  final OfflineCache _cache;
  final Outbox _outbox;

  static const messageKind = 'chat_message';

  String get _scope => '${base.replaceAll('/', '_')}_$threads';

  String _thread(bool group) => group ? 'group-chats' : threads;

  List<Map<String, dynamic>> _items(Object? page) =>
      [for (final i in (page as Map<String, dynamic>)['items'] as List) i as Map<String, dynamic>];

  /// The conversations, latest message first.
  Future<List<Map<String, dynamic>>> conversations() async =>
      _items((await _cache.load('chat$_scope', () => _api.get('$base/$threads', query: {'limit': 100}))).value);

  Future<Map<String, dynamic>> conversation(String id) async =>
      (await _cache.load('chat$_scope/$id', () => _api.get('$base/$threads/$id'))).value as Map<String, dynamic>;

  /// Starts (or reopens) a conversation. A customer passes business_id
  /// (and optionally related_type/related_id); a business passes the
  /// related_type/related_id of the customer it deals with. With `text`
  /// in [body] that first message goes with it. Offline it is kept and sent
  /// later: this then throws an ApiError that isQueued.
  Future<Map<String, dynamic>> start(Map<String, Object?> body, {String label = ''}) async =>
      await _outbox.run(method: 'POST', path: '$base/$threads', body: body, kind: 'chat_start', label: label)
          as Map<String, dynamic>;

  /// The group chats, latest message first: {id, context_type, context_id,
  /// title, participants [{kind, id, name}], last_message_text, unread, ...}.
  Future<List<Map<String, dynamic>>> groups() async =>
      _items((await _cache.load('groups$_scope', () => _api.get('$base/group-chats', query: {'limit': 100}))).value);

  /// Opens (or reopens) the group for a lease, job or service_request.
  /// Needs a connection, since the server finds or creates it.
  Future<Map<String, dynamic>> startGroup(String contextType, String contextId) async =>
      await _api.post('$base/group-chats', body: {'context_type': contextType, 'context_id': contextId}) as Map<String, dynamic>;

  /// The newest messages first; [cursor] for older ones.
  Future<({List<Map<String, dynamic>> items, String? nextCursor})> messages(String conversationId,
      {String? cursor, bool group = false}) async {
    final fetched = await _cache.load('${group ? 'groups' : 'chat'}$_scope/$conversationId/messages${cursor ?? ''}',
        () => _api.get('$base/${_thread(group)}/$conversationId/messages', query: {'limit': 50, 'cursor': cursor}));
    final page = fetched.value as Map<String, dynamic>;
    return (items: _items(page), nextCursor: page['next_cursor'] as String?);
  }

  /// Sends a message (with an optional photo or PDF, uploaded first under
  /// conversations/{id}/). Kept and sent later when offline.
  Future<OutboxItem> send(String conversationId,
          {String? text, Uint8List? image, String imageExtension = 'jpg', String label = '', bool group = false}) =>
      _outbox.add(
        method: 'POST',
        path: '$base/${_thread(group)}/$conversationId/messages',
        body: {'text': (text == null || text.trim().isEmpty) ? null : text.trim()},
        kind: messageKind,
        label: label,
        file: image == null
            ? null
            : OutboxFile(
                folder: '${_thread(group)}/$conversationId',
                extension: imageExtension,
                contentType: FileUploads.contentTypeFor(imageExtension),
                field: 'image_path'),
        fileBytes: image,
      );

  /// Messages written for [conversationId] that haven't gone yet (or were refused).
  List<OutboxItem> pending(String conversationId, {bool group = false}) => [
        for (final item in _outbox.items)
          if (item.kind == messageKind &&
              item.path == '$base/${_thread(group)}/$conversationId/messages' &&
              item.status != OutboxStatus.sent)
            item,
      ];

  /// Marks the conversation read on this side; queued offline.
  Future<void> read(String conversationId, {bool group = false}) async {
    await _outbox.add(method: 'POST', path: '$base/${_thread(group)}/$conversationId/read', kind: 'chat_read', label: '');
  }

  /// Who this side has blocked: business ids for a customer, customer uids
  /// for a business. Blocks queued offline count already.
  Future<Set<String>> blocked() async {
    final ids = <String>{};
    try {
      final list = (await _cache.load('blocks$_scope', () => _api.get('$base/blocks'))).value as List;
      ids.addAll([for (final b in list) (b as Map<String, dynamic>)['id'] as String]);
    } catch (_) {
      // Offline with no copy yet: only the queued ones below.
    }
    for (final item in _outbox.items) {
      if (item.kind != blockKind || item.status == OutboxStatus.sent) continue;
      final id = item.path.split('/').last;
      item.method == 'PUT' ? ids.add(id) : ids.remove(id);
    }
    return ids;
  }

  static const blockKind = 'chat_block';

  /// Blocks (or with [block] false, unblocks) the other side; they aren't
  /// told. Queued offline.
  Future<void> setBlocked(String otherId, {required bool block, String label = ''}) async {
    await _outbox.add(method: block ? 'PUT' : 'DELETE', path: '$base/blocks/$otherId', kind: blockKind, label: label);
  }
}

/// The signed-in person's notifications inbox (`/me/notifications`):
/// business members get theirs there too.
class InboxApi {
  InboxApi({required ApiClient api, required OfflineCache cache, required Outbox outbox})
      : _api = api,
        _cache = cache,
        _outbox = outbox;

  final ApiClient _api;
  final OfflineCache _cache;
  final Outbox _outbox;

  /// Newest first: {id, type, key, title, body, related_type, related_id, read, created_at}.
  Future<List<Map<String, dynamic>>> notifications() async {
    final page = (await _cache.load('notifications', () => _api.get('/me/notifications', query: {'limit': 100}))).value;
    return [for (final i in (page as Map<String, dynamic>)['items'] as List) i as Map<String, dynamic>];
  }

  Future<int> unreadCount() async {
    final value = (await _cache.load('notifications/unread', () => _api.get('/me/notifications/unread-count'))).value;
    return ((value as Map<String, dynamic>)['count'] as num?)?.toInt() ?? 0;
  }

  Future<void> read(String id) async {
    await _outbox.add(method: 'POST', path: '/me/notifications/$id/read', kind: 'notification_read', label: '');
  }

  Future<void> readAll() async {
    await _outbox.add(method: 'POST', path: '/me/notifications/read-all', kind: 'notification_read', label: '');
  }

  /// Several chosen ones at once; queued offline like the others.
  Future<void> readMany(List<String> ids) async {
    if (ids.isEmpty) return;
    await _outbox.add(method: 'POST', path: '/me/notifications/read', body: {'ids': ids}, kind: 'notification_read', label: '');
  }

  Future<void> delete(List<String> ids) async {
    if (ids.isEmpty) return;
    await _outbox.add(method: 'POST', path: '/me/notifications/delete', body: {'ids': ids}, kind: 'notification_delete', label: '');
  }
}
