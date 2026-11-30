import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_client.dart';
import 'api/api_error.dart';
import 'app_check.dart';
import 'auth/account.dart';
import 'auth/auth_service.dart';
import 'config.dart';
import 'dates.dart';
import 'device.dart';
import 'offline/connection.dart';
import 'offline/offline_cache.dart';
import 'chat.dart';
import 'support.dart';
import 'offline/outbox.dart';
import 'offline/store.dart';
import 'strings.dart';
import 'uploads.dart';

/// Everything the app shares, started once in main():
///
///   final salguri = await Salguri.start(AppKind.customer);
///
/// It wires the pieces together: signing in opens the person's offline
/// copies and queue, signing out (or being signed out by the server)
/// wipes them, and the queue is sent whenever the connection returns.
class Salguri {
  Salguri._(this.config, this.device, this.language, this.api, this.auth, this.cache, this.outbox, this.connection, this.uploads);

  final SalguriConfig config;
  final DeviceIdentity device;

  /// en | so. The app's texts follow it; the server writes its messages,
  /// notifications and emails in it.
  final ValueNotifier<String> language;
  final ApiClient api;
  final AuthService auth;
  final OfflineCache cache;
  final Outbox outbox;
  final Connection connection;
  final FileUploads uploads;

  /// The customer's chat (`/me`); a business opens its own with [chatFor].
  late final ChatApi chat = ChatApi(base: '/me', api: api, cache: cache, outbox: outbox);

  /// A business's chat (`/businesses/{businessId}`).
  ChatApi chatFor(String businessId) => ChatApi(base: '/businesses/$businessId', api: api, cache: cache, outbox: outbox);

  late final InboxApi inbox = InboxApi(api: api, cache: cache, outbox: outbox);

  /// Support with the Salguri team: requests and live chat (`/support`).
  late final SupportApi support = SupportApi(api: api, cache: cache, outbox: outbox);

  /// The one instance, once [start] has run.
  static Salguri? _instance;

  /// The started instance (Salguri.start runs it once, before runApp).
  static Salguri get instance => _instance ?? (throw StateError('Salguri.start has not run'));

  /// False only before Salguri.start, e.g. in widget tests of single screens.
  static bool get isStarted => _instance != null;

  static const _languageKey = 'salguri.language';

  static Future<Salguri> start(AppKind app, {SalguriConfig? config}) async {
    config ??= SalguriConfig.fromEnvironment(app);
    await Firebase.initializeApp(options: config.firebaseOptions);
    if (config.emulatorHost case final host?) {
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      await FirebaseStorage.instance.useStorageEmulator(host, 9199);
    }

    final prefs = await SharedPreferences.getInstance();
    final language = ValueNotifier(prefs.getString(_languageKey) ?? _deviceLanguage());
    await SalguriDates.initialize();
    SalguriDates.useLanguage(language.value);
    language.addListener(() => SalguriDates.useLanguage(language.value));
    final device = await DeviceIdentity.load();
    final store = await LocalStore.open();
    final connection = Connection();

    late final AuthService auth;
    final appCheck = await AppCheckTokens.start(config);
    final api = ApiClient(
      config: config,
      device: device,
      appCheckToken: appCheck.current,
      token: ({bool forceRefresh = false}) => auth.idToken(forceRefresh: forceRefresh),
      language: () => language.value,
      onReachability: (reached) => reached ? connection.reportReached() : connection.reportUnreachable(),
    );
    auth = AuthService(config: config, api: api, language: () => language.value);
    final cache = OfflineCache(store);
    final uploads = FileUploads(language: () => language.value);
    final outbox = Outbox(api: api, store: store, upload: uploads.upload, language: () => language.value);
    final salguri = Salguri._(config, device, language, api, auth, cache, outbox, connection, uploads);
    salguri._pushToken = prefs.getString(_pushTokenKey);
    salguri._wire();
    await connection.start();
    _instance = salguri;
    return salguri;
  }

  void _wire() {
    auth.account.addListener(() {
      final account = auth.account.value;
      if (account == null) return;
      cache.useScope(account.uid);
      unawaited(outbox.open(account.uid));
      unawaited(_registerDevice());
      // The account's language wins over this device's, so they match everywhere.
      if (account.language != language.value) unawaited(_saveLanguage(account.language));
    });
    auth.onSignOut(() async {
      await cache.clearAll();
      await outbox.clear();
    });
    api.sessionEnded.listen((error) {
      if (auth.firebaseUser != null) unawaited(auth.endSessionFor(error: error));
    });
    connection.online.addListener(() {
      if (!connection.online.value) return;
      unawaited(_backOnline());
    });
  }

  bool _checkingBack = false;

