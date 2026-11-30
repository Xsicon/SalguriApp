import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../device.dart';
import '../strings.dart';
import 'store.dart';

enum OutboxStatus { waiting, sending, sent, failed }

/// Uploads [bytes] into [folder] and returns the stored file's path
/// ([FileUploads.upload]).
typedef OutboxUploader = Future<String> Function(String folder, Uint8List bytes,
    {required String extension, required String contentType});

/// A file that goes up with a queued action, e.g. a receipt photo: kept on
/// the device until it can be uploaded, then its storage path is put in
/// the action's body under [field] (added to a list there when [list]).
class OutboxFile {
  OutboxFile({
    required this.folder,
    required this.extension,
    required this.contentType,
    required this.field,
    this.list = false,
    this.path,
  });

  final String folder;
  final String extension;
  final String contentType;
  final String field;

  /// Several files go into one list field, e.g. a job's photos.
  final bool list;

  /// Where it was stored, once uploaded.
  String? path;

  Map<String, dynamic> toJson() =>
      {'folder': folder, 'extension': extension, 'content_type': contentType, 'field': field, 'list': list, 'path': path};

  factory OutboxFile.fromJson(Map<String, dynamic> json) => OutboxFile(
        folder: json['folder'] as String,
        extension: json['extension'] as String,
        contentType: json['content_type'] as String,
        field: json['field'] as String,
        list: json['list'] as bool? ?? false,
        path: json['path'] as String?,
      );
}

/// One action saved to send later: a chat message, a service request, a
/// job update. Its [id] is also its Idempotency-Key, so however often it
/// is resent, the backend applies it once.
class OutboxItem {
  OutboxItem({
    required this.id,
    required this.method,
    required this.path,
    required this.kind,
    required this.label,
    required this.createdAt,
    this.body,
    this.files = const [],
    this.status = OutboxStatus.waiting,
    this.attempts = 0,
    this.errorCode,
    this.errorMessage,
    this.errorStatus,
    this.response,
  });

  final String id;
  final String method;
  final String path;
  final Object? body;

  /// Files uploaded just before the action is sent, if it has any.
  final List<OutboxFile> files;

  /// What it is, for the feature that queued it, e.g. "chat_message" or "job_complete".
  final String kind;

  /// What the person sees in the list of queued actions, e.g. "Message to Hodan Homes".
  final String label;
  final DateTime createdAt;

  OutboxStatus status;
  int attempts;

  /// Why the server refused it, when [status] is failed. The message is in the person's language.
  String? errorCode;
  String? errorMessage;

  /// The HTTP status of the refusal.
  int? errorStatus;

  /// The server's answer once sent (e.g. the message's server id).
  Object? response;

  Map<String, dynamic> toJson() => {
        'id': id,
        'method': method,
        'path': path,
        'body': body,
        'files': [for (final f in files) f.toJson()],
        'kind': kind,
        'label': label,
        'created_at': createdAt.toIso8601String(),
        'status': status.name,
        'attempts': attempts,
        'error_code': errorCode,
        'error_message': errorMessage,
        'error_status': errorStatus,
        'response': response,
      };

  factory OutboxItem.fromJson(Map<String, dynamic> json) => OutboxItem(
        id: json['id'] as String,
        method: json['method'] as String,
        path: json['path'] as String,
        body: json['body'],
        files: [
          for (final f in json['files'] as List? ?? [if (json['file'] != null) json['file']])
            OutboxFile.fromJson(f as Map<String, dynamic>),
        ],
        kind: json['kind'] as String,
        label: json['label'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        // Something "sending" when the app stopped is sent again: the key makes that safe.
        status: switch (json['status']) {
          'sent' => OutboxStatus.sent,
          'failed' => OutboxStatus.failed,
          _ => OutboxStatus.waiting,
        },
        attempts: json['attempts'] as int? ?? 0,
        errorCode: json['error_code'] as String?,
        errorMessage: json['error_message'] as String?,
        errorStatus: json['error_status'] as int?,
        response: json['response'],
      );
}

/// Actions made offline (or while the server couldn't be reached), kept on
/// the device and sent in order once it can be, after a restart too.
///
/// A refusal is never lost: the item stays as failed with the server's
/// reason until the person retries or discards it. Only actions that are
/// safe to send late belong here; payments and signatures don't (recording
/// a payment made elsewhere, with its receipt, does).
class Outbox extends ChangeNotifier {
  Outbox({required ApiClient api, required LocalStore store, OutboxUploader? upload, String Function()? language})
      : _api = api,
        _store = store,
        _upload = upload,
        _language = language ?? (() => 'en');

