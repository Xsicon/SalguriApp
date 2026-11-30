import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../device.dart';
import '../strings.dart';
import 'api_error.dart';
import 'page.dart';

/// The person's ID token; [forceRefresh] fetches a new one (after the
/// backend changed their claims, or when it refused the old one).
typedef TokenProvider = Future<String?> Function({bool forceRefresh});

/// Every call to the Salguri API (`/api/v1`) goes through here. It adds
/// the sign-in token and the headers the backend expects (app, version,
/// platform, device, language), sends and reads snake_case JSON, and turns
/// every failure into an [ApiError] whose message is ready to show.
class ApiClient {
  ApiClient({
    required SalguriConfig config,
    required DeviceIdentity device,
    required TokenProvider token,
    required String Function() language,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 20),
    this.onReachability,
    Future<String?> Function()? appCheckToken,
  })  : _base = '${config.apiBaseUrl.replaceAll(RegExp(r'/+$'), '')}/api/v1',
        _app = config.app,
        _device = device,
        _token = token,
        _appCheckToken = appCheckToken,
        _language = language,
        _http = httpClient ?? http.Client();

  final String _base;
  final AppKind _app;
  final DeviceIdentity _device;
  final TokenProvider _token;
  final Future<String?> Function()? _appCheckToken;
  final String Function() _language;
  final http.Client _http;
  final Duration timeout;

  /// Told after every call whether the server answered (true) or couldn't be reached (false).
  final void Function(bool reached)? onReachability;

  final _upgradeRequired = StreamController<ApiError>.broadcast();
  final _sessionEnded = StreamController<ApiError>.broadcast();

  /// The backend no longer accepts this version of the app (426): show the
  /// update screen.
  Stream<ApiError> get upgradeRequired => _upgradeRequired.stream;

  /// The backend refused the person outright (signed out everywhere,
  /// suspended or deleted): wipe what's stored and go to sign-in.
  Stream<ApiError> get sessionEnded => _sessionEnded.stream;

  Future<dynamic> get(String path, {Map<String, Object?>? query}) => send('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body, String? idempotencyKey}) =>
      send('POST', path, body: body, idempotencyKey: idempotencyKey);

  Future<dynamic> put(String path, {Object? body}) => send('PUT', path, body: body);

  Future<dynamic> patch(String path, {Object? body}) => send('PATCH', path, body: body);

  Future<dynamic> delete(String path) => send('DELETE', path);

  /// One page of a list. Pass the previous page's [Page.nextCursor] as
  /// [cursor] for the next one.
  Future<Page<T>> page<T>(
    String path,
    T Function(Map<String, dynamic> json) item, {
    Map<String, Object?>? query,
    String? cursor,
    int? limit,
  }) async {
    final json = await get(path, query: {...?query, 'cursor': cursor, 'limit': limit}) as Map<String, dynamic>;
    return Page.fromJson(json, item);
  }

  Future<dynamic> send(String method, String path, {Map<String, Object?>? query, Object? body, String? idempotencyKey}) async {
    var response = await _attempt(method, path, query, body, idempotencyKey, refreshToken: false);
    // An expired or revoked token: try once more with a fresh one.
    if (response.statusCode == 401) {
      response = await _attempt(method, path, query, body, idempotencyKey, refreshToken: true);
    }
    return _read(response);
  }

  /// [query] values may be lists (a repeated key, e.g. amenity=wifi&amenity=parking); nulls are left out.
  Uri uri(String path, [Map<String, Object?>? query]) {
    String text(Object value) => value is DateTime ? value.toUtc().toIso8601String() : '$value';
    final values = <String, Object>{
      for (final e in (query ?? const {}).entries)
        if (e.value case final Object value when value is! Iterable || value.isNotEmpty)
          e.key: value is Iterable ? [for (final v in value) text(v as Object)] : text(value),
    };
    final url = Uri.parse('$_base${path.startsWith('/') ? path : '/$path'}');
    return values.isEmpty ? url : url.replace(queryParameters: {...url.queryParameters, ...values});
  }

  Future<http.Response> _attempt(
    String method,
    String path,
    Map<String, Object?>? query,
    Object? body,
    String? idempotencyKey, {
    required bool refreshToken,
  }) async {
    final token = await _token(forceRefresh: refreshToken);
    final appCheck = await _appCheckToken?.call();
    final request = http.Request(method, uri(path, query))
      ..headers.addAll({
        'Accept': 'application/json',
        'Accept-Language': _language(),
        'X-App': _app.header,
        'X-App-Version': _device.appVersion,
        'X-App-Platform': _device.platform,
        'X-Device-Id': _device.deviceId,
        if (token != null) 'Authorization': 'Bearer $token',
        'X-Firebase-AppCheck': ?appCheck,
        'Idempotency-Key': ?idempotencyKey,
      });
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body, toEncodable: _encodable);
    }
    try {
      final response = await http.Response.fromStream(await _http.send(request).timeout(timeout));
      onReachability?.call(true);
      return response;
    } on TimeoutException {
      onReachability?.call(false);
      throw ApiError.offline(CoreStrings.of(_language()).serverUnreachable);
    } on http.ClientException {
      onReachability?.call(false);
      throw ApiError.offline(CoreStrings.of(_language()).offline);
    } on Exception catch (e) {
      // SocketException and friends (dart:io isn't available on the web).
      if (!e.runtimeType.toString().contains('Socket')) rethrow;
      onReachability?.call(false);
      throw ApiError.offline(CoreStrings.of(_language()).offline);
    }
  }

  dynamic _read(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return text.isEmpty ? null : jsonDecode(text);
    }

    ApiError error;
    try {
      error = ApiError.fromJson(response.statusCode, jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      // Not the backend's error format: a proxy or load balancer answered.
      error = ApiError(
        status: response.statusCode,
        code: response.statusCode >= 500 ? 'SERVICE_UNAVAILABLE' : 'UNKNOWN',
        message: CoreStrings.of(_language()).serverUnreachable,
      );
    }
    if (error.code == ApiErrorCodes.upgradeRequired) _upgradeRequired.add(error);
    if (response.statusCode == 401 || error.code == ApiErrorCodes.accountSuspended) {
      _sessionEnded.add(error);
    }
    throw error;
  }

  static Object? _encodable(Object? value) => value is DateTime ? value.toUtc().toIso8601String() : value;

  void close() {
    _http.close();
    _upgradeRequired.close();
    _sessionEnded.close();
  }
}
