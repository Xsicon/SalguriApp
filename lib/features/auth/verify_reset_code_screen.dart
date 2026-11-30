import 'package:flutter/material.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/l10n/app_localizations.dart';
import 'code_entry_view.dart';
import 'reset_password_screen.dart';

/// Step 2 of "Forgot Password" — just the 6-digit code, nothing else. Setting
/// the new password is its own separate screen (ResetPasswordScreen), reached
/// only after this one confirms the code is correct.
class VerifyResetCodeScreen extends StatelessWidget {
  final String email;

  const VerifyResetCodeScreen({super.key, required this.email});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final auth = Salguri.instance.auth;
    return CodeEntryView(
      title: l.tr('enterVerificationCode'),
      subtitle: l.tr('resetCodeSentTo', {'email': email}),
      icon: Icons.mark_email_read_outlined,
      buttonLabel: l.tr('verifyCode'),
      onSubmit: (code) async {
        final resetToken = await auth.verifyResetCode(email, code);
        if (!context.mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ResetPasswordScreen(email: email, resetToken: resetToken)),
        );
      },
      onResend: () => auth.sendResetCode(email),
    );
  }
}
