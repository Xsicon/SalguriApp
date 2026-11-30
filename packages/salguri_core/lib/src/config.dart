import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Which app is running: decides the X-App header, which accounts may sign
/// in, and whether the authenticator-app step is required.
enum AppKind {
  customer,
  business;

  String get header => name;
}

/// Where the app finds its backend and its Firebase project.
///
/// Set at build time with --dart-define, so nothing has to be edited by
/// hand to switch between a developer's machine and the real project:
///
///   flutter run --dart-define=USE_EMULATORS=true
///       Local Firebase emulators (project demo-salguri) and a local API.
///       Run backend/run-local.ps1 first.
///
///   flutter run --dart-define=API_BASE_URL=https://api.salguri.com
///               --dart-define=FIREBASE_API_KEY=... (and the other FIREBASE_*)
///       The real project.
class SalguriConfig {
  const SalguriConfig({
    required this.app,
    required this.apiBaseUrl,
    required this.firebaseOptions,
    this.emulatorHost,
  });

  final AppKind app;

  /// Without the /api/v1 part, e.g. https://api.salguri.com
  final String apiBaseUrl;

  final FirebaseOptions firebaseOptions;

  /// Set when running against the local emulators.
  final String? emulatorHost;

  bool get usesEmulators => emulatorHost != null;

  /// The website, where plans and promotions are bought (Stripe runs
  /// only there): --dart-define=WEBSITE_URL=... to point elsewhere.
  static const websiteUrl = String.fromEnvironment('WEBSITE_URL', defaultValue: 'https://salguri.com');

  /// The web push certificate's public key (Firebase console, Cloud
  /// Messaging). Without it, the web app gets no push notifications.
  static const webPushKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

  /// The web app's reCAPTCHA Enterprise site key for App Check. Without it,
  /// the web app sends no App Check token.
  static const webAppCheckKey = String.fromEnvironment('APP_CHECK_WEB_KEY');

  /// The project's Google "Web client ID" (Firebase console, Authentication,
  /// Google): Android needs it for Google sign-in with the system's own
  /// account picker.
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// Apple sign-in is offered only once it's set up (it needs the Apple
  /// developer account): --dart-define=SIGN_IN_WITH_APPLE=true.
  static const appleSignIn = bool.fromEnvironment('SIGN_IN_WITH_APPLE');

  static const _useEmulators = bool.fromEnvironment('USE_EMULATORS');
  static const _apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const _emulatorHost = String.fromEnvironment('EMULATOR_HOST');

  /// The emulator project. demo- projects work only against the emulators,
  /// so nothing done on a developer's machine reaches the real project.
  static const emulatorProjectId = 'demo-salguri';

  factory SalguriConfig.fromEnvironment(AppKind app) {
    if (_useEmulators) {
      // An Android emulator reaches the computer it runs on at 10.0.2.2.
      final host = _emulatorHost.isNotEmpty
          ? _emulatorHost
          : (!kIsWeb && defaultTargetPlatform == TargetPlatform.android ? '10.0.2.2' : 'localhost');
      return SalguriConfig(
        app: app,
        apiBaseUrl: _apiBaseUrl.isNotEmpty ? _apiBaseUrl : 'http://$host:5000',
        emulatorHost: host,
        firebaseOptions: const FirebaseOptions(
          apiKey: 'demo-api-key',
          appId: '1:000000000000:android:0000000000000000',
          messagingSenderId: '000000000000',
          projectId: emulatorProjectId,
          storageBucket: '$emulatorProjectId.firebasestorage.app',
        ),
      );
    }
    if (_apiBaseUrl.isEmpty) {
      throw StateError('API_BASE_URL is not set. Pass --dart-define=USE_EMULATORS=true for local development.');
    }
    return SalguriConfig(
      app: app,
      apiBaseUrl: _apiBaseUrl,
      firebaseOptions: const FirebaseOptions(
        apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
        appId: String.fromEnvironment('FIREBASE_APP_ID'),
        messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
        projectId: String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: 'salguri-cabbd'),
        storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET', defaultValue: 'salguri-cabbd.firebasestorage.app'),
        iosBundleId: String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID'),
      ),
    );
  }
}
