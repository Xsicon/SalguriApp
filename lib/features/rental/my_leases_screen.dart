import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri/core/l10n/app_localizations.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/models/document_template.dart';
import '../../core/utils/error_text.dart';
import '../../data/payments_repository.dart';
import '../../data/real_estate_repository.dart';
import 'document_signing_screen.dart';
import '../../data/chat_repository.dart';
import '../inbox/chat_detail_screen.dart';
import '../../core/models/rental.dart';
import 'pay_rent_screen.dart';

String _money(num v) => '\$${NumberFormat.decimalPattern().format(v)}';
String _day(DateTime? d) => d == null ? '—' : DateFormat.yMMMd().format(d);

/// The status pill for [lease]: a withdrawn lease (status archived) shows as withdrawn.
(String, Color) leaseStyleFor(BuildContext context, MyLeaseSummary lease) => lease.withdrawn
    ? (context.tr('leaseWithdrawn'), AppColors.textMuted)
    : leaseStatusStyle(context, lease.status);

(String, Color) leaseStatusStyle(BuildContext context, String status) => switch (status) {
      'archived' => (context.tr('leaseArchived'), AppColors.textMuted),
      'signed' => (context.tr('leaseSigned'), AppColors.success),
      'ended' => (context.tr('leaseEnded'), AppColors.textMuted),
      'terminated' => (context.tr('leaseTerminated'), AppColors.error),
      _ => (context.tr('leasePendingSignature'), AppColors.warning),
    };

/// The tenant's leases, from every business they rent from (as the main or
/// a joint tenant). Works offline from the last copy.
class MyLeasesScreen extends StatefulWidget {
  const MyLeasesScreen({super.key});

  @override
  State<MyLeasesScreen> createState() => _MyLeasesScreenState();
}

class _MyLeasesScreenState extends State<MyLeasesScreen> {
  List<MyLeaseSummary>? _leases;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final leases = await RealEstateRepository.instance.myLeases();
      if (!mounted) return;
      setState(() {
        _leases = leases.value;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    }
  }

  Future<void> _open(MyLeaseSummary lease) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MyLeaseScreen(lease: lease)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('leasesTitle'))),
      body: SafeArea(
        child: Builder(builder: (context) {
          final leases = _leases;
          if (leases == null && _error == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_error != null) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.r),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            );
          }
          if (leases!.isEmpty) {
            return Center(child: Text(context.tr('noLeasesYet')));
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 32.h),
              itemCount: leases.length,
              separatorBuilder: (_, _) => SizedBox(height: 10.h),
              itemBuilder: (_, i) => _LeaseCard(lease: leases[i], onTap: () => _open(leases[i])),
            ),
          );
        }),
      ),
    );
  }
}

class _LeaseCard extends StatelessWidget {
  final MyLeaseSummary lease;
  final VoidCallback onTap;
  const _LeaseCard({required this.lease, required this.onTap});

  /// What's waiting on the tenant, if anything.
  String? _attention(BuildContext context) {
    if (lease.withdrawn) return null;
    if (lease.actionRequired) return leaseHoldText(context, lease);
    if (lease.status == 'pending_signature') return context.tr('leaseToSign');
    if (lease.renewal?.status == 'offered') return context.tr('renewalOfferedToYou');
    if (lease.earlyEnd case final e? when e.status == 'requested' && e.requestedBy == 'business') {
      return context.tr('businessAsksToEndEarly');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, color) = leaseStyleFor(context, lease);
    final attention = _attention(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.r),
      child: Container(
        padding: EdgeInsets.all(16.r),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lease.unitLabel.isEmpty ? lease.propertyTitle : '${lease.propertyTitle} — ${lease.unitLabel}',
                        style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700, color: cs.onSurface),
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        '${_money(lease.monthlyRent)}${context.tr('perMonth')} · ${_day(lease.startDate)} – '
                        '${lease.endDate == null ? context.tr('noEndDate') : _day(lease.endDate)}',
                        style: TextStyle(fontSize: 12.sp, color: cs.outline),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6.r)),
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ],
            ),
            if (attention != null) ...[
              SizedBox(height: 10.h),
              Text(attention, style: TextStyle(fontSize: 12.5.sp, fontWeight: FontWeight.w700, color: AppColors.warning)),
            ],
          ],
        ),
      ),
    );
  }
}

