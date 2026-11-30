import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../config.dart';
import '../strings.dart';
import 'account.dart';

/// Where signing in got to. The screens show the next step for each.
/// The person closed Google's account picker without choosing: not an error to show.
class GoogleSignInCancelled implements Exception {
  const GoogleSignInCancelled();
}

sealed class SignInOutcome {
  const SignInOutcome();
}

/// Done: the person can use the app.
class SignedIn extends SignInOutcome {
  const SignedIn(this.account);
  final Account account;
}

/// The account has the authenticator app: ask for its current code and
/// pass it to [AuthService.completeMfa].
class NeedsMfaCode extends SignInOutcome {
  const NeedsMfaCode(this.challenge);
  final MfaChallenge challenge;
}

/// The email isn't confirmed: ask for the 6-digit code sent to it.
class NeedsEmailVerification extends SignInOutcome {
  const NeedsEmailVerification(this.email);
  final String email;
}

/// The second sign-in step, waiting for a code.
class MfaChallenge {
  MfaChallenge._(this._resolver, this._hint);
  final MultiFactorResolver _resolver;
  final MultiFactorInfo _hint;

  /// What the person called the factor when they set it up, e.g. "Authenticator app".
  String? get factorName => _hint.displayName;
}

/// Setting up the authenticator app: show [secretKey] (or a QR code of
/// [qrCodeUrl]), or [openInAuthenticatorApp] on this phone, then pass the
/// code it shows to [AuthService.finishTotpSetup].
class TotpSetup {
  TotpSetup._(this._secret, this.qrCodeUrl);
  final TotpSecret _secret;
  final String qrCodeUrl;

  String get secretKey => _secret.secretKey;

  /// "Set up on this device": opens the authenticator app with the secret filled in.
  Future<void> openInAuthenticatorApp() => _secret.openInOtpApp(qrCodeUrl);
}

/// Signing in and out, creating an account, confirming its email, the
/// forgotten-password steps, and the authenticator app (optional, in both
/// apps). Firebase does the signing in; the backend owns the account (`/me`).
class AuthService {
  AuthService({required SalguriConfig config, required this.api, required String Function() language, FirebaseAuth? auth})
      : _config = config,
        _language = language,
        _auth = auth ?? FirebaseAuth.instance;

  final SalguriConfig _config;
  final ApiClient api;
  final String Function() _language;
  final FirebaseAuth _auth;

  /// The signed-in account, or null. Screens listen to this.
  final ValueNotifier<Account?> account = ValueNotifier(null);

  /// True after the server ended every session of the account
  /// (SESSION_REVOKED) and this device was signed out: the sign-in screen
  /// says "You were signed out on all devices" ([CoreStrings.signedOutEverywhere]).
  /// The apps set it back to false once shown; signing in clears it too.
  final ValueNotifier<bool> signedOutEverywhere = ValueNotifier(false);

  /// Why this device was signed out without the person asking (signed out
  /// everywhere, suspended, deleted), ready to show on the sign-in screen;
  /// null otherwise. The apps set it back to null once shown.
  final ValueNotifier<String?> signOutNotice = ValueNotifier(null);

  /// Set when the account was signed out because the Salguri team suspended
  /// it: the apps show their suspended screen (reason, since when, how to
  /// appeal) in place of the sign-in screen until [clearSuspension].
  final ValueNotifier<AccountSuspension?> suspension = ValueNotifier(null);

  /// The person left the suspended screen (Sign out): back to sign-in.
  void clearSuspension() {
    suspension.value = null;
    signOutNotice.value = null;
  }

  /// Signs out on this device because the server refused the account or
  /// session ([error] from the API, or a /me that says suspended/deleted),
  /// with the notice the sign-in screen shows.
  Future<void> endSessionFor({ApiError? error, Account? account}) async {
    final revoked = error?.code == ApiErrorCodes.sessionRevoked;
    final notice = revoked
        ? _strings.signedOutEverywhere
        : (account?.isDeleted ?? false)
            ? _strings.accountDeleted
            : (account?.isSuspended ?? false) || error?.code == ApiErrorCodes.accountSuspended
                ? (error?.message.isNotEmpty ?? false ? error!.message : _strings.accountSuspended)
                : null;
    // ACCOUNT_SUSPENDED is also the answer for a deleted account; only a
    // suspension carries a reason and a date, and only it gets the screen.
    final suspended = (account?.isSuspended ?? false) ||
        (account == null && error?.code == ApiErrorCodes.accountSuspended && error?.args['since'] != null);
    await endSession();
    signedOutEverywhere.value = revoked;
    signOutNotice.value = notice;
    if (suspended) {
      suspension.value = AccountSuspension(
        reason: account?.statusReason ?? error?.args['reason'] as String?,
        since: account?.statusChangedAt ?? DateTime.tryParse(error?.args['since'] as String? ?? '')?.toLocal(),
      );
    }
  }

