import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:salguri_core/src/offline/store_file.dart';

import 'support.dart';

void main() {
  group('offline copies', () {
    test('a screen opens offline with what it last showed, and when that was', () async {
      final backend = FakeBackend((_) => json({'title': 'Villa in Hodan'}));
      final api = backend.api();
      final cache = OfflineCache(MemoryStore())..useScope('u1');

      final fresh = await cache.load('listing/1', () => api.get('/public/listings/1'));
      expect(fresh.fromCache, isFalse);

      backend.offline = true;
      final stored = await cache.load('listing/1', () => api.get('/public/listings/1'));
      expect(stored.fromCache, isTrue);
      expect(stored.value, {'title': 'Villa in Hodan'});

      // Nothing stored: the offline error itself.
      await expectLater(cache.load('listing/2', () => api.get('/public/listings/2')), throwsA(isA<ApiError>()));
    });

    test('watching shows the stored copy first, then the fresh one', () async {
      final cache = OfflineCache(MemoryStore())..useScope('u1');
      await cache.write('jobs', ['old']);

      final seen = await cache.watch('jobs', () async => ['new']).toList();

      expect(seen.map((c) => ('${c.value}', c.fromCache)), [('[old]', true), ('[new]', false)]);
    });

    test("leaving a business drops its copies only; signing out drops everyone's", () async {
      final cache = OfflineCache(MemoryStore());
      cache.useScope('u1/b1');
      await cache.write('jobs', [1]);
      cache.useScope('u1/b2');
      await cache.write('jobs', [2]);

      await cache.clearScope('u1/b1');
      cache.useScope('u1/b1');
      expect(await cache.read('jobs'), isNull);
      cache.useScope('u1/b2');
      expect((await cache.read('jobs'))!.value, [2]);

      await cache.clearAll();
      expect(await cache.read('jobs'), isNull);
    });

    test('files survive a restart and can be wiped by prefix', () async {
      final folder = await Directory.systemTemp.createTemp('salguri_store');
      addTearDown(() => folder.delete(recursive: true));
      await FileStore(folder).write('cache/u1/jobs', '[1]');
      await FileStore(folder).write('outbox/u1', '[]');

      final reopened = FileStore(folder);
      expect(await reopened.read('cache/u1/jobs'), '[1]');
      await reopened.clear('cache/');
      expect(await reopened.read('cache/u1/jobs'), isNull);
      expect(await reopened.read('outbox/u1'), '[]');
    });
  });

  group('queued actions', () {
    test('wait offline and go out in order, once, with their own key, after a restart too', () async {
      final backend = FakeBackend((r) => json({'id': 'server-${r.url.pathSegments.last}'}))..offline = true;
      final store = MemoryStore();
      final outbox = Outbox(api: backend.api(), store: store);
      await outbox.open('u1');

      final first = await outbox.add(method: 'POST', path: '/me/jobs/j1/start', body: {'occurred_at': '2026-10-25T08:00:00Z'}, kind: 'job_start', label: 'Start job');
      await outbox.add(method: 'POST', path: '/me/jobs/j1/complete', kind: 'job_complete', label: 'Finish job');
      await outbox.flush();
      expect(outbox.pending, 2);

      // The app restarts; the connection is back.
      backend.offline = false;
      final restarted = Outbox(api: backend.api(), store: store);
      final sent = restarted.results.take(2).toList();
      await restarted.open('u1');
      await restarted.flush();

      final answered = backend.requests.where((r) => r.headers['Idempotency-Key'] != null).toList();
      expect(answered.map((r) => r.url.path).toList().sublist(answered.length - 2), ['/api/v1/me/jobs/j1/start', '/api/v1/me/jobs/j1/complete']);
      expect(answered[answered.length - 2].headers['Idempotency-Key'], first.id);
      expect((await sent).map((i) => i.response), [{'id': 'server-start'}, {'id': 'server-complete'}]);
      expect(restarted.pending, 0);
    });

    test('a queued file goes up first when the connection is back, and its path goes in the body', () async {
      final backend = FakeBackend((r) => json({'id': 'receipt-1'}))..offline = true;
      final store = MemoryStore();
      final uploaded = <String>[];
      var uploadOffline = true;
      Future<String> upload(String folder, Uint8List bytes, {required String extension, required String contentType}) async {
        if (uploadOffline) throw const ApiError(status: 0, code: ApiError.offlineCode, message: 'offline');
        uploaded.add('$folder:${bytes.length}:$contentType');
        return '$folder/photo.$extension';
      }

      final outbox = Outbox(api: backend.api(), store: store, upload: upload);
      await outbox.open('u1');
      await outbox.add(
        method: 'POST', path: '/me/payment-receipts', body: {'kind': 'rent', 'amount': 650}, kind: 'payment_receipt', label: 'Rent',
        file: OutboxFile(folder: 'receipts/u1', extension: 'jpg', contentType: 'image/jpeg', field: 'file_path'),
        fileBytes: Uint8List.fromList(List.filled(10, 7)),
      );
      await outbox.flush();
      expect(outbox.pending, 1);
      expect(uploaded, isEmpty);

      // After a restart, back online: the photo goes up, then the receipt with its path.
      uploadOffline = false;
      backend.offline = false;
      final restarted = Outbox(api: backend.api(), store: store, upload: upload);
      await restarted.open('u1');
      await restarted.flush();
      expect(uploaded, ['receipts/u1:10:image/jpeg']);
      final sent = backend.requests.lastWhere((r) => r.url.path == '/api/v1/me/payment-receipts');
      expect(jsonDecode(sent.body), {'kind': 'rent', 'amount': 650, 'file_path': 'receipts/u1/photo.jpg'});
      expect(restarted.pending, 0);
      expect(await store.read('outbox-files/u1/${restarted.items.single.id}'), isNull, reason: 'the kept copy goes once sent');
    });

    test('an action from a screen answers at once online, is saved offline, and a refusal is shown, not kept', () async {
      var offline = false;
      var refuse = false;
      final backend = FakeBackend((r) => refuse ? error(409, 'OFFER_CLOSED', 'Another provider was first') : json({'id': 'x1'}));
      final store = MemoryStore();
      final outbox = Outbox(api: backend.api(), store: store, language: () => 'so');
      await outbox.open('u1');

      expect(await outbox.run(method: 'POST', path: '/me/a', kind: 'k', label: 'a'), {'id': 'x1'});

      backend.offline = offline = true;
      final saved = await outbox.run(method: 'POST', path: '/me/b', kind: 'k', label: 'b').then<ApiError?>((_) => null, onError: (e) => e as ApiError);
      expect(saved!.isQueued, isTrue);
      expect(saved.message, contains('taleefankan'));
      expect(outbox.pending, 1);

      backend.offline = offline = !offline;
      await outbox.flush();
      expect(outbox.pending, 0);

      refuse = true;
      final refused = await outbox.run(method: 'POST', path: '/me/c', kind: 'k', label: 'c').then<ApiError?>((_) => null, onError: (e) => e as ApiError);
      expect(refused!.code, 'OFFER_CLOSED');
      expect(refused.message, 'Another provider was first');
      expect(outbox.items.where((i) => i.status == OutboxStatus.failed), isEmpty);
    });

    test("a refusal is kept with the server's reason until retried or discarded", () async {
      final backend = FakeBackend((_) => error(409, 'JOB_REASSIGNED', 'Shaqadan waxaa loo wareejiyay qof kale'));
      final outbox = Outbox(api: backend.api(), store: MemoryStore());
      await outbox.open('u1');

      final item = await outbox.add(method: 'POST', path: '/me/jobs/j1/complete', kind: 'job_complete', label: 'Finish job');
      await outbox.flush();

      expect(item.status, OutboxStatus.failed);
      expect(item.errorCode, 'JOB_REASSIGNED');
      expect(item.errorMessage, 'Shaqadan waxaa loo wareejiyay qof kale');

      await outbox.discard(item.id);
      expect(outbox.items, isEmpty);
    });

    test('a server that is down is tried again later, keeping the order', () async {
      var down = true;
      final backend = FakeBackend((_) => down ? error(503, 'SERVICE_UNAVAILABLE') : json({}));
      final outbox = Outbox(api: backend.api(), store: MemoryStore());
      await outbox.open('u1');

      await outbox.add(method: 'POST', path: '/me/a', kind: 'k', label: 'a');
      await outbox.add(method: 'POST', path: '/me/b', kind: 'k', label: 'b');
      await outbox.flush();
      expect(backend.requests.map((r) => r.url.path).toSet(), {'/api/v1/me/a'});
      expect(outbox.pending, 2);

      down = false;
      await outbox.flush();
      expect(outbox.pending, 0);
      expect(backend.requests.last.url.path, '/api/v1/me/b');
    });

    test("each person has their own queue, and signing out drops it", () async {
      final store = MemoryStore();
      final backend = FakeBackend((_) => json({}))..offline = true;
      final outbox = Outbox(api: backend.api(), store: store);
      await outbox.open('u1');
      await outbox.add(method: 'POST', path: '/me/a', kind: 'k', label: 'a');

      await outbox.open('u2');
      expect(outbox.items, isEmpty);
      await outbox.open('u1');
      expect(outbox.items, hasLength(1));

      await outbox.clear();
      await outbox.open('u1');
      expect(outbox.items, isEmpty);
    });
  });
}
