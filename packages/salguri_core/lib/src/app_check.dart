import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import 'config.dart';

/// Firebase App Check: the proof that a call comes from the real app, sent
/// with every API call in `X-Firebase-AppCheck`.
///
/// It never holds a call back: with no token to hand (offline, or the app
/// isn't registered in App Check yet) the call goes without one, and the
/// backend decides what that means.
class AppCheckTokens {
  AppCheckTokens._(this._active);

  final bool _active;

  static const _wait = Duration(seconds: 3);

  /// Play Integrity on Android, App Attest on iOS, reCAPTCHA Enterprise on the
  /// web (which needs its site key); debug tokens in a debug build. Nothing
  /// on the emulators, which have no App Check.
  static Future<AppCheckTokens> start(SalguriConfig config) async {
    final usable = !config.usesEmulators && (!kIsWeb || SalguriConfig.webAppCheckKey.isNotEmpty);
    if (!usable) return AppCheckTokens._(false);
    try {
      await FirebaseAppCheck.instance.activate(
        providerWeb: kIsWeb ? ReCaptchaEnterpriseProvider(SalguriConfig.webAppCheckKey) : null,
        providerAndroid: kDebugMode ? const AndroidDebugProvider() : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode ? const AppleDebugProvider() : const AppleAppAttestWithDeviceCheckFallbackProvider(),
      );
      return AppCheckTokens._(true);
    } catch (e) {
      debugPrint('[app check] not started: $e');
      return AppCheckTokens._(false);
    }
  }

  /// The current token, or null. Firebase keeps it and renews it itself.
  Future<String?> current() async {
    if (!_active) return null;
    try {
      return await FirebaseAppCheck.instance.getToken().timeout(_wait);
    } catch (e) {
      debugPrint('[app check] no token: $e');
      return null;
    }
  }
}
