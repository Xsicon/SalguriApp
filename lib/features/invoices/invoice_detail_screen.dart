import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/invoice.dart';
import '../../core/models/payments.dart';
import '../../core/utils/error_text.dart';
import '../../data/payments_repository.dart';
import 'my_invoices_screen.dart';
import 'pay_invoice_screen.dart';

/// One invoice: what it is for, its lines and totals, its PDF, and the
/// receipts uploaded against it with where each stands. While it waits for
/// payment, the customer records what they paid (works offline).
class InvoiceDetailScreen extends StatefulWidget {
  const InvoiceDetailScreen({super.key, required this.invoiceId, this.initial});

  final String invoiceId;

  /// Shown at once while the fresh copy loads (from the list).
  final Invoice? initial;

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  late Invoice? _invoice = widget.initial;
  List<PaymentReceipt> _receipts = const [];
  Object? _error;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final payments = PaymentsRepository.instance;
    try {
      final invoice = await payments.invoice(widget.invoiceId);
      if (mounted) setState(() => _invoice = invoice);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    try {
      final receipts = await payments.invoiceReceipts(widget.invoiceId);
      if (mounted) setState(() => _receipts = receipts);
    } catch (_) {
      // Offline with no copy yet: the invoice still shows.
    }
  }

  Future<void> _openPdf() async {
    if (!Salguri.instance.connection.online.value) {
      SalguriToast.warning(context, CoreStrings.of(Salguri.instance.language.value).offlineTryWhenConnected);
      return;
    }
    setState(() => _opening = true);
    try {
      final url = await PaymentsRepository.instance.invoicePdf(widget.invoiceId);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) SalguriToast.error(context, errorText(e));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _pay(Invoice invoice) async {
    final recorded = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PayInvoiceScreen(invoice: invoice)));
    if (recorded == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final invoice = _invoice;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('invoiceTitle')),
        actions: [
          if (invoice != null)
            IconButton(
              tooltip: context.tr('invoicePdf'),
              onPressed: _opening ? null : _openPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: invoice == null
            ? Center(
                child: _error == null
                    ? const CircularProgressIndicator(color: AppColors.primary)
                    : Padding(
                        padding: EdgeInsets.all(24.r),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(errorText(_error!), textAlign: TextAlign.center),
                          TextButton(onPressed: _load, child: Text(context.tr('retry'))),
                        ]),
                      ),
              )
            : RefreshIndicator(
                onRefresh: _load,
                color: AppColors.primary,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 32.h),
                  children: [
                    _Header(invoice: invoice),
                    SizedBox(height: 14.h),
                    if (invoice.overdue)
                      _Banner(
                        color: AppColors.error,
                        icon: Icons.event_busy_outlined,
                        text: context.tr('invoiceOverdueBody', {'date': DateFormat.yMMMd().format(invoice.dueDate)}),
                      ),
                    if (invoice.status == 'proof_uploaded')
                      _Banner(color: AppColors.warning, icon: Icons.hourglass_top_rounded, text: context.tr('invoiceProofBody')),
                    if (invoice.status == 'cancelled')
                      _Banner(
                        color: AppColors.textMuted,
                        icon: Icons.cancel_outlined,
                        text: (invoice.statusReason ?? '').isEmpty
                            ? context.tr('invoiceCancelledBody')
                            : '${context.tr('invoiceCancelledBody')} ${invoice.statusReason}',
                      ),
                    _Lines(invoice: invoice),
                    SizedBox(height: 14.h),
                    if ((invoice.note ?? '').isNotEmpty) ...[
                      Text(invoice.note!, style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant)),
                      SizedBox(height: 14.h),
                    ],
                    OutlinedButton.icon(
                      onPressed: _opening ? null : _openPdf,
                      icon: Icon(Icons.picture_as_pdf_outlined, size: 18.r),
                      label: Text(context.tr('invoicePdf')),
                      style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46.h), shape: const StadiumBorder()),
                    ),
                    if (invoice.payable) ...[
                      SizedBox(height: 10.h),
                      ElevatedButton.icon(
                        key: const Key('invoice-record-payment'),
                        onPressed: () => _pay(invoice),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: Text(context.tr('recordPayment')),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          minimumSize: Size.fromHeight(50.h),
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ],
                    SizedBox(height: 22.h),
                    Text(context.tr('invoiceReceipts'), style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w700)),
                    SizedBox(height: 10.h),
                    if (_receipts.isEmpty)
                      Text(context.tr('invoiceNoReceipts'), style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant))
                    else
                      for (final r in _receipts) _ReceiptRow(receipt: r),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final i = invoice;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Text(invoiceKindLabel(context, i), style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.w800)),
        ),
        InvoiceStatusPill(status: i.status),
      ]),
      if (i.title.isNotEmpty) ...[
        SizedBox(height: 4.h),
        Text(i.title, style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant)),
      ],
      SizedBox(height: 10.h),
      _Fact(label: context.tr('invoiceNumber'), value: i.number.isEmpty ? '—' : i.number),
      _Fact(label: context.tr('invoiceFrom'), value: [i.issuerName, if ((i.issuerPhone ?? '').isNotEmpty) i.issuerPhone!].join(' · ')),
      if ((i.propertyTitle ?? '').isNotEmpty) _Fact(label: context.tr('invoiceProperty'), value: i.propertyTitle!),
      _Fact(label: context.tr('invoiceIssued'), value: DateFormat.yMMMd().format(i.issueDate)),
      _Fact(
        label: context.tr('invoiceDue'),
        value: DateFormat.yMMMd().format(i.dueDate),
        color: i.overdue ? AppColors.error : null,
      ),
      if (i.paidAt != null) _Fact(label: context.tr('invoicePaid'), value: DateFormat.yMMMd().format(i.paidAt!)),
    ]);
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: 6.h),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 110.w, child: Text(label, style: TextStyle(fontSize: 13.sp, color: cs.outline))),
        Expanded(
          child: Text(value, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: color ?? cs.onSurface)),
        ),
      ]),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.icon, required this.text});

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: EdgeInsets.only(bottom: 14.h),
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          border: Border.all(color: color.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20.r),
          SizedBox(width: 10.w),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, height: 1.35))),
        ]),
      );
}

