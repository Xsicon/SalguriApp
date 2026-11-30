
import '../offers/my_offers_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../invoices/invoice_detail_screen.dart';
import '../invoices/my_invoices_screen.dart';
import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/notification.dart';
import '../../services/notification_center.dart';
import '../inbox/inbox_screen.dart';
import '../rental/my_applications_screen.dart';
import '../rental/my_viewings_screen.dart';
import '../rental/my_leases_screen.dart';
import '../services/my_service_requests_screen.dart';
import '../support/support_entry.dart';
import '../profile/my_payments_screen.dart';
import '../profile/my_warnings_screen.dart';

/// The notifications list. A tap opens one in a sheet with its full text
/// (and marks it read), from where its screen can be opened. A long press,
/// or Select / Mark as read / Delete in the ⋮ menu, starts choosing several:
/// a tick shows on each, and a bar at the bottom offers Unselect all, Mark
/// as read and Delete. Each row also has a mark-as-read button, and swiping
/// a row to the right deletes it.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _center = NotificationCenter.instance;

  /// Chosen rows while selecting; null when not selecting.
  Set<String>? _selected;

  bool get _selecting => _selected != null;

  @override
  void initState() {
    super.initState();
    _center.refresh();
  }

  /// Started by long-pressing a row: unticking the last row ends choosing.
  bool _startedByLongPress = false;

  void _startSelecting([String? first]) => setState(() {
        _startedByLongPress = first != null;
        _selected = {if (first != null) first};
      });

  void _stopSelecting() => setState(() => _selected = null);

  void _toggle(String id) => setState(() {
        final s = _selected!;
        s.contains(id) ? s.remove(id) : s.add(id);
        if (s.isEmpty && _startedByLongPress) _selected = null;
      });

  Future<void> _markSelectedRead() async {
    final chosen = _selected ?? {};
    if (chosen.isEmpty) return;
    await _center.markManyRead(chosen);
    _stopSelecting();
  }

  Future<void> _deleteSelected() async {
    final chosen = _selected ?? {};
    if (chosen.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('notifDeleteTitle', {'count': chosen.length})),
        content: Text(ctx.tr('notifDeleteBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _center.delete(chosen);
    _stopSelecting();
    if (mounted) SalguriToast.success(context, context.tr('notifDeleted', {'count': chosen.length}));
  }

  Future<void> _deleteOne(AppNotification n) async {
    await _center.delete([n.id]);
    if (mounted) SalguriToast.info(context, context.tr('notifDeleted', {'count': 1}));
  }

  /// The notification's own screen, when it has one.
  VoidCallback? _destination(AppNotification n) => switch (n.type) {
        AppNotificationType.message => () => _push(const InboxScreen()),
        AppNotificationType.application => () => _push(const MyApplicationsScreen()),
        AppNotificationType.deposit when n.key.startsWith('invoice_') =>
          n.targetId == null ? () => _push(const MyInvoicesScreen()) : () => _push(InvoiceDetailScreen(invoiceId: n.targetId!)),
        AppNotificationType.deposit when n.key.startsWith('receipt_') => () => _push(const MyPaymentsScreen()),
        AppNotificationType.lease || AppNotificationType.deposit => () => _push(const MyLeasesScreen()),
        AppNotificationType.service => () => _push(const MyServiceRequestsScreen()),
        AppNotificationType.support => n.targetId == null ? null : () => openSupportChat(context, n.targetId!),
        AppNotificationType.moderation => () => _push(const MyWarningsScreen()),
        AppNotificationType.offer || AppNotificationType.deal => () => _push(const MyOffersScreen()),
        AppNotificationType.viewing => () => _push(const MyViewingsScreen()),
        AppNotificationType.system => null,
      };

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  /// Opens it in a sheet with its full text; seeing it there marks it read.
  Future<void> _open(AppNotification n) async {
    _center.markRead(n.id);
    final go = _destination(n);
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _NotificationSheet(notification: n, canOpen: go != null),
    );
    if (choice == 'open') go?.call();
    if (choice == 'delete') await _deleteOne(n);
  }

  void _selectionMenu(String action) {
    switch (action) {
      case 'read':
        _markSelectedRead();
      case 'delete':
        _deleteSelected();
      default:
        setState(() => _selected?.clear());
    }
  }

  void _menu(String action) {
    switch (action) {
      case 'all_read':
        _center.markAllRead();
      default:
        // Mark as read, Select and Delete all work on chosen rows: start choosing.
        _startSelecting();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stopSelecting();
      },
      child: AnimatedBuilder(
        animation: _center,
        builder: (context, _) {
          final items = _center.items;
          final selected = _selected;
          return Scaffold(
            appBar: selected == null
                ? AppBar(
                    title: Text(context.tr('notifications')),
                    actions: [
                      PopupMenuButton<String>(
                        key: const Key('notifications-menu'),
                        icon: const Icon(Icons.more_vert),
                        onSelected: _menu,
                        itemBuilder: (ctx) => [
                          PopupMenuItem(value: 'read', child: _MenuRow(Icons.done_all_rounded, ctx.tr('notifMarkRead'))),
                          PopupMenuItem(value: 'select', child: _MenuRow(Icons.checklist_rounded, ctx.tr('notifSelect'))),
                          PopupMenuItem(value: 'delete', child: _MenuRow(Icons.delete_outline, ctx.tr('delete'))),
                          if (_center.hasUnread)
                            PopupMenuItem(value: 'all_read', child: _MenuRow(Icons.mark_email_read_outlined, ctx.tr('markAllRead'))),
                        ],
                      ),
                    ],
                  )
                : AppBar(
                    leading: IconButton(icon: const Icon(Icons.close), onPressed: _stopSelecting),
                    title: Text(selected.isEmpty
                        ? context.tr('notifSelectTitle')
                        : context.tr('notifSelectedCount', {'count': selected.length})),
                    actions: [
                      TextButton(
                        onPressed: selected.length == items.length
                            ? null
                            : () => setState(() => _selected = {for (final n in items) n.id}),
                        child: Text(context.tr('notifSelectAll')),
                      ),
                      // What to do with the chosen ones; nothing to do until one is chosen.
                      PopupMenuButton<String>(
                        key: const Key('selection-menu'),
                        icon: const Icon(Icons.more_vert),
                        enabled: selected.isNotEmpty,
                        onSelected: _selectionMenu,
                        itemBuilder: (ctx) => [
                          PopupMenuItem(value: 'read', child: _MenuRow(Icons.done_all_rounded, ctx.tr('notifMarkRead'))),
                          PopupMenuItem(
                            value: 'delete',
                            child: _MenuRow(Icons.delete_outline, ctx.tr('delete'), color: AppColors.error),
                          ),
                          PopupMenuItem(value: 'none', child: _MenuRow(Icons.deselect_rounded, ctx.tr('notifUnselectAll'))),
                        ],
                      ),
                    ],
                  ),
            body: SafeArea(
              bottom: false,
              child: items.isEmpty
                  ? _Empty(cs: cs)
                  : RefreshIndicator(
                      onRefresh: _center.refresh,
                      child: ListView.separated(
                        padding: EdgeInsets.only(top: 4.h, bottom: 16.h),
                        itemCount: items.length,
                        separatorBuilder: (context, index) => Divider(height: 1, color: cs.outlineVariant),
                        itemBuilder: (context, i) {
                          final n = items[i];
                          final tile = _NotificationTile(
                            notification: n,
                            selecting: selected != null,
                            selected: selected?.contains(n.id) ?? false,
                            onTap: () => selected != null ? _toggle(n.id) : _open(n),
                            onLongPress: () => selected != null ? _toggle(n.id) : _startSelecting(n.id),
                            onMarkRead: () => _center.markRead(n.id),
                          );
                          if (selected != null) return tile;
                          return Dismissible(
                            key: ValueKey('n-${n.id}'),
                            direction: DismissDirection.startToEnd,
                            background: Container(
                              color: AppColors.error,
                              alignment: Alignment.centerLeft,
                              padding: EdgeInsets.only(left: 24.w),
                              child: Row(children: [
                                const Icon(Icons.delete_outline, color: Colors.white),
                                SizedBox(width: 8.w),
                                Text(context.tr('delete'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                              ]),
                            ),
                            onDismissed: (_) => _deleteOne(n),
                            child: tile,
                          );
                        },
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label, {this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label, style: color == null ? null : TextStyle(color: color)),
      ]);
}

class _Empty extends StatelessWidget {
  const _Empty({required this.cs});

  final ColorScheme cs;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: EdgeInsets.all(24.r),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.notifications_none, size: 44.r, color: cs.outline),
              SizedBox(height: 12.h),
              Text(context.tr('allCaughtUp'), style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
            ],
          ),
        ),
      );
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onMarkRead,
  });

  final AppNotification notification;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMarkRead;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final n = notification;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        color: selected
            ? AppColors.primary.withValues(alpha: 0.12)
            : n.read || selecting
                ? Colors.transparent
                : AppColors.primary.withValues(alpha: 0.05),
        padding: EdgeInsets.fromLTRB(selecting ? 8.w : 16.w, 12.h, 8.w, 12.h),
        child: Row(
          children: [
            if (selecting)
              Padding(
                padding: EdgeInsets.only(right: 4.w),
                child: Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: selected ? AppColors.primary : cs.outline, size: 24.r),
              ),
            Container(
              width: 40.r,
              height: 40.r,
              decoration: BoxDecoration(color: n.color.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(n.icon, size: 20.r, color: n.color),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          n.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.sp, fontWeight: n.read ? FontWeight.w600 : FontWeight.w800, color: cs.onSurface),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Text(n.relativeTime(DateTime.now(), nowLabel: context.tr('timeNow')),
                          style: TextStyle(fontSize: 11.sp, color: cs.outline, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  SizedBox(height: 3.h),
                  // A preview only: the whole text opens in the sheet.
                  Text(n.body, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5.sp, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            if (selecting && !n.read)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 10.w),
                child: Container(
                  width: 8.r,
                  height: 8.r,
                  decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                ),
              ),
            if (!selecting)
              SizedBox(
                width: 40.r,
                child: n.read
                    ? null
                    : IconButton(
                        key: Key('mark-read-${n.id}'),
                        tooltip: context.tr('notifMarkRead'),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.mark_email_read_outlined, size: 20.r, color: AppColors.primary),
                        onPressed: onMarkRead,
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One notification in full: what it's about, when, and its whole text.
class _NotificationSheet extends StatelessWidget {
  const _NotificationSheet({required this.notification, required this.canOpen});

  final AppNotification notification;
  final bool canOpen;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final n = notification;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 16.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44.r,
                  height: 44.r,
                  decoration: BoxDecoration(color: n.color.withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: Icon(n.icon, color: n.color, size: 22.r),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Text(DateFormat.yMMMd().add_jm().format(n.time), style: TextStyle(fontSize: 12.sp, color: cs.outline)),
                ),
                IconButton(
                  key: const Key('notification-delete'),
                  tooltip: context.tr('delete'),
                  onPressed: () => Navigator.pop(context, 'delete'),
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                ),
                IconButton(
                  key: const Key('notification-close'),
                  tooltip: context.tr('close'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            SizedBox(height: 14.h),
            Text(n.title, style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w800, color: cs.onSurface)),
            SizedBox(height: 8.h),
            Flexible(
              child: SingleChildScrollView(
                child: Text(n.body, style: TextStyle(fontSize: 14.sp, height: 1.5, color: cs.onSurfaceVariant)),
              ),
            ),
            if (canOpen) ...[
              SizedBox(height: 18.h),
              Padding(
                padding: EdgeInsets.zero,
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('notification-open'),
                    onPressed: () => Navigator.pop(context, 'open'),
                    child: Text(context.tr('notifOpen')),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
