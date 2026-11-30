import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'store.dart';

Future<LocalStore> openStore() async {
  final base = await getApplicationSupportDirectory();
  return FileStore(Directory('${base.path}${Platform.pathSeparator}salguri_offline'));
}

/// One file per key, named by the key in base64url so any key is a safe
/// file name. Written to a temporary file first, so a crash mid-write
/// never leaves half a document. Each write has its own temporary file:
/// two screens can save the same key at once.
class FileStore implements LocalStore {
  FileStore(this.directory);

  final Directory directory;
  int _writes = 0;

  File _file(String key) => File('${directory.path}${Platform.pathSeparator}${base64Url.encode(utf8.encode(key))}.json');

  @override
  Future<String?> read(String key) async {
    final file = _file(key);
    try {
      return await file.exists() ? await file.readAsString() : null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    await directory.create(recursive: true);
    final file = _file(key);
    final temporary = File('${file.path}.${_writes++}.tmp');
    try {
      await temporary.writeAsString(value, flush: true);
      await temporary.rename(file.path);
    } on FileSystemException {
      // Windows refuses to replace a file another save has open. The other
      // save's copy is as fresh, and this copy is only a cache.
      try {
        await temporary.delete();
      } on FileSystemException {
        return;
      }
    }
  }

  @override
  Future<void> remove(String key) async {
    final file = _file(key);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear([String prefix = '']) async {
    if (!await directory.exists()) return;
    await for (final entry in directory.list()) {
      if (entry is! File || !entry.path.endsWith('.json')) continue;
      final name = entry.uri.pathSegments.last;
      final key = utf8.decode(base64Url.decode(name.substring(0, name.length - '.json'.length)));
      if (key.startsWith(prefix)) await entry.delete();
    }
  }
}