/// One lease for the tenant: its terms, signing, the business's renewal
/// offer or early-end request, asking to end early, and the deposit.
class MyLeaseScreen extends StatefulWidget {
  final MyLeaseSummary lease;
  const MyLeaseScreen({super.key, required this.lease});

  @override
  State<MyLeaseScreen> createState() => _MyLeaseScreenState();
}

class _MyLeaseScreenState extends State<MyLeaseScreen> {
  late MyLeaseSummary _lease = widget.lease;
  bool _busy = false;

  /// A deposit payment recorded and waiting to be confirmed (or not sent yet).
  bool _depositRecorded = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// Opens (or creates) the group for this lease: the tenants, the
  /// manager and anyone they bring in. Needs a connection the first time.
  Future<void> _openGroup() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final group = await ChatRepository.instance.startGroup(contextType: 'lease', contextId: _lease.id);
      if (!mounted) return;
      await navigator.push(MaterialPageRoute(
        builder: (_) => ChatDetailScreen(
          conversationId: group.id,
          name: group.participants.length > 1 ? group.participants[1].displayName : '',
          group: true,
        ),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<void> _refresh() async {
    try {
      final fresh = await RealEstateRepository.instance.lease(_lease.id);
      if (mounted) setState(() => _lease = fresh);
      final receipts = await PaymentsRepository.instance.receipts(leaseId: _lease.id);
      if (mounted) {
        setState(() => _depositRecorded = receipts.any((r) => r.kind == 'deposit' && r.status == 'submitted'));
      }
    } catch (_) {
      // Offline: keep what the list had.
    }
  }

  Future<void> _run(Future<MyLeaseSummary> Function() action, String done) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final message = context.tr(done);
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() => _lease = updated);
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sign() async {
    final account = Salguri.instance.account;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DocumentSigningScreen(
        linkPath: RealEstateRepository.leaseDocumentPath(_lease.id),
        signPath: RealEstateRepository.leaseSignaturePath(_lease.id),
        signerRole: _lease.signerRoleFor(account?.uid ?? ''),
        signerDisplayName: account?.fullName ?? account?.email ?? '',
      ),
    ));
    await _refresh();
  }

  Future<void> _openDocument() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final document = await RealEstateRepository.instance.document(RealEstateRepository.leaseDocumentPath(_lease.id));
      await launchUrl(Uri.parse(document.url), mode: LaunchMode.externalApplication);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  Future<String?> _askNote(String title) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: InputDecoration(hintText: ctx.tr('noteForBusinessOptional'), border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(controller.text.trim()), child: Text(ctx.tr('confirm'))),
        ],
      ),
    );
  }

  Future<void> _answerRenewal(bool accept) async {
    final note = await _askNote(context.tr(accept ? 'acceptRenewalTitle' : 'declineRenewalTitle'));
    if (note == null) return;
    await _run(() => RealEstateRepository.instance.answerRenewal(_lease.id, accept: accept, note: note),
        accept ? 'renewalAcceptedDone' : 'renewalDeclinedDone');
  }

  Future<void> _answerEarlyEnd(bool accept) async {
    final note = await _askNote(context.tr(accept ? 'acceptEarlyEndTitle' : 'declineEarlyEndTitle'));
    if (note == null) return;
    await _run(() => RealEstateRepository.instance.answerEarlyEnd(_lease.id, accept: accept, note: note),
        accept ? 'earlyEndAccepted' : 'earlyEndDeclined');
  }

  Future<void> _askToEndEarly() async {
    final request = await showDialog<(DateTime, String)>(context: context, builder: (_) => const _EarlyEndDialog());
    if (request == null) return;
    await _run(() => RealEstateRepository.instance.requestEarlyEnd(_lease.id, reason: request.$2, endDate: request.$1),
        'earlyEndRequestSent');
  }

  Future<void> _requestChange() async {
    final request = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ChangeRequestSheet(),
    );
    if (request == null) return;
    await _run(() => RealEstateRepository.instance.requestChange(_lease.id, kind: request.$1, message: request.$2),
        'leaseChangeRequestSent');
  }

  Future<void> _deposit() async {
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PayRentScreen(rental: Rental.fromLease(_lease, null), kind: 'deposit')),
    );
    if (submitted == true) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, color) = leaseStyleFor(context, _lease);
    final renewal = _lease.renewal;
    final earlyEnd = _lease.earlyEnd;
    final earlyEndOpen = earlyEnd?.status == 'requested';
    final signed = _lease.status == 'signed';

    Widget row(String name, String value) => Padding(
          padding: EdgeInsets.only(bottom: 8.h),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 120.w, child: Text(name, style: TextStyle(fontSize: 13.sp, color: cs.outline))),
              Expanded(child: Text(value, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600))),
            ],
          ),
        );

    Widget card(String title, List<Widget> children) => Container(
          width: double.infinity,
          margin: EdgeInsets.only(bottom: 14.h),
          padding: EdgeInsets.all(16.r),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title.toUpperCase(),
                  style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: cs.outline)),
              SizedBox(height: 12.h),
              ...children,
            ],
          ),
        );

    Widget answerButtons(VoidCallback onDecline, VoidCallback onAccept) => Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : onDecline,
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                child: Text(context.tr('decline')),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: ElevatedButton(
                onPressed: _busy ? null : onAccept,
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
                child: Text(context.tr('accept')),
              ),
            ),
          ],
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('leaseTitle')),
        actions: [
          IconButton(
            tooltip: context.tr('leaseGroupChat'),
            icon: const Icon(Icons.forum_outlined),
            onPressed: _openGroup,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 32.h),
            children: [
              Text(
                _lease.unitLabel.isEmpty ? _lease.propertyTitle : '${_lease.propertyTitle} — ${_lease.unitLabel}',
                style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.w800),
              ),
              if (_lease.propertyAddress.isNotEmpty) ...[
                SizedBox(height: 4.h),
                Text(_lease.propertyAddress, style: TextStyle(fontSize: 13.sp, color: cs.outline)),
              ],
              SizedBox(height: 8.h),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6.r)),
                  child: Text(label, style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
              if ((_lease.statusReason ?? '').isNotEmpty && !_lease.withdrawn) ...[
                SizedBox(height: 6.h),
                Text(_lease.statusReason!, style: TextStyle(fontSize: 12.sp, color: cs.outline)),
              ],
              SizedBox(height: 16.h),
              card(context.tr('leaseDetails'), [
                row(context.tr('monthlyRent'), _money(_lease.monthlyRent)),
                if (_lease.depositAmount != null)
                  row(context.tr('securityDeposit'),
                      '${_money(_lease.depositAmount!)} · ${context.tr('deposit_${_lease.depositStatus}')}'),
                row(context.tr('leaseStart'), _day(_lease.startDate)),
                row(context.tr('leaseEnd'), _lease.endDate == null ? context.tr('noEndDate') : _day(_lease.endDate)),
                row(context.tr('tenants'), [_lease.tenantName, ..._lease.coTenantNames].join(', ')),
              ]),
              if (renewal != null)
                card(context.tr('renewal'), [
                  row(context.tr('status'), context.tr('renewal_${renewal.status}')),
                  row(context.tr('newEnd'), _day(renewal.endDate)),
                  row(context.tr('monthlyRent'), _money(renewal.monthlyRent)),
                  if ((renewal.note ?? '').isNotEmpty) row(context.tr('businessNote'), renewal.note!),
                  if (renewal.status == 'offered') answerButtons(() => _answerRenewal(false), () => _answerRenewal(true)),
                  if (renewal.status == 'accepted')
                    Text(context.tr('renewalAcceptedTenantHint'), style: TextStyle(fontSize: 12.sp, color: cs.outline)),
                ]),
              if (earlyEnd != null)
                card(context.tr('earlyEnd'), [
                  row(context.tr('askedBy'), context.tr(earlyEnd.requestedBy == 'tenant' ? 'you' : 'theBusiness')),
                  row(context.tr('status'), context.tr('termination_${earlyEnd.status}')),
                  row(context.tr('endOn'), _day(earlyEnd.endDate)),
                  row(context.tr('reason'), earlyEnd.reason),
                  if ((earlyEnd.responseNote ?? '').isNotEmpty) row(context.tr('answer'), earlyEnd.responseNote!),
                  if (earlyEndOpen && earlyEnd.requestedBy == 'business')
                    answerButtons(() => _answerEarlyEnd(false), () => _answerEarlyEnd(true)),
                ]),
              if (_lease.changeRequest case final change?)
                card(context.tr('leaseChangeRequest'), [
                  row(context.tr('status'), context.tr('leaseChangeStatus_${change.status}')),
                  row(context.tr('leaseChangeAbout'), context.tr('leaseChangeKind_${change.kind}')),
                  row(context.tr('message'), change.message),
                  if ((change.responseNote ?? '').isNotEmpty) row(context.tr('answer'), change.responseNote!),
                ]),
              SizedBox(height: 8.h),
              if (_lease.withdrawn) _WithdrawnBanner(reason: _lease.statusReason),
              if (_lease.actionRequired) _LeaseHoldBanner(lease: _lease),
              if (_lease.status == 'pending_signature' && !_lease.actionRequired)
                Padding(
                  padding: EdgeInsets.only(bottom: 10.h),
                  child: ElevatedButton(
                    key: const Key('sign-lease'),
                    onPressed: _busy ? null : _sign,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      minimumSize: Size.fromHeight(50.h),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(context.tr('viewAndSign')),
                  ),
                ),
              if (_lease.status == 'pending_signature' && !_lease.actionRequired && !_lease.withdrawn)
                Padding(
                  padding: EdgeInsets.only(bottom: 10.h),
                  child: OutlinedButton.icon(
                    key: const Key('lease-request-change'),
                    onPressed: _busy ? null : _requestChange,
                    icon: Icon(Icons.edit_note_rounded, size: 18.r),
                    label: Text(context.tr('leaseRequestChange')),
                    style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46.h), shape: const StadiumBorder()),
                  ),
                ),
              if (_lease.hasDocument && _lease.status != 'pending_signature' && !_lease.withdrawn)
                Padding(
                  padding: EdgeInsets.only(bottom: 10.h),
                  child: OutlinedButton.icon(
                    onPressed: _openDocument,
                    icon: Icon(_lease.sealed ? Icons.verified_outlined : Icons.description_outlined, size: 18.r),
                    label: Text(context.tr(_lease.sealed ? 'viewSealedDocument' : 'viewDocument')),
                    style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46.h), shape: const StadiumBorder()),
                  ),
                ),
              if (signed && _lease.depositAmount != null && _lease.depositStatus != 'paid')
                Padding(
                  padding: EdgeInsets.only(bottom: 10.h),
                  child: OutlinedButton(
                    onPressed: _busy || _depositRecorded ? null : _deposit,
                    style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46.h), shape: const StadiumBorder()),
                    child: Text(context.tr(_depositRecorded ? 'depositUnderReview' : 'submitDeposit')),
                  ),
                ),
              if (signed && !earlyEndOpen)
                TextButton(
                  onPressed: _busy ? null : _askToEndEarly,
                  child: Text(context.tr('askToEndEarly')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EarlyEndDialog extends StatefulWidget {
  const _EarlyEndDialog();

  @override
  State<_EarlyEndDialog> createState() => _EarlyEndDialogState();
}

class _EarlyEndDialogState extends State<_EarlyEndDialog> {
  final _reason = TextEditingController();
  DateTime _end = DateTime.now().add(const Duration(days: 30));

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('askToEndEarly')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                    context: context, initialDate: _end, firstDate: now, lastDate: DateTime(now.year + 5));
                if (picked != null) setState(() => _end = picked);
              },
              icon: const Icon(Icons.event_outlined),
              label: Text(context.tr('endOnDate', {'date': _day(_end)})),
            ),
            SizedBox(height: 12.h),
            TextField(
              controller: _reason,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: context.tr('reasonShownToBusiness'), border: const OutlineInputBorder()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('cancel'))),
        FilledButton(
          onPressed: _reason.text.trim().length < 3 ? null : () => Navigator.of(context).pop((_end, _reason.text.trim())),
          child: Text(context.tr('sendRequest')),
        ),
      ],
    );
  }
}