  /// True once after a sign-in restored a deactivated or deletion-pending
  /// account ([Account.welcomeBack]); later calls say false, so the
  /// "Welcome back" toast shows only once.
  bool takeWelcomeBack() {
    final me = account.value;
    if (me == null || !me.welcomeBack || _welcomeShownFor == me.uid) return false;
    _welcomeShownFor = me.uid;
    return true;
  }

  String? _welcomeShownFor;

  /// Hooks run when the person signs out or is signed out: wipe caches, the queue, etc.
  final List<Future<void> Function()> _onSignOut = [];
  void onSignOut(Future<void> Function() hook) => _onSignOut.add(hook);

  User? get firebaseUser => _auth.currentUser;

  /// The current ID token, for [ApiClient].
  Future<String?> idToken({bool forceRefresh = false}) async => _auth.currentUser?.getIdToken(forceRefresh);

  CoreStrings get _strings => CoreStrings.of(_language());

  // ── Creating an account ──

  /// Creates an email-and-password account for this app. The backend always
  /// answers "check your email" (so it never reveals which emails have an
  /// account); next, [verifyEmail] with the code sent.
  Future<void> signUp({required String email, required String password, required String fullName}) => api.post('/public/accounts', body: {
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
        'app': _config.app.header,
        'language': _language(),
      });

  /// Confirms the email with its code, then signs in.
  Future<SignInOutcome> verifyEmail({required String email, required String code, required String password}) async {
    await api.post('/public/accounts/verify-email', body: {'email': email.trim(), 'code': code.trim()});
    return signIn(email: email, password: password);
  }

  Future<void> resendCode(String email) => api.post('/public/accounts/resend-code', body: {'email': email.trim()});

  // ── Signing in ──

  Future<SignInOutcome> signIn({required String email, required String password}) =>
      _firebaseSignIn(() => _auth.signInWithEmailAndPassword(email: email.trim(), password: password));

