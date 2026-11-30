import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/payments.dart';
import '../../core/utils/error_text.dart';
import '../../data/payments_repository.dart';
import '../invoices/invoice_detail_screen.dart';
import '../invoices/my_invoices_screen.dart';

/// Everything the customer recorded as paid, with where each payment stands.
/// Salguri takes no rent or deposits: payments happen outside the app, the
/// customer records them, and the business confirms them. Offline this shows
/// the saved copy, plus what still waits on the phone to be sent.
class MyPaymentsScreen extends StatefulWidget {
  const MyPaymentsScreen({super.key});

  @override
  State<MyPaymentsScreen> createState() => _MyPaymentsScreenState();
}

class _MyPaymentsScreenState extends State<MyPaymentsScreen> {
  List<PaymentReceipt>? _receipts;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final receipts = await PaymentsRepository.instance.receipts();
      if (mounted) setState(() {
        _receipts = receipts;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  static String _money(double v) => '\$${NumberFormat('#,##0.##').format(v)}';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final receipts = _receipts;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.tr('paymentsReceipts')),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyInvoicesScreen())),
            icon: const Icon(Icons.request_quote_outlined),
            label: Text(l.tr('myInvoices')),
          ),
        ],
      ),
      body: switch ((receipts, _error)) {
        (null, null) => const Center(child: CircularProgressIndicator(color: AppColors.primary)),
        (null, final Object error) => _Message(
            icon: Icons.cloud_off_outlined,
            text: errorText(error),
            action: TextButton(onPressed: _load, child: Text(l.tr('retry'))),
          ),
        (final List<PaymentReceipt> list, _) when list.isEmpty => _Message(
            icon: Icons.receipt_long_outlined,
            text: l.tr('noPaymentsYet'),
          ),
        (final List<PaymentReceipt> list, _) => RefreshIndicator(
            onRefresh: _load,
            color: AppColors.primary,
            child: ListView(
              padding: EdgeInsets.all(16.r),
              children: [
                _Summary(receipts: list, money: _money),
                SizedBox(height: 16.h),
                Text(l.tr('paymentsIntro'), style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant)),
                SizedBox(height: 16.h),
                for (final r in list) _ReceiptCard(receipt: r, money: _money),
              ],
            ),
          ),
      },
    );
  }
}

class _Summary extends StatelessWidget {
  final List<PaymentReceipt> receipts;
  final String Function(double) money;
  const _Summary({required this.receipts, required this.money});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final confirmed = receipts.where((r) => r.status == 'confirmed').fold(0.0, (sum, r) => sum + r.amount);
    final waiting = receipts.where((r) => r.queued || r.status == 'submitted').length;
    return Row(
      children: [
        Expanded(child: _Figure(label: l.tr('paymentsConfirmed'), value: money(confirmed))),
        SizedBox(width: 12.w),
        Expanded(child: _Figure(label: l.tr('paymentsWaiting'), value: '$waiting')),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final String value;
  const _Figure({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(color: cs.surfaceContainerLowest, borderRadius: BorderRadius.circular(12.r)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
          SizedBox(height: 6.h),
          Text(value, style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.w700, color: cs.onSurface)),
        ],
      ),
    );
  }
}

class _ReceiptCard extends StatelessWidget {
  final PaymentReceipt receipt;
  final String Function(double) money;
  const _ReceiptCard({required this.receipt, required this.money});

  String _title(AppLocalizations l) {
    if (receipt.kind == 'deposit') return l.tr('securityDeposit');
    if (receipt.kind == 'service') return l.tr('invoiceKind_service');
    final period = DateTime.tryParse('${receipt.period}-01');
    return period == null ? l.tr('rent') : '${l.tr('rent')} · ${DateFormat.yMMMM().format(period)}';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final r = receipt;
    final file = r.fileUrl;
    final statusColor = switch (r.status) {
      'confirmed' => AppColors.success,
      'rejected' => AppColors.error,
      _ => AppColors.primary,
    };
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(color: cs.surfaceContainerLowest, borderRadius: BorderRadius.circular(12.r)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(r.queued ? Icons.cloud_upload_outlined : Icons.receipt_long_outlined, color: AppColors.primary, size: 22.r),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_title(l), style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700, color: cs.onSurface)),
                SizedBox(height: 2.h),
                Text(
                  [DateFormat.yMMMd().format(r.paidAt), if (r.method != null) r.method!, r.recipient].join(' · '),
                  style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant),
                ),
                if (r.reference != null)
                  Text(r.reference!, style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
                if (r.invoiceId case final invoiceId?)
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => InvoiceDetailScreen(invoiceId: invoiceId))),
                    icon: Icon(Icons.request_quote_outlined, size: 15.r),
                    label: Text((r.invoiceNumber ?? '').isEmpty
                        ? l.tr('viewInvoice')
                        : l.tr('invoiceNumberLine', {'number': r.invoiceNumber})),
                  ),
                if (r.status == 'rejected' && (r.rejectionReason ?? '').isNotEmpty)
                  Text(r.rejectionReason!, style: TextStyle(fontSize: 12.sp, color: AppColors.error)),
                if (file != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    onPressed: () => launchUrl(Uri.parse(file), mode: LaunchMode.externalApplication),
                    icon: Icon(Icons.open_in_new, size: 15.r),
                    label: Text(l.tr('viewReceipt')),
                  ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(r.amount), style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700, color: cs.onSurface)),
              SizedBox(height: 2.h),
              Text(
                r.queued ? l.tr('receipt_queued') : l.tr('receipt_${r.status}'),
                style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: statusColor),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const _Message({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32.r),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44.r, color: cs.outline),
            SizedBox(height: 12.h),
            Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 14.sp, color: cs.onSurfaceVariant)),
            ?action,
          ],
        ),
      ),
    );
  }
}
