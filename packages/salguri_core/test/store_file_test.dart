import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salguri_core/src/offline/store_file.dart';

void main() {
  test('saving one key many times at once never fails and keeps a whole copy', () async {
    final folder = await Directory.systemTemp.createTemp('salguri_store');
    addTearDown(() => folder.delete(recursive: true));
    final store = FileStore(folder);

    await Future.wait([for (var i = 0; i < 40; i++) store.write('conversations', '{"n":$i}')]);

    expect(await store.read('conversations'), matches(RegExp(r'^\{"n":\d+\}$')));
    expect(folder.listSync().where((f) => f.path.endsWith('.tmp')), isEmpty);
  });
}
