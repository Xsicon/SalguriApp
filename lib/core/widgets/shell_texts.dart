import 'package:flutter/widgets.dart';
import 'package:salguri_core/salguri_core.dart';

import '../l10n/app_localizations.dart';

/// The shared exit and sign-out confirmations (salguri_core), in this app's words.
ShellTexts shellTexts(BuildContext context) {
  String tr(String key) => AppLocalizations.of(context).tr(key);
  return ShellTexts(
    exitTitle: tr('shellExitTitle'),
    exitBody: tr('shellExitBody'),
    exit: tr('shellExit'),
    signOutTitle: tr('shellSignOutTitle'),
    signOutBody: tr('shellSignOutBody'),
    signOutPending: tr('shellSignOutPending'),
    signOut: tr('shellSignOut'),
    cancel: tr('shellCancel'),
  );
}