  final String Function() _language;

  final ApiClient _api;
  final LocalStore _store;
  final OutboxUploader? _upload;
  final List<OutboxItem> _items = [];
  final _results = StreamController<OutboxItem>.broadcast();
  String _scope = 'signed-out';

  /// Sent items stay listed this long, so the person sees they went.
  static const keepSent = Duration(hours: 24);

  List<OutboxItem> get items => List.unmodifiable(_items);
  int get pending => _items.where((i) => i.status == OutboxStatus.waiting || i.status == OutboxStatus.sending).length;

  /// Each item once it is sent or refused, for the feature that queued it.
  Stream<OutboxItem> get results => _results.stream;

  String get _key => 'outbox/$_scope';

  /// A queued file's bytes, kept apart from the queue itself.
  String _fileKey(String id, [int index = 0]) =>
      index == 0 ? 'outbox-files/$_scope/$id' : 'outbox-files/$_scope/$id/$index';

  Future<void> _removeFiles(OutboxItem item) async {
    for (var i = 0; i < item.files.length; i++) {
      await _store.remove(_fileKey(item.id, i));
    }
  }

  /// Loads the person's queue (their uid) and sends what's waiting.
  Future<void> open(String scope) async {
    _scope = scope;
    _items.clear();
    final text = await _store.read(_key);
    if (text != null) {
      _items.addAll([for (final e in jsonDecode(text) as List) OutboxItem.fromJson(e as Map<String, dynamic>)]);
    }
    _items.removeWhere((i) => i.status == OutboxStatus.sent && DateTime.now().difference(i.createdAt) > keepSent);
    notifyListeners();
    unawaited(flush());
  }

  /// Saves the action and tries to send it straight away. With [fileBytes],
  /// that file is uploaded into [file]'s folder first and its path put in
  /// the body (which must then be a map); [files] with [filesBytes] do the
  /// same for several.
  Future<OutboxItem> add({
    required String method,
    required String path,
    Object? body,
    required String kind,
    required String label,
    String? id,
    OutboxFile? file,
    Uint8List? fileBytes,
    List<OutboxFile> files = const [],
    List<Uint8List> filesBytes = const [],
  }) async {
    assert((file == null) == (fileBytes == null), 'file and fileBytes go together');
    assert(files.length == filesBytes.length, 'each file needs its bytes');
    final all = [?file, ...files];
    final bytes = [?fileBytes, ...filesBytes];
    final item = OutboxItem(
        id: id ?? randomId(), method: method, path: path, body: body, files: all, kind: kind, label: label,
        createdAt: DateTime.now().toUtc());
    for (var i = 0; i < bytes.length; i++) {
      await _store.write(_fileKey(item.id, i), base64Encode(bytes[i]));
    }
    _items.add(item);
    await _save();
    notifyListeners();
    unawaited(flush());
    return item;
  }