  /// Back online: read the account again first (it may have been suspended,
  /// deleted or signed out everywhere meanwhile), then send what was queued.
  Future<void> _backOnline() async {
    if (_checkingBack) return;
    _checkingBack = true;
    try {
      if (auth.account.value != null) {
        try {
          final me = await auth.refreshAccount();
          if (me == null) return; // signed out: suspended or deleted
        } on ApiError {
          // Refused (the session listener signs out) or unreachable again:
          // the queue waits for the next chance.
          if (auth.account.value == null || !connection.online.value) return;
        }
      }
      await outbox.flush();
      if (_deviceUnsent && auth.account.value != null) await _registerDevice();
    } finally {
      _checkingBack = false;
    }
  }

  /// Changes the language here and on the account (for notifications and emails).
  Future<void> setLanguage(String code) async {
    await _saveLanguage(code);
    if (auth.account.value != null) {
      await outbox.add(method: 'PATCH', path: '/me', body: {'language': code}, kind: 'language', label: code);
    }
  }

  Future<void> _saveLanguage(String code) async {
    language.value = code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, code);
  }

  static const _pushTokenKey = 'salguri.push_id';

  /// This install's push id, kept on the device. Firebase reports it when
  /// it is first created or changes, not at every launch, while signing out
  /// removes it from the server: without the stored copy, the next sign-in
  /// would register the device with no push id and pushes would stop.
  String? _pushToken;
  bool _deviceUnsent = false;

  /// Tells the backend about this device and its push id (the Firebase
  /// Installation ID), once the app has one.
  ///
  /// The apps call this at every start with the id Firebase keeps on the
  /// device (a local read). The backend is only told when the id is new or
  /// different: an unchanged id is already sent with the device's own
  /// registration at each sign-in.
  Future<void> registerPushToken(String? token) async {
    if (token == _pushToken) return;
    _pushToken = token;
    final prefs = await SharedPreferences.getInstance();
    if (token == null) {
      await prefs.remove(_pushTokenKey);
    } else {
      await prefs.setString(_pushTokenKey, token);
    }
    if (auth.account.value != null) await _registerDevice();
  }

  Future<void> _registerDevice() async {
    final prefs = await SharedPreferences.getInstance();
    // The id this app had before it moved to the id that outlives
    // reinstalling: the backend folds that entry into this one, so the
    // update doesn't leave a second copy of this device behind.
    final replaces = prefs.getString(DeviceIdentity.replacedKey);
    try {
      await api.put('/me/devices/current', body: {
        'replaces': ?replaces,
        'platform': device.platform,
        'model': switch (device.platform) {
          'windows' => 'Windows computer',
          'macos' => 'Mac',
          'android' => 'Android phone',
          'ios' => 'iPhone',
          _ => 'Web browser',
        },
        'app_version': device.appVersion,
        'push_token': _pushToken,
      });
      _deviceUnsent = false;
      if (replaces != null) await prefs.remove(DeviceIdentity.replacedKey);
    } on ApiError {
      // Offline: sent again once back online.
      _deviceUnsent = true;
    }
  }

  static String _deviceLanguage() =>
      PlatformDispatcher.instance.locales.any((l) => l.languageCode == 'so') ? 'so' : 'en';

  /// The account signed in, if any.
  Account? get account => auth.account.value;
}

/// Closing an account. These need the connection: the server signs out
/// every device at once, so they can't wait in the outbox. Offline they
/// throw an [ApiError] with [ApiError.isOffline] and the message
/// [CoreStrings.offlineTryWhenConnected], for a toast.
extension AccountClosing on Salguri {
  /// Deactivates the account (`POST /me/account/deactivate`): the profile is
  /// hidden and every device is signed out; signing in again restores it.
  /// This device is signed out here once the server agreed.
  Future<void> deactivateAccount() async {
    await _online(() => api.post('/me/account/deactivate'));
    await auth.endSession();
  }

  /// Asks for the account to be deleted after 90 days
  /// (`POST /me/account/deletion`); signing in again before then restores it.
  /// This device is signed out here once the server agreed.
  Future<void> requestAccountDeletion({String? reason}) async {
    await _online(() => api.post('/me/account/deletion', body: {'reason': reason}));
    await auth.endSession();
  }

  /// Takes back a deletion request (`DELETE /me/account/deletion`).
  Future<void> cancelAccountDeletion() async {
    await _online(() => api.delete('/me/account/deletion'));
    await auth.accountChanged(Account.fromJson(await api.get('/me') as Map<String, dynamic>));
  }

  Future<void> _online(Future<dynamic> Function() call) async {
    final offline = ApiError.offline(CoreStrings.of(language.value).offlineTryWhenConnected);
    if (!connection.online.value) throw offline;
    try {
      await call();
    } on ApiError catch (e) {
      if (e.isOffline) throw offline;
      rethrow;
    }
  }
}

/// The warnings the Salguri team gave the signed-in person.
extension MyWarnings on Salguri {
  /// `GET /me/warnings`, newest first; offline, the copy last seen.
  Future<List<WarningItem>> myWarnings() async {
    final cached = await cache.load('me/warnings', () => api.get('/me/warnings'));
    return [for (final w in cached.value as List? ?? const []) WarningItem.fromJson(w as Map<String, dynamic>)];
  }
}
