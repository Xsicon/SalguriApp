import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/invoice.dart';
import '../../core/utils/error_text.dart';
import '../../data/payments_repository.dart';
import 'invoice_detail_screen.dart';

String invoiceMoney(double v) => '\$${NumberFormat('#,##0.00').format(v)}';

/// The label and colour of an invoice's status pill.
(String, Color) invoiceStatusStyle(BuildContext context, String status) => switch (status) {
      'paid' => (context.tr('invoiceStatus_paid'), AppColors.success),
      'overdue' => (context.tr('invoiceStatus_overdue'), AppColors.error),
      'proof_uploaded' => (context.tr('invoiceStatus_proof_uploaded'), AppColors.warning),
      'cancelled' => (context.tr('invoiceStatus_cancelled'), AppColors.textMuted),
      'draft' => (context.tr('invoiceStatus_draft'), AppColors.textMuted),
      _ => (context.tr('invoiceStatus_sent'), AppColors.primary),
    };

class InvoiceStatusPill extends StatelessWidget {
  const InvoiceStatusPill({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = invoiceStatusStyle(context, status);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20.r)),
      child: Text(label, style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

/// What the invoice is for, in the person's words: "Rent · December 2026".
String invoiceKindLabel(BuildContext context, Invoice invoice) {
  final kind = switch (invoice.kind) {
    'rent' => context.tr('rent'),
    'deposit' => context.tr('securityDeposit'),
    _ => context.tr('invoiceKind_service'),
  };
  final period = invoice.kind == 'rent' ? DateTime.tryParse('${invoice.period}-01') : null;
  return period == null ? kind : '$kind · ${DateFormat.yMMMM().format(period)}';
}

/// The customer's invoices: rent, deposits and services. Salguri doesn't
/// take the money: each is paid outside Salguri and a receipt is uploaded
/// against it. Works offline from the last copy.
class MyInvoicesScreen extends StatefulWidget {
  const MyInvoicesScreen({super.key});

  @override
  State<MyInvoicesScreen> createState() => _MyInvoicesScreenState();
}

class _MyInvoicesScreenState extends State<MyInvoicesScreen> {
  static const _filters = ['all', 'to_pay', 'overdue', 'paid'];

  List<Invoice>? _invoices;
  bool _fromCache = false;
  Object? _error;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final cached = await PaymentsRepository.instance.invoices();
      if (mounted) {
        setState(() {
          _invoices = cached.value;
          _fromCache = cached.fromCache;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool _matches(Invoice i) => switch (_filter) {
        'to_pay' => i.payable,
        'overdue' => i.overdue,
        'paid' => i.status == 'paid',
        _ => i.status != 'draft',
      };

  Future<void> _open(Invoice invoice) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => InvoiceDetailScreen(invoiceId: invoice.id, initial: invoice)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final all = _invoices;
    final overdue = all?.where((i) => i.overdue).length ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('myInvoices'))),
      body: SafeArea(
        child: Builder(builder: (context) {
          if (all == null && _error == null) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          if (all == null) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.r),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.cloud_off_outlined, size: 44.r, color: cs.outline),
                  SizedBox(height: 12.h),
                  Text(errorText(_error!), textAlign: TextAlign.center),
                  TextButton(onPressed: _load, child: Text(context.tr('retry'))),
                ]),
              ),
            );
          }
          final shown = all.where(_matches).toList();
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
                if (overdue > 0)
                  Container(
                    margin: EdgeInsets.only(bottom: 12.h),
                    padding: EdgeInsets.all(12.r),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.08),
                      border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Row(children: [
                      Icon(Icons.event_busy_outlined, color: AppColors.error, size: 20.r),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: Text(context.tr('invoicesOverdueBanner', {'count': overdue}),
                            style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final f in _filters)
                      Padding(
                        padding: EdgeInsets.only(right: 8.w),
                        child: ChoiceChip(
                          label: Text(f == 'overdue' && overdue > 0
                              ? '${context.tr('invoiceFilter_$f')} ($overdue)'
                              : context.tr('invoiceFilter_$f')),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                  ]),
                ),
                SizedBox(height: 12.h),
                if (shown.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 48.h),
                    child: Column(children: [
                      Icon(Icons.request_quote_outlined, size: 44.r, color: cs.outline),
                      SizedBox(height: 12.h),
                      Text(context.tr('noInvoicesYet'),
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 14.sp, color: cs.onSurfaceVariant)),
                    ]),
                  )
                else
                  for (final i in shown) _InvoiceCard(invoice: i, onTap: () => _open(i)),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.invoice, required this.onTap});

  final Invoice invoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final i = invoice;
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14.r),
        child: Container(
          padding: EdgeInsets.all(14.r),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: i.overdue ? AppColors.error.withValues(alpha: 0.5) : cs.outlineVariant),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i.kind == 'service' ? Icons.handyman_outlined : Icons.request_quote_outlined, color: AppColors.primary, size: 22.r),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(invoiceKindLabel(context, i), style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700)),
                SizedBox(height: 2.h),
                Text(
                  [if (i.number.isNotEmpty) i.number, i.issuerName, if ((i.propertyTitle ?? '').isNotEmpty) i.propertyTitle!]
                      .join(' · '),
                  style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant),
                ),
                SizedBox(height: 2.h),
                Text(
                  i.status == 'paid' && i.paidAt != null
                      ? context.tr('invoicePaidOn', {'date': DateFormat.yMMMd().format(i.paidAt!)})
                      : context.tr('invoiceDueOn', {'date': DateFormat.yMMMd().format(i.dueDate)}),
                  style: TextStyle(fontSize: 12.sp, color: i.overdue ? AppColors.error : cs.onSurfaceVariant),
                ),
              ]),
            ),
            SizedBox(width: 8.w),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(invoiceMoney(i.total), style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700)),
              SizedBox(height: 6.h),
              InvoiceStatusPill(status: i.status),
            ]),
          ]),
        ),
      ),
    );
  }
}
