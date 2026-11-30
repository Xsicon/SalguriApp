import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/offer.dart';
import '../../core/utils/error_text.dart';
import '../../data/sales_repository.dart';

String _money(double v) => '\$${NumberFormat('#,##0').format(v)}';

(String, Color) offerStatusStyle(BuildContext context, Offer o) {
  if (o.queued) return (context.tr('offerStatus_queued'), AppColors.textMuted);
  return switch (o.status) {
    'countered' => (context.tr('offerStatus_countered'), AppColors.warning),
    'accepted' => (context.tr('offerStatus_accepted'), AppColors.success),
    'rejected' => (context.tr('offerStatus_rejected'), AppColors.error),
    'withdrawn' => (context.tr('offerStatus_withdrawn'), AppColors.textMuted),
    'expired' => (context.tr('offerStatus_expired'), AppColors.textMuted),
    _ => (context.tr('offerStatus_submitted'), AppColors.primary),
  };
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.offer});

  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final (label, color) = offerStatusStyle(context, offer);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20.r)),
      child: Text(label, style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

/// The customer's offers on listings, with where each stands. Works
/// offline from the last copy, plus offers that still wait on the phone.
class MyOffersScreen extends StatefulWidget {
  const MyOffersScreen({super.key});

  @override
  State<MyOffersScreen> createState() => _MyOffersScreenState();
}

class _MyOffersScreenState extends State<MyOffersScreen> {
  List<Offer>? _offers;
  bool _fromCache = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final cached = await SalesRepository.instance.myOffers();
      if (mounted) {
        setState(() {
          _offers = cached.value;
          _fromCache = cached.fromCache;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Offer offer) async {
    if (offer.queued) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => OfferDetailScreen(offer: offer)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final offers = _offers;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('myOffers'))),
      body: SafeArea(
        child: Builder(builder: (context) {
          if (offers == null && _error == null) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          if (offers == null) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.r),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(errorText(_error!), textAlign: TextAlign.center),
                  TextButton(onPressed: _load, child: Text(context.tr('retry'))),
                ]),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _load,
            color: AppColors.primary,
            child: ListView(
              padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 32.h),
              children: [
                if (_fromCache)
                  Padding(
                    padding: EdgeInsets.only(bottom: 10.h),
                    child: Text(context.tr('offlineBanner'), style: TextStyle(fontSize: 12.sp, color: cs.outline)),
                  ),
                if (offers.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 48.h),
                    child: Column(children: [
                      Icon(Icons.local_offer_outlined, size: 44.r, color: cs.outline),
                      SizedBox(height: 12.h),
                      Text(context.tr('noOffersYet'),
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 14.sp, color: cs.onSurfaceVariant)),
                    ]),
                  ),
                for (final o in offers)
                  Padding(
                    padding: EdgeInsets.only(bottom: 10.h),
                    child: InkWell(
                      onTap: () => _open(o),
                      borderRadius: BorderRadius.circular(14.r),
                      child: Container(
                        padding: EdgeInsets.all(14.r),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(color: o.waitingForYou ? AppColors.warning : cs.outlineVariant),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(o.queued ? Icons.cloud_upload_outlined : Icons.local_offer_outlined,
                              color: AppColors.primary, size: 22.r),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(o.listingTitle, style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700)),
                              if (o.businessName.isNotEmpty)
                                Text(o.businessName, style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
                              if (o.waitingForYou)
                                Text(context.tr('offerYourTurn'),
                                    style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: AppColors.warning)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(_money(o.amount), style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700)),
                            SizedBox(height: 6.h),
                            _StatusPill(offer: o),
                          ]),
                        ]),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// One offer: the amounts back and forth, and the customer's answers —
/// counter (queued offline), accept the business's counter, or withdraw
/// (both need the connection).
class OfferDetailScreen extends StatefulWidget {
  const OfferDetailScreen({super.key, required this.offer});

  final Offer offer;

  @override
  State<OfferDetailScreen> createState() => _OfferDetailScreenState();
}

