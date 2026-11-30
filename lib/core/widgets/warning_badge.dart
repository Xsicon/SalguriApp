import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../l10n/app_localizations.dart';

/// The shared warning badge in this app's words: "Warning" and, on hover
/// or long press, until when. Nothing when there's no active warning.
class AppWarningBadge extends StatelessWidget {
  const AppWarningBadge({super.key, required this.warning, this.compact = false});

  final AccountWarning? warning;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final w = warning;
    if (w == null || !w.isActive) return const SizedBox.shrink();
    return WarningBadge(
      warning: w,
      compact: compact,
      label: context.tr('warningLabel'),
      tooltip: context.tr('warningUntil', {'date': DateFormat.yMMMd().format(w.endsAt)}),
    );
  }
}

/// [name] followed by the warning badge, wrapping on narrow rows.
class NameWithWarning extends StatelessWidget {
  const NameWithWarning({super.key, required this.name, required this.warning, this.style, this.compact = false});

  final Widget name;
  final AccountWarning? warning;
  final TextStyle? style;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final w = warning;
    if (w == null || !w.isActive) return name;
    return Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [name, AppWarningBadge(warning: w, compact: compact)],
    );
  }
}