/// Why signing a lease is held (action_required), for the tenant.
String leaseHoldText(BuildContext context, MyLeaseSummary lease) => switch (lease.actionReason) {
      'tenant_change_request' => context.tr('leaseUnderReview'),
      'prerequisite_failed' => context.tr('leaseFixItem', {'item': context.tr('leaseItem_${lease.actionItem ?? 'other'}')}),
      'signature_expired' => context.tr('leaseSigningExpired'),
      'countersign_pending' => context.tr('leaseCountersignPending'),
      _ => context.tr('leaseOnHold'),
    };

class _LeaseHoldBanner extends StatelessWidget {
  const _LeaseHoldBanner({required this.lease});

  final MyLeaseSummary lease;

  @override
  Widget build(BuildContext context) {
    final fix = lease.actionReason == 'prerequisite_failed';
    final color = fix ? AppColors.error : AppColors.warning;
    final note = lease.actionNote;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(fix ? Icons.error_outline_rounded : Icons.hourglass_top_rounded, color: color, size: 20.r),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(leaseHoldText(context, lease), style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700)),
            if (note != null && note.isNotEmpty) ...[
              SizedBox(height: 4.h),
              Text(note, style: TextStyle(fontSize: 12.sp, height: 1.35)),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _WithdrawnBanner extends StatelessWidget {
  const _WithdrawnBanner({this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.textMuted;
    final reason = this.reason;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.undo_rounded, color: color, size: 20.r),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('leaseWithdrawnBody'), style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700)),
            if (reason != null && reason.isNotEmpty) ...[
              SizedBox(height: 4.h),
              Text(reason, style: TextStyle(fontSize: 12.sp, height: 1.35)),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Asking management to change a lease before signing: what about, and a message.
class _ChangeRequestSheet extends StatefulWidget {
  const _ChangeRequestSheet();

  @override
  State<_ChangeRequestSheet> createState() => _ChangeRequestSheetState();
}

class _ChangeRequestSheetState extends State<_ChangeRequestSheet> {
  static const _kinds = ['clause', 'rent', 'dates', 'reject_terms', 'other'];

  final _message = TextEditingController();
  String _kind = 'clause';

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ready = _message.text.trim().length >= 3;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 24.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('leaseRequestChange'), style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w800)),
                SizedBox(height: 6.h),
                Text(context.tr('leaseRequestChangeIntro'), style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant)),
                SizedBox(height: 14.h),
                Wrap(spacing: 8.w, runSpacing: 8.h, children: [
                  for (final k in _kinds)
                    ChoiceChip(
                      label: Text(context.tr('leaseChangeKind_$k')),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                ]),
                SizedBox(height: 14.h),
                TextField(
                  key: const Key('lease-change-message'),
                  controller: _message,
                  maxLines: 4,
                  maxLength: 2000,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: context.tr('leaseChangeMessage'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                SizedBox(height: 12.h),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('cancel'))),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: FilledButton(
                      onPressed: ready ? () => Navigator.of(context).pop((_kind, _message.text.trim())) : null,
                      child: Text(context.tr('sendRequest')),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
