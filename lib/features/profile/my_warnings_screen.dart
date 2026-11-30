import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/utils/error_text.dart';
import '../support/support_entry.dart';

/// The warnings the Salguri team gave this person: level, reason, dates and
/// whether each still runs. Offline it shows the copy last seen.
class MyWarningsScreen extends StatefulWidget {
  const MyWarningsScreen({super.key});

  @override
  State<MyWarningsScreen> createState() => _MyWarningsScreenState();
}

class _MyWarningsScreenState extends State<MyWarningsScreen> {
  late Future<List<WarningItem>> _warnings = Salguri.instance.myWarnings();

  Future<void> _refresh() async {
    final next = Salguri.instance.myWarnings();
    setState(() => _warnings = next);
    await next.catchError((_) => <WarningItem>[]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('myWarnings'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: FutureBuilder<List<WarningItem>>(
              future: _warnings,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return ListView(padding: EdgeInsets.all(24.r), children: [
                    Text(errorText(snapshot.error!), textAlign: TextAlign.center),
                    SizedBox(height: 12.h),
                    Center(child: TextButton(onPressed: _refresh, child: Text(context.tr('retry')))),
                  ]);
                }
                final warnings = snapshot.data ?? const [];
                return ListView(
                  padding: EdgeInsets.all(16.r),
                  children: [
                    if (warnings.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 40.h),
                        child: Column(children: [
                          Icon(Icons.verified_user_outlined, size: 48.r, color: AppColors.success),
                          SizedBox(height: 10.h),
                          Text(context.tr('myWarningsEmpty'), textAlign: TextAlign.center),
                        ]),
                      ),
                    for (final w in warnings) _WarningCard(warning: w),
                    SizedBox(height: 8.h),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => openSupportCenter(context),
                        icon: const Icon(Icons.support_agent_outlined),
                        label: Text(context.tr('warningMistake'), textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({required this.warning});

  final WarningItem warning;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = warning.isActive ? warningColor(warning.level) : AppColors.textMuted;
    final day = DateFormat.yMMMd();
    final status = warning.isActive ? 'active' : (warning.status == 'revoked' ? 'revoked' : 'expired');
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.warning_amber_rounded, color: color, size: 20.r),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              context.tr('warningLevel', {'level': warning.level}),
              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700, color: color),
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
            child: Text(
              context.tr('warningStatus_$status'),
              style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ]),
        SizedBox(height: 8.h),
        Text(warning.reason, style: TextStyle(fontSize: 14.sp, height: 1.4)),
        SizedBox(height: 6.h),
        Text(
          context.tr('warningCategory_${warning.category}'),
          style: TextStyle(fontSize: 12.sp, color: cs.outline),
        ),
        SizedBox(height: 4.h),
        Text(
          context.tr('warningDates', {'start': day.format(warning.startsAt), 'end': day.format(warning.endsAt)}),
          style: TextStyle(fontSize: 12.sp, color: cs.outline),
        ),
        if (warning.status == 'revoked' && (warning.revokeReason ?? '').isNotEmpty) ...[
          SizedBox(height: 4.h),
          Text(warning.revokeReason!, style: TextStyle(fontSize: 12.sp, color: cs.outline)),
        ],
      ]),
    );
  }
}
