import 'package:flutter/material.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/l10n/app_localizations.dart';
import '../auth/login_screen.dart';

/// Deactivating or deleting the account, from the Profile tab. Both need
/// the connection (the server signs out every device at once); when they
/// go through, this device is signed out and the sign-in screen opens.
///
/// Deactivating keeps everything and signing in again reactivates it.
/// Deleting deactivates at once and erases the account after 90 days;
/// signing in again before then recovers it.
Future<void> confirmDeactivateAccount(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final yes = await showClosingDialog(
    context,
    title: l.tr('deactivateAccountTitle'),
    body: l.tr('deactivateAccountBody'),
    confirmLabel: l.tr('deactivateConfirm'),
    cancelLabel: l.tr('cancel'),
  );
  if (!yes || !context.mounted) return;
  await _close(context, Salguri.instance.deactivateAccount, l.tr('accountDeactivatedToast'));
}

Future<void> confirmDeleteAccount(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final yes = await showClosingDialog(
    context,
    title: l.tr('deleteAccountTitle'),
    body: l.tr('deleteAccountBody'),
    confirmLabel: l.tr('deleteAccountConfirm'),
    cancelLabel: l.tr('keepAccount'),
  );
  if (!yes || !context.mounted) return;
  await _close(context, Salguri.instance.requestAccountDeletion, l.tr('accountDeletionToast'));
}

Future<void> _close(BuildContext context, Future<void> Function() action, String done) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final overlay = navigator.overlay?.context ?? context;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  try {
    await action();
  } on ApiError catch (e) {
    navigator.pop();
    if (overlay.mounted) SalguriToast.error(overlay, e.message);
    return;
  }
  navigator.pop();
  navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  if (overlay.mounted) SalguriToast.success(overlay, done);
}
