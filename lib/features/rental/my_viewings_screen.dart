import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/utils/error_text.dart';
import '../../data/real_estate_repository.dart';
import '../inbox/chat_detail_screen.dart';

/// The customer's viewings (tours): what they asked for, whether the agent
/// confirmed it, and what to do next — message the agent, or cancel while
/// it is still ahead. Upcoming first; past ones kept for reference.
class MyViewingsScreen extends StatefulWidget {
  const MyViewingsScreen({super.key});

  @override
  State<MyViewingsScreen> createState() => _MyViewingsScreenState();
}

class _MyViewingsScreenState extends State<MyViewingsScreen> {
  List<Viewing>? _viewings;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = (await RealEstateRepository.instance.myViewings()).value;
      if (!mounted) return;
      setState(() {
        _viewings = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  static DateTime _at(Viewing v) {
    final parts = v.time.split(':');
    return DateTime(v.date.year, v.date.month, v.date.day, int.tryParse(parts.first) ?? 0,
        parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
  }

  bool _upcoming(Viewing v) => (v.status == 'requested' || v.status == 'confirmed') && _at(v).isAfter(DateTime.now());

  Future<void> _cancel(Viewing v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(dialog.tr('vwCancelTitle')),
        content: Text(dialog.tr('vwCancelBody', {'title': v.listingTitle})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.tr('vwKeep'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(dialog.tr('vwCancelAction')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await RealEstateRepository.instance.cancelViewing(v.id);
      if (!mounted) return;
      SalguriToast.success(context, context.tr('vwCancelled'));
      await _load();
    } catch (e) {
      if (mounted) SalguriToast.error(context, errorText(e));
    }
  }

  void _message(Viewing v) {
    if (v.businessId == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatDetailScreen(conversationId: null, name: v.listingTitle, pendingOtherUserId: v.businessId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final all = _viewings;
    final upcoming = all == null ? <Viewing>[] : (all.where(_upcoming).toList()..sort((a, b) => _at(a).compareTo(_at(b))));
    final past = all == null ? <Viewing>[] : (all.where((v) => !_upcoming(v)).toList()..sort((a, b) => _at(b).compareTo(_at(a))));
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('vwTitle')),
          bottom: TabBar(tabs: [
            Tab(text: context.tr('vwUpcoming', {'n': upcoming.length})),
            Tab(text: context.tr('vwPast')),
          ]),
        ),
        body: _error != null && all == null
            ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
            : all == null
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(children: [
                    _list(upcoming, upcomingTab: true),
                    _list(past, upcomingTab: false),
                  ]),
      ),
    );
  }

  Widget _list(List<Viewing> items, {required bool upcomingTab}) {
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: [
          SizedBox(height: 120.h),
          Icon(Icons.event_available_outlined, size: 44.r, color: AppColors.textMuted),
          SizedBox(height: 10.h),
          Center(child: Text(context.tr(upcomingTab ? 'vwNoneUpcoming' : 'vwNonePast'), style: TextStyle(color: AppColors.textMuted))),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: EdgeInsets.all(16.r),
        itemCount: items.length,
        separatorBuilder: (context, index) => SizedBox(height: 12.h),
        itemBuilder: (context, i) => _ViewingCard(
          viewing: items[i],
          at: _at(items[i]),
          canCancel: _upcoming(items[i]),
          onCancel: () => _cancel(items[i]),
          onMessage: items[i].businessId == null ? null : () => _message(items[i]),
        ),
      ),
    );
  }
}

class _ViewingCard extends StatelessWidget {
  const _ViewingCard({required this.viewing, required this.at, required this.canCancel, required this.onCancel, this.onMessage});

  final Viewing viewing;
  final DateTime at;
  final bool canCancel;
  final VoidCallback onCancel;
  final VoidCallback? onMessage;

  @override
  Widget build(BuildContext context) {
    final (label, color, hint) = switch (viewing.status) {
      'confirmed' => (context.tr('vwStatusConfirmed'), const Color(0xFF0F9F6E), context.tr('vwHintConfirmed')),
      'requested' => (context.tr('vwStatusRequested'), const Color(0xFFB45309), context.tr('vwHintRequested')),
      'declined' => (context.tr('vwStatusDeclined'), AppColors.error, context.tr('vwHintDeclined')),
      'completed' => (context.tr('vwStatusCompleted'), const Color(0xFF2563EB), null),
      'no_show' => (context.tr('vwStatusNoShow'), AppColors.textMuted, null),
      _ => (context.tr('vwStatusCancelled'), AppColors.textMuted, null),
    };
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFEDF0F6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 50.r,
                padding: EdgeInsets.symmetric(vertical: 6.h),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12.r)),
                child: Column(
                  children: [
                    Text(DateFormat.MMM().format(at).toUpperCase(),
                        style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w700, color: color)),
                    Text('${at.day}', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w800, color: color)),
                  ],
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(viewing.listingTitle,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700)),
                    SizedBox(height: 2.h),
                    Text(
                      '${DateFormat.EEEE().format(at)} · ${DateFormat.Hm().format(at)} · ${context.tr('vwPeople', {'n': viewing.people})}',
                      style: TextStyle(fontSize: 12.5.sp, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text(label, style: TextStyle(fontSize: 11.5.sp, fontWeight: FontWeight.w700, color: color)),
              ),
            ],
          ),
          if (hint != null) ...[
            SizedBox(height: 10.h),
            Text(hint, style: TextStyle(fontSize: 12.5.sp, color: AppColors.textMuted)),
          ],
          if ((viewing.businessNote ?? '').isNotEmpty) ...[
            SizedBox(height: 8.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(10.r),
              decoration: BoxDecoration(color: const Color(0xFFF5F7FB), borderRadius: BorderRadius.circular(10.r)),
              child: Text('“${viewing.businessNote}”', style: TextStyle(fontSize: 13.sp, fontStyle: FontStyle.italic)),
            ),
          ],
          if (onMessage != null || canCancel) ...[
            SizedBox(height: 10.h),
            Row(
              children: [
                if (onMessage != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onMessage,
                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                      label: Text(context.tr('vwMessageAgent')),
                    ),
                  ),
                if (onMessage != null && canCancel) SizedBox(width: 8.w),
                if (canCancel)
                  TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(foregroundColor: AppColors.error),
                    child: Text(context.tr('vwCancelAction')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
