import 'package:flutter/material.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/l10n/app_localizations.dart';
import '../dashboard/dashboard_screen.dart';
import 'code_entry_view.dart';

/// Takes the person on from wherever signing in got to: into the app, to
/// the authenticator-app code, or to the email confirmation code.
/// [password] is needed to sign in again after confirming the email.
Future<void> continueSignIn(BuildContext context, SignInOutcome outcome, {String? password}) async {
  final navigator = Navigator.of(context);
  switch (outcome) {
    case SignedIn():
      navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const DashboardScreen()), (_) => false);
    case NeedsMfaCode(:final challenge):
      navigator.push(MaterialPageRoute(builder: (_) => MfaCodeScreen(challenge: challenge)));
    case NeedsEmailVerification(:final email):
      navigator.push(MaterialPageRoute(builder: (_) => VerifyEmailScreen(email: email, password: password ?? '')));
  }
}

/// After signing up (or signing in unconfirmed): the code emailed to them.
class VerifyEmailScreen extends StatelessWidget {
  const VerifyEmailScreen({super.key, required this.email, required this.password});

  final String email;
  final String password;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final auth = Salguri.instance.auth;
    return CodeEntryView(
      title: l.tr('confirmEmailTitle'),
      subtitle: l.tr('codeSentTo', {'email': email}),
      icon: Icons.mark_email_read_outlined,
      buttonLabel: l.tr('confirm'),
      onSubmit: (code) async {
        final outcome = await auth.verifyEmail(email: email, code: code, password: password);
        if (context.mounted) await continueSignIn(context, outcome, password: password);
      },
      onResend: () => auth.resendCode(email),
    );
  }
}

/// The second sign-in step, for those who turned on the authenticator app.
class MfaCodeScreen extends StatelessWidget {
  const MfaCodeScreen({super.key, required this.challenge});

  final MfaChallenge challenge;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CodeEntryView(
      title: l.tr('authenticatorTitle'),
      subtitle: l.tr('authenticatorSubtitle'),
      icon: Icons.verified_user_outlined,
      buttonLabel: l.tr('signIn'),
      onSubmit: (code) async {
        final outcome = await Salguri.instance.auth.completeMfa(challenge, code);
        if (context.mounted) await continueSignIn(context, outcome);
      },
    );
  }
}
