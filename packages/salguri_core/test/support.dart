import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salguri_core/salguri_core.dart';

const testConfig = SalguriConfig(
  app: AppKind.business,
  apiBaseUrl: 'http://api.test/',
  firebaseOptions: FirebaseOptions(apiKey: 'k', appId: 'a', messagingSenderId: 'm', projectId: 'demo-salguri'),
  emulatorHost: 'localhost',
);

const testDevice = DeviceIdentity(deviceId: 'device-1', platform: 'android', appVersion: '1.2.3');

/// A fake backend: [handle] answers each request, which is also recorded.
class FakeBackend {
  FakeBackend(this.handle);

  http.Response Function(http.Request request) handle;
  final requests = <http.Request>[];
  bool offline = false;

  http.Client get client => MockClient((request) async {
        requests.add(request);
        if (offline) throw http.ClientException('no route to host');
        return handle(request);
      });

  ApiClient api({String token = 'token-1', List<bool>? refreshes, List<bool>? reachability}) => ApiClient(
        config: testConfig,
        device: testDevice,
        token: ({bool forceRefresh = false}) async {
          refreshes?.add(forceRefresh);
          return forceRefresh ? '$token-fresh' : token;
        },
        language: () => 'so',
        httpClient: client,
        onReachability: reachability?.add,
      );
}

http.Response json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

http.Response error(int status, String code, [String message = 'Fariin']) =>
    json({'status': status, 'code': code, 'message': message, 'request_id': 'req-1'}, status);