  /// Google sign-in inside the app: on phones the system's own account
  /// picker (a sheet over the app, no browser), on the web a popup. Throws
  /// [GoogleSignInCancelled] when the person closes the picker.
  Future<SignInOutcome> signInWithGoogle() => _firebaseSignIn(() async {
        if (kIsWeb) return _auth.signInWithPopup(GoogleAuthProvider());
        final google = GoogleSignIn.instance;
        if (!_googleReady) {
          await google.initialize(serverClientId: SalguriConfig.googleWebClientId.isEmpty ? null : SalguriConfig.googleWebClientId);
          _googleReady = true;
        }
        final GoogleSignInAccount account;
        try {
          account = await google.authenticate();
        } on GoogleSignInException catch (e) {
          if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) {
            throw const GoogleSignInCancelled();
          }
          rethrow;
        }
        final idToken = account.authentication.idToken;
        if (idToken == null) throw StateError('Google gave no ID token');
        return _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      });

  bool _googleReady = false;

  /// Whether Apple sign-in can be offered: it needs the Apple developer
  /// account, and is switched on with SIGN_IN_WITH_APPLE=true once it is.
  static bool get appleAvailable => SalguriConfig.appleSignIn;

  Future<SignInOutcome> signInWithApple() => _firebaseSignIn(() {
        final provider = AppleAuthProvider()..addScope('email')..addScope('name');
        return kIsWeb ? _auth.signInWithPopup(provider) : _auth.signInWithProvider(provider);
      });

  /// The second step: the current code from the authenticator app.
  Future<SignInOutcome> completeMfa(MfaChallenge challenge, String code) => _firebaseSignIn(() async {
        final assertion = await TotpMultiFactorGenerator.getAssertionForSignIn(challenge._hint.uid, code.trim());
        return challenge._resolver.resolveSignIn(assertion);
      });

  /// At start-up: whoever Firebase remembers, checked with the backend.
  /// Null when nobody is signed in.
  Future<SignInOutcome?> restore() async {
    if (_auth.currentUser == null) return null;
    return _afterFirebaseSignIn();
  }

  Future<SignInOutcome> _firebaseSignIn(Future<UserCredential> Function() signIn) async {
    try {
      await signIn();
    } on FirebaseAuthMultiFactorException catch (e) {
      final totp = e.resolver.hints.where((h) => h.factorId == 'totp');
      if (totp.isEmpty) throw ApiError(status: 0, code: 'MFA_FACTOR_UNSUPPORTED', message: _strings.signInFailed);
      return NeedsMfaCode(MfaChallenge._(e.resolver, totp.first));
    } on FirebaseAuthException catch (e) {
      throw _fromFirebase(e);
    }
    return _afterFirebaseSignIn();
  }

  /// Firebase is happy; now the backend: register the account the first
  /// time (Google and Apple), and check what it still needs.
  Future<SignInOutcome> _afterFirebaseSignIn() async {
    final email = _auth.currentUser?.email ?? '';
    try {
      Account me;
      try {
        me = Account.fromJson(await api.get('/me') as Map<String, dynamic>);
      } on ApiError catch (e) {
        if (e.code != ApiErrorCodes.registrationRequired) rethrow;
        final registered = await api.post('/me/registration', body: {
          'app': _config.app.header,
          'full_name': _auth.currentUser?.displayName,
          'language': _language(),
        }) as Map<String, dynamic>;
        if (registered['token_refresh_required'] == true) await idToken(forceRefresh: true);
        me = Account.fromJson(registered['account'] as Map<String, dynamic>);
      }
      if (me.isBlocked) {
        await _auth.signOut();
        account.value = null;
        if (me.isSuspended) suspension.value = AccountSuspension(reason: me.statusReason, since: me.statusChangedAt);
        throw ApiError(
          status: 403,
          code: me.isDeleted ? 'ACCOUNT_DELETED' : ApiErrorCodes.accountSuspended,
          message: me.isDeleted ? _strings.accountDeleted : _strings.accountSuspended,
        );
      }
      signedOutEverywhere.value = false;
      signOutNotice.value = null;
      suspension.value = null;
      await _remember(me);
      account.value = me;
      return SignedIn(me);
    } on ApiError catch (e) {
      if (e.code == ApiErrorCodes.emailNotVerified) return NeedsEmailVerification(email);
      // Offline: carry on as the account last seen here; the screens work from what was saved.
      if (e.isOffline) {
        final stored = await _remembered();
        if (stored == null || stored.uid != _auth.currentUser?.uid) rethrow;
        account.value = stored;
        return SignedIn(stored);
      }
      await _auth.signOut();
      account.value = null;
      rethrow;
    }
  }

  // ── The authenticator app ──

  Future<TotpSetup> startTotpSetup() async {
    final user = _auth.currentUser ?? (throw StateError('Not signed in'));
    try {
      final secret = await TotpMultiFactorGenerator.generateSecret(await user.multiFactor.getSession());
      final url = await secret.generateQrCodeUrl(accountName: user.email, issuer: 'Salguri');
      return TotpSetup._(secret, url);
    } on FirebaseAuthException catch (e) {
      throw _fromFirebase(e);
    }
  }

  /// Turns the authenticator app on once its first code checks out. From
  /// the next sign-in, Firebase asks for its code.
  Future<void> finishTotpSetup(TotpSetup setup, String code) async {
    final user = _auth.currentUser ?? (throw StateError('Not signed in'));
    try {
      final assertion = await TotpMultiFactorGenerator.getAssertionForEnrollment(setup._secret, code.trim());
      await user.multiFactor.enroll(assertion, displayName: 'Authenticator app');
    } on FirebaseAuthException catch (e) {
      throw _fromFirebase(e);
    }
  }

  /// Whether the authenticator app is on for this account.
  Future<MfaStatus> mfaStatus() async => MfaStatus.fromJson(await api.get('/me/mfa') as Map<String, dynamic>);

  /// Turns the authenticator app off. Firebase may ask the person to sign
  /// in again first (AUTH_REQUIRES_RECENT_LOGIN).
  Future<void> turnOffTotp() async {
    final user = _auth.currentUser ?? (throw StateError('Not signed in'));
    try {
      for (final factor in await user.multiFactor.getEnrolledFactors()) {
        await user.multiFactor.unenroll(multiFactorInfo: factor);
      }
    } on FirebaseAuthException catch (e) {
      throw _fromFirebase(e);
    }
  }

  // ── Changing the password ──

  /// Changes the password of a signed-in email account, after checking the
  /// current one.
  Future<void> changePassword({required String current, required String next}) async {
    final user = _auth.currentUser ?? (throw StateError('Not signed in'));
    try {
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email ?? '', password: current));
      await user.updatePassword(next);
    } on FirebaseAuthException catch (e) {
      throw _fromFirebase(e);
    }
  }

  // ── Forgotten password ──

  Future<void> sendResetCode(String email) => api.post('/public/password-reset/send-code', body: {'email': email.trim()});

  /// Returns the token for [completeReset].
  Future<String> verifyResetCode(String email, String code) async {
    final json = await api.post('/public/password-reset/verify-code', body: {'email': email.trim(), 'code': code.trim()});
    return (json as Map<String, dynamic>)['reset_token'] as String;
  }

  Future<void> completeReset(String resetToken, String newPassword) =>
      api.post('/public/password-reset/complete', body: {'reset_token': resetToken, 'new_password': newPassword});

  // ── Signing out ──

  /// Signs out here: the backend stops sending this device notifications,
  /// and everything stored on it for the person is wiped.
  Future<void> signOut() async {
    if (_auth.currentUser != null) {
      try {
        await api.post('/me/devices/current/sign-out');
      } on ApiError {
        // Offline or already refused: signing out locally is what matters.
      }
    }
    await endSession();
  }

  /// Signs out on this device without asking the backend (it already
  /// refused the session).
  Future<void> endSession() async {
    for (final hook in _onSignOut) {
      await hook();
    }
    await _auth.signOut();
    if (_googleReady) {
      // So the next Google sign-in asks which account again.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await (await SharedPreferences.getInstance()).remove(_accountKey);
    _welcomeShownFor = null;
    account.value = null;
  }

  static const _accountKey = 'salguri.account';

  Future<void> _remember(Account me) async =>
      (await SharedPreferences.getInstance()).setString(_accountKey, jsonEncode(me.toJson()));

  Future<Account?> _remembered() async {
    final text = (await SharedPreferences.getInstance()).getString(_accountKey);
    return text == null ? null : Account.fromJson(jsonDecode(text) as Map<String, dynamic>);
  }

  /// Updates the signed-in account after the person changed it (`PATCH /me`).
  Future<void> accountChanged(Account me) async {
    await _remember(me);
    account.value = me;
  }

  /// Reads the account from the server again (its review status may have
  /// changed); offline, the copy on the device stays. Returns the account.
  Future<Account?> refreshAccount() async {
    if (_auth.currentUser == null) return account.value;
    try {
      final me = Account.fromJson(await api.get('/me') as Map<String, dynamic>);
      if (me.isBlocked) {
        await endSessionFor(account: me);
        return null;
      }
      await accountChanged(me);
      return me;
    } on ApiError catch (e) {
      if (!e.isOffline) rethrow;
      return account.value;
    }
  }

  ApiError _fromFirebase(FirebaseAuthException e) {
    final message = switch (e.code) {
      'wrong-password' || 'invalid-credential' || 'user-not-found' || 'invalid-email' => _strings.wrongPassword,
      // Firebase's Windows library reports a refused password as an unknown error.
      'unknown-error' when !kIsWeb && defaultTargetPlatform == TargetPlatform.windows => _strings.wrongPassword,
      'invalid-verification-code' || 'invalid-mfa-code' || 'missing-code' => _strings.mfaCodeWrong,
      'too-many-requests' => _strings.tooManyAttempts,
      'weak-password' || 'password-does-not-meet-requirements' => _strings.weakPassword,
      'network-request-failed' => _strings.offline,
      _ => _strings.signInFailed,
    };
    return ApiError(status: 0, code: 'AUTH_${e.code.toUpperCase().replaceAll('-', '_')}', message: message);
  }
}