class _Lines extends StatelessWidget {
  const _Lines({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final i = invoice;
    Widget total(String label, double value, {bool bold = false, Color? color}) => Padding(
          padding: EdgeInsets.only(top: 6.h),
          child: Row(children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(fontSize: 13.sp, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: color)),
            ),
            Text(invoiceMoney(value),
                style: TextStyle(fontSize: 13.sp, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color)),
          ]),
        );
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final line in i.lines)
          Padding(
            padding: EdgeInsets.only(bottom: 8.h),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(line.description, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600)),
                  if (line.quantity != 1)
                    Text('${line.quantity} × ${invoiceMoney(line.unitPrice)}',
                        style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
                ]),
              ),
              Text(invoiceMoney(line.amount), style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600)),
            ]),
          ),
        Divider(color: cs.outlineVariant),
        total(context.tr('invoiceSubtotal'), i.subtotal),
        if (i.tax != null && i.tax! > 0) total(context.tr('invoiceTax'), i.tax!),
        total(context.tr('invoiceTotal'), i.total, bold: true),
        if (i.paid > 0) total(context.tr('invoicePaidSoFar'), i.paid, color: AppColors.success),
        if (i.pending > 0) total(context.tr('invoiceWaitingCheck'), i.pending, color: AppColors.warning),
        if (i.payable && i.stillToPay > 0) total(context.tr('invoiceStillToPay'), i.stillToPay, bold: true),
      ]),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.receipt});

  final PaymentReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = receipt;
    final file = r.fileUrl;
    final color = switch (r.status) {
      'confirmed' => AppColors.success,
      'rejected' => AppColors.error,
      _ => AppColors.warning,
    };
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(color: cs.surfaceContainerLowest, borderRadius: BorderRadius.circular(12.r)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(r.queued ? Icons.cloud_upload_outlined : Icons.receipt_long_outlined, color: AppColors.primary, size: 20.r),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              [DateFormat.yMMMd().format(r.paidAt), if (r.method != null) r.method!, r.recipient].join(' · '),
              style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600),
            ),
            if (r.reference != null) Text(r.reference!, style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
            if (r.status == 'rejected' && (r.rejectionReason ?? '').isNotEmpty)
              Text(context.tr('receiptRejectedReason', {'reason': r.rejectionReason}),
                  style: TextStyle(fontSize: 12.sp, color: AppColors.error)),
            if (file != null)
              TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                onPressed: () => launchUrl(Uri.parse(file), mode: LaunchMode.externalApplication),
                icon: Icon(Icons.open_in_new, size: 15.r),
                label: Text(context.tr('viewReceipt')),
              ),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(invoiceMoney(r.amount), style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700)),
          SizedBox(height: 2.h),
          Text(r.queued ? context.tr('receipt_queued') : context.tr('receipt_${r.status}'),
              style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: color)),
        ]),
      ]),
    );
  }
}