  /// An action from a screen: sent now when possible, returning the
  /// server's answer. Offline (or with the server down) it's kept and sent
  /// later, and this throws an [ApiError] that [ApiError.isQueued], whose
  /// message tells the person so. A refusal throws the server's error and
  /// isn't kept.
  Future<Object?> run({
    required String method,
    required String path,
    Object? body,
    required String kind,
    required String label,
    OutboxFile? file,
    Uint8List? fileBytes,
    List<OutboxFile> files = const [],
    List<Uint8List> filesBytes = const [],
  }) async {
    final item = await add(
        method: method,
        path: path,
        body: body,
        kind: kind,
        label: label,
        file: file,
        fileBytes: fileBytes,
        files: files,
        filesBytes: filesBytes);
    await flush();
    switch (item.status) {
      case OutboxStatus.sent:
        return item.response;
      case OutboxStatus.failed:
        await discard(item.id);
        throw ApiError(status: item.errorStatus ?? 400, code: item.errorCode ?? 'REFUSED', message: item.errorMessage ?? '');
      case OutboxStatus.waiting:
      case OutboxStatus.sending:
        throw ApiError(status: 0, code: ApiError.queuedCode, message: CoreStrings.of(_language()).savedForLater);
    }
  }

  /// Sends whatever is waiting, oldest first. Stops at the first item that
  /// can't get through (offline, or the server is down), to keep the order.
  /// Called while a send is under way, it waits for that one.
  Future<void> flush() => _running ??= _sendWaiting().whenComplete(() => _running = null);

  Future<void>? _running;

  Future<void> _sendWaiting() async {
    while (true) {
      final item = _items.where((i) => i.status == OutboxStatus.waiting).firstOrNull;
      if (item == null) return;
      item
        ..status = OutboxStatus.sending
        ..attempts += 1;
      notifyListeners();
      try {
        item.response = await _api.send(item.method, item.path, body: await _bodyWithFile(item), idempotencyKey: item.id);
        item.status = OutboxStatus.sent;
        await _removeFiles(item);
      } on ApiError catch (e) {
        if (_worthRetrying(e)) {
          item.status = OutboxStatus.waiting;
          await _save();
          notifyListeners();
          return;
        }
        item
          ..status = OutboxStatus.failed
          ..errorCode = e.code
          ..errorMessage = e.message
          ..errorStatus = e.status;
      }
      await _save();
      notifyListeners();
      _results.add(item);
    }
  }

  /// The body, with the files' storage paths once they're uploaded
  /// (uploading those not yet up first; an upload failure is an [ApiError] too).
  Future<Object?> _bodyWithFile(OutboxItem item) async {
    if (item.files.isEmpty) return item.body;
    final body = {...(item.body as Map<String, dynamic>? ?? const {})};
    for (var i = 0; i < item.files.length; i++) {
      final file = item.files[i];
      if (file.path == null) {
        final upload = _upload ?? (throw StateError('This outbox has no uploader for queued files'));
        final stored = await _store.read(_fileKey(item.id, i));
        if (stored == null) throw const ApiError(status: 0, code: 'UPLOAD_FAILED', message: '');
        file.path = await upload(file.folder, base64Decode(stored), extension: file.extension, contentType: file.contentType);
        await _save();
      }
      if (file.list) {
        body[file.field] = [...(body[file.field] as List? ?? const []), file.path];
      } else {
        body[file.field] = file.path;
      }
    }
    return body;
  }

  /// Offline, the server down or busy, or the first try still running: later.
  static bool _worthRetrying(ApiError e) =>
      e.isOffline || e.status >= 500 || e.status == 429 || e.code == 'REQUEST_IN_PROGRESS';

  Future<void> retry(String id) async {
    final item = _items.firstWhere((i) => i.id == id);
    item
      ..status = OutboxStatus.waiting
      ..errorCode = null
      ..errorMessage = null
      ..errorStatus = null;
    await _save();
    notifyListeners();
    await flush();
  }

  Future<void> discard(String id) async {
    final item = _items.where((i) => i.id == id).firstOrNull;
    if (item != null) await _removeFiles(item);
    _items.removeWhere((i) => i.id == id);
    await _save();
    notifyListeners();
  }

  /// Drops the queue of the person signing out.
  Future<void> clear() async {
    _items.clear();
    await _store.remove(_key);
    await _store.clear('outbox-files/$_scope/');
    notifyListeners();
  }

  Future<void> _save() => _store.write(_key, jsonEncode([for (final i in _items) i.toJson()]));

  @override
  void dispose() {
    _results.close();
    super.dispose();
  }
}
