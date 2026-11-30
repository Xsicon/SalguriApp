import 'package:flutter_test/flutter_test.dart';
import 'package:salguri_core/salguri_core.dart';

import 'support.dart';

void main() {
  test('every call carries the token and the headers the backend expects', () async {
    final backend = FakeBackend((_) => json({'ok': true}));
    final api = backend.api();

    expect(await api.post('/me/service-requests', body: {'when': DateTime.utc(2026, 10, 25, 9)}, idempotencyKey: 'key-12345678'), {'ok': true});

    final request = backend.requests.single;
    expect(request.url.toString(), 'http://api.test/api/v1/me/service-requests');
    expect(request.headers['Authorization'], 'Bearer token-1');
    expect(request.headers['Accept-Language'], 'so');
    expect(request.headers['X-App'], 'business');
    expect(request.headers['X-App-Version'], '1.2.3');
    expect(request.headers['X-App-Platform'], 'android');
    expect(request.headers['X-Device-Id'], 'device-1');
    expect(request.headers['Idempotency-Key'], 'key-12345678');
    expect(request.body, '{"when":"2026-10-25T09:00:00.000Z"}');
  });

  test('the App Check token goes with a call when there is one, and is left out when there is none', () async {
    final backend = FakeBackend((_) => json({'ok': true}));
    ApiClient client(String? token) => ApiClient(
          config: testConfig,
          device: testDevice,
          token: ({bool forceRefresh = false}) async => 'token-1',
          language: () => 'so',
          httpClient: backend.client,
          appCheckToken: () async => token,
        );

    await client('app-check-1').get('/public/plans');
    await client(null).get('/public/plans');

    expect(backend.requests.first.headers['X-Firebase-AppCheck'], 'app-check-1');
    expect(backend.requests.last.headers.containsKey('X-Firebase-AppCheck'), isFalse);
  });

  test('a refusal comes back as an ApiError with the message to show', () async {
    final backend = FakeBackend((_) => json({
          'status': 409,
          'code': 'ACCOUNT_DELETION_BLOCKED',
          'message': 'Akoonkaaga lama tirtiri karo',
          'request_id': 'req-9',
          'errors': {
            'email': [{'code': 'INVALID_FORMAT', 'message': 'Iimayl sax ah geli'}]
          },
          'args': {'reasons': 'active_lease'},
        }, 409));

    final error = await backend.api().post('/me/account/deletion').then<ApiError?>((_) => null, onError: (e) => e as ApiError);

    expect(error!.code, 'ACCOUNT_DELETION_BLOCKED');
    expect(error.message, 'Akoonkaaga lama tirtiri karo');
    expect(error.requestId, 'req-9');
    expect(error.fieldErrors['email']!.single.code, 'INVALID_FORMAT');
    expect(error.fieldMessage('email'), 'Iimayl sax ah geli');
    expect(error.args['reasons'], 'active_lease');
  });

  test('a refused token is refreshed once, and a second refusal ends the session', () async {
    var calls = 0;
    final backend = FakeBackend((r) => ++calls == 1 ? error(401, 'UNAUTHENTICATED') : json({'uid': 'u1'}));
    final refreshes = <bool>[];
    final api = backend.api(refreshes: refreshes);

    expect(await api.get('/me'), {'uid': 'u1'});
    expect(refreshes, [false, true]);
    expect(backend.requests.last.headers['Authorization'], 'Bearer token-1-fresh');

    backend.handle = (_) => error(401, 'SESSION_REVOKED');
    final ended = expectLater(api.sessionEnded, emits(isA<ApiError>().having((e) => e.code, 'code', 'SESSION_REVOKED')));
    await expectLater(api.get('/me'), throwsA(isA<ApiError>()));
    await ended;
  });

  test('an old app version is told to update', () async {
    final api = FakeBackend((_) => error(426, 'UPGRADE_REQUIRED')).api();
    final told = expectLater(api.upgradeRequired, emits(isA<ApiError>()));
    await expectLater(api.get('/public/listings'), throwsA(isA<ApiError>()));
    await told;
  });

  test('no connection is an offline error, and reported', () async {
    final backend = FakeBackend((_) => json({}))..offline = true;
    final reachability = <bool>[];

    final error = await backend.api(reachability: reachability).get('/me').then<ApiError?>((_) => null, onError: (e) => e as ApiError);

    expect(error!.isOffline, isTrue);
    expect(error.message, CoreStrings.of('so').offline);
    expect(reachability, [false]);
  });

  test('pages are read with their cursor, and empty query values are left out', () async {
    final backend = FakeBackend((_) => json({
          'items': [
            {'id': 'a'},
            {'id': 'b'}
          ],
          'next_cursor': 'c2',
        }));

    final page = await backend.api().page('/public/listings', (j) => j['id'] as String, query: {'city': 'Mogadishu', 'beds': null}, cursor: 'c1');

    expect(page.items, ['a', 'b']);
    expect(page.nextCursor, 'c2');
    expect(backend.requests.single.url.queryParameters, {'city': 'Mogadishu', 'cursor': 'c1'});

    await backend.api().get('/public/listings', query: {'amenity': ['wifi', 'parking'], 'district': <String>[]});
    expect(backend.requests.last.url.queryParametersAll, {'amenity': ['wifi', 'parking']});
  });
}