class _OfferDetailScreenState extends State<OfferDetailScreen> {
  late Offer _offer = widget.offer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final fresh = await SalesRepository.instance.offer(_offer.id);
      if (mounted) setState(() => _offer = fresh);
    } catch (_) {
      // Offline: keep what the list had.
    }
  }

  Future<void> _run(Future<Offer> Function() action, String done) async {
    setState(() => _busy = true);
    final doneText = context.tr(done);
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() => _offer = updated);
      SalguriToast.success(context, doneText);
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.isQueued) {
        SalguriToast.info(context, e.message);
      } else if (e.isOffline) {
        SalguriToast.warning(context, e.message);
      } else if (e.code == 'OFFER_STATUS_CONFLICT') {
        SalguriToast.error(context, context.tr('offerStatusConflict'));
        await _refresh();
      } else {
        SalguriToast.error(context, errorText(e));
      }
    } catch (e) {
      if (mounted) SalguriToast.error(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _acceptCounter() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('acceptCounterTitle')),
        content: Text(ctx.tr('acceptCounterBody', {'amount': _money(_offer.amount)})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('accept'))),
        ],
      ),
    );
    if (ok == true) await _run(() => SalesRepository.instance.acceptCounter(_offer.id), 'offerAcceptedDone');
  }

  Future<void> _withdraw() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('withdrawOfferTitle')),
        content: Text(ctx.tr('withdrawOfferBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('withdraw')),
          ),
        ],
      ),
    );
    if (ok == true) await _run(() => SalesRepository.instance.withdraw(_offer.id), 'offerWithdrawnDone');
  }

  Future<void> _counter() async {
    final answer = await showDialog<(double, String)>(context: context, builder: (_) => const _CounterDialog());
    if (answer == null) return;
    await _run(
      () => SalesRepository.instance.counter(_offer.id, amount: answer.$1, note: answer.$2, label: _offer.listingTitle),
      'offerCounterSent',
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final o = _offer;
    Widget fact(String label, String value) => Padding(
          padding: EdgeInsets.only(bottom: 6.h),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120.w, child: Text(label, style: TextStyle(fontSize: 13.sp, color: cs.outline))),
            Expanded(child: Text(value, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600))),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('offerTitle'))),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: AppColors.primary,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 32.h),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(o.listingTitle, style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.w800))),
                _StatusPill(offer: o),
              ]),
              if (o.businessName.isNotEmpty) Text(o.businessName, style: TextStyle(fontSize: 13.sp, color: cs.outline)),
              SizedBox(height: 14.h),
              if (o.waitingForYou)
                Container(
                  width: double.infinity,
                  margin: EdgeInsets.only(bottom: 14.h),
                  padding: EdgeInsets.all(12.r),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.10),
                    border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(context.tr('offerCounteredBanner', {'amount': _money(o.amount)}),
                      style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700)),
                ),
              if (o.status == 'accepted')
                Container(
                  width: double.infinity,
                  margin: EdgeInsets.only(bottom: 14.h),
                  padding: EdgeInsets.all(12.r),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.10),
                    border: Border.all(color: AppColors.success.withValues(alpha: 0.5)),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(context.tr('offerAcceptedBanner'), style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700)),
                ),
              fact(context.tr('offerOnTable'), _money(o.amount)),
              fact(context.tr('offerFirstAmount'), _money(o.firstAmount)),
              fact(context.tr('offerFinancing'), context.tr('financing_${o.financing}')),
              if ((o.conditions ?? '').isNotEmpty) fact(context.tr('offerConditions'), o.conditions!),
              if (o.open) fact(context.tr('offerStandsUntil'), DateFormat.yMMMd().format(o.expiresAt)),
              if ((o.statusReason ?? '').isNotEmpty) fact(context.tr('reason'), o.statusReason!),
              SizedBox(height: 14.h),
              Text(context.tr('offerHistory'), style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w700)),
              SizedBox(height: 8.h),
              _HistoryRow(side: 'buyer', amount: o.firstAmount, at: o.createdAt, note: null),
              for (final c in o.counters) _HistoryRow(side: c.side, amount: c.amount, at: c.at, note: c.note),
              SizedBox(height: 20.h),
              if (o.waitingForYou) ...[
                ElevatedButton(
                  key: const Key('accept-counter'),
                  onPressed: _busy ? null : _acceptCounter,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                    minimumSize: Size.fromHeight(50.h),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(context.tr('acceptCounterButton', {'amount': _money(o.amount)})),
                ),
                SizedBox(height: 10.h),
                OutlinedButton(
                  key: const Key('counter-offer'),
                  onPressed: _busy ? null : _counter,
                  style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46.h), shape: const StadiumBorder()),
                  child: Text(context.tr('counterOffer')),
                ),
                SizedBox(height: 10.h),
              ],
              if (o.open)
                TextButton(
                  key: const Key('withdraw-offer'),
                  onPressed: _busy ? null : _withdraw,
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  child: Text(context.tr('withdrawOffer')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.side, required this.amount, required this.at, this.note});

  final String side;
  final double amount;
  final DateTime at;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mine = side == 'buyer';
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(mine ? Icons.person_outline : Icons.storefront_outlined, size: 18.r, color: mine ? AppColors.primary : cs.outline),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${context.tr(mine ? 'offerByYou' : 'offerByBusiness')} · ${_money(amount)}',
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600)),
            Text(DateFormat.yMMMd().add_jm().format(at), style: TextStyle(fontSize: 12.sp, color: cs.outline)),
            if ((note ?? '').isNotEmpty) Text(note!, style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
          ]),
        ),
      ]),
    );
  }
}

class _CounterDialog extends StatefulWidget {
  const _CounterDialog();

  @override
  State<_CounterDialog> createState() => _CounterDialogState();
}

class _CounterDialogState extends State<_CounterDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(_amount.text.trim().replaceAll(',', ''));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('counterOffer')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: context.tr('offerAmountUsd'),
              prefixText: '\$ ',
              border: const OutlineInputBorder(),
            ),
          ),
          SizedBox(height: 12.h),
          TextField(
            controller: _note,
            maxLines: 2,
            maxLength: 1000,
            decoration: InputDecoration(labelText: context.tr('noteForBusinessOptional'), border: const OutlineInputBorder()),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('cancel'))),
        FilledButton(
          onPressed: (_value ?? 0) >= 1 ? () => Navigator.of(context).pop((_value!, _note.text.trim())) : null,
          child: Text(context.tr('send')),
        ),
      ],
    );
  }
}
