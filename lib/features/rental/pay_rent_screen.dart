import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/invoice.dart';
import '../../core/models/payments.dart';
import '../../core/models/rental.dart';
import '../../core/utils/error_text.dart';
import '../../data/payments_repository.dart';

/// Recording a rent or deposit payment the tenant made outside Salguri
/// (EVC Plus, Zaad, a bank, cash), with a photo of the receipt. Salguri
/// doesn't take the money: the business that received it confirms it.
/// Works offline: the payment and its photo wait on the phone and go once
/// it's back online. Pops `true` once it's recorded.
class PayRentScreen extends StatefulWidget {
  final Rental rental;

  /// rent or deposit.
  final String kind;

  /// The invoice being paid, when opened from it: its month and amount are used.
  final Invoice? invoice;

  const PayRentScreen({super.key, required this.rental, this.kind = 'rent', this.invoice});

  @override
  State<PayRentScreen> createState() => _PayRentScreenState();
}

class _PayRentScreenState extends State<PayRentScreen> {
  static const _methods = ['EVC Plus', 'Zaad', 'Sahal', 'eDahab', 'bank', 'cash'];

  final _amount = TextEditingController();
  final _recipient = TextEditingController();
  final _reference = TextEditingController();
  RentLedger? _ledger;
  String? _period;
  DateTime _paidAt = DateTime.now();
  String? _method;
  XFile? _photo;
  bool _saving = false;
  String? _error;

  /// The invoice the receipt goes against: given, or found for the month.
  Invoice? _invoice;

  bool get _deposit => widget.kind == 'deposit';

  @override
  void initState() {
    super.initState();
    _invoice = widget.invoice;
    _period = widget.invoice?.period;
    final invoiceLeft = widget.invoice?.stillToPay ?? 0;
    _amount.text = _format(invoiceLeft > 0 ? invoiceLeft : (_deposit ? widget.rental.securityDeposit : widget.rental.monthlyRent));
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _recipient.dispose();
    _reference.dispose();
    super.dispose();
  }

  static String _format(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Future<void> _load() async {
    final payments = PaymentsRepository.instance;
    if (widget.rental.businessId case final id?) {
      final name = await payments.businessName(id);
      if (mounted && name != null && _recipient.text.isEmpty) setState(() => _recipient.text = name);
    }
    if (_deposit) {
      await _matchInvoice();
      return;
    }
    try {
      final ledger = await payments.rent(widget.rental.id);
      if (!mounted) return;
      final next = ledger.nextToPay;
      setState(() {
        _ledger = ledger;
        if (widget.invoice == null) {
          _period = next?.period;
          if (next != null && next.stillToPay > 0) _amount.text = _format(next.stillToPay);
        }
      });
      await _matchInvoice();
    } catch (_) {
      // Offline with no copy yet: the month can still be picked from the calendar.
      if (mounted) setState(() => _period ??= DateFormat('yyyy-MM').format(DateTime.now()));
    }
  }

  /// The open invoice for the deposit or the chosen month, if the saved list has it.
  Future<void> _matchInvoice() async {
    if (widget.invoice != null) return;
    final found = await PaymentsRepository.instance
        .findInvoice(leaseId: widget.rental.id, kind: widget.kind, period: _deposit ? null : _period);
    if (mounted) setState(() => _invoice = found);
  }

  /// The months that can still be paid for, latest unpaid first.
  List<RentMonth> get _openMonths => [
        for (final m in _ledger?.months ?? const <RentMonth>[])
          if (m.status != 'paid') m,
      ];

  String _monthLabel(String period) {
    final parts = period.split('-');
    return DateFormat.yMMMM().format(DateTime(int.parse(parts[0]), int.parse(parts[1])));
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source, imageQuality: 70, maxWidth: 1800);
    if (picked != null) setState(() => _photo = picked);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidAt,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (picked != null) setState(() => _paidAt = picked);
  }

  double? get _amountValue => double.tryParse(_amount.text.trim().replaceAll(',', ''));

  bool get _canSave =>
      !_saving &&
      (_amountValue ?? 0) > 0 &&
      _recipient.text.trim().length >= 2 &&
      (_deposit || _period != null);

  Future<void> _save() async {
    final lease = widget.rental.lease;
    if (lease == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final online = Salguri.instance.connection.online.value;
    final done = context.tr(online ? 'paymentRecorded' : 'paymentQueued');
    final method = _method == null ? null : (_method == 'bank' || _method == 'cash' ? context.tr('method_$_method') : _method);
    try {
      final photo = _photo;
      await PaymentsRepository.instance.record(
        lease: lease,
        kind: widget.kind,
        period: _period,
        amount: _amountValue!,
        paidAt: _paidAt,
        recipient: _recipient.text,
        method: method,
        reference: _reference.text,
        receipt: photo == null ? null : await photo.readAsBytes(),
        receiptExtension: photo == null ? 'jpg' : photo.name.split('.').last.toLowerCase(),
        invoiceId: _invoice?.id,
      );
      messenger.showSnackBar(SnackBar(content: Text(done)));
      navigator.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final months = _openMonths;
    InputDecoration field(String label) => InputDecoration(
          labelText: label,
          filled: true,
          fillColor: cs.surfaceContainerLowest,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r)),
        );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr(_deposit ? 'recordDepositTitle' : 'recordRentTitle'))),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 32.h),
          children: [
            Container(
              padding: EdgeInsets.all(14.r),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.primary, size: 20.r),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Text(context.tr('recordPaymentIntro'),
                        style: TextStyle(fontSize: 12.5.sp, color: cs.onSurface)),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16.h),
            Text(widget.rental.address, style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w700)),
            if (widget.rental.location.isNotEmpty)
              Text(widget.rental.location, style: TextStyle(fontSize: 12.5.sp, color: cs.outline)),
            if (_invoice case final invoice? when invoice.number.isNotEmpty) ...[
              SizedBox(height: 6.h),
              Text(context.tr('invoiceNumberLine', {'number': invoice.number}),
                  style: TextStyle(fontSize: 12.5.sp, color: cs.outline)),
            ],
            SizedBox(height: 16.h),
            if (!_deposit) ...[
              if (months.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: const Key('payment-month'),
                  initialValue: months.any((m) => m.period == _period) ? _period : months.first.period,
                  decoration: field(context.tr('monthPaidFor')),
                  items: [
                    for (final m in months)
                      DropdownMenuItem(
                        value: m.period,
                        child: Text('${_monthLabel(m.period)} · ${context.tr('rentStatus_${m.status}')}'),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    _period = v;
                    final m = months.firstWhere((m) => m.period == v);
                    if (m.stillToPay > 0) _amount.text = _format(m.stillToPay);
                    _invoice = null;
                    _matchInvoice();
                  }),
                )
              else if (_period != null)
                Text('${context.tr('monthPaidFor')}: ${_monthLabel(_period!)}', style: TextStyle(fontSize: 14.sp)),
              SizedBox(height: 12.h),
            ],
            TextField(
              key: const Key('payment-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: field(context.tr('amountPaidUsd')),
            ),
            SizedBox(height: 12.h),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(context.tr('paidOn', {'date': DateFormat.yMMMd().format(_paidAt)})),
            ),
            SizedBox(height: 12.h),
            TextField(
              key: const Key('payment-recipient'),
              controller: _recipient,
              onChanged: (_) => setState(() {}),
              decoration: field(context.tr('paidTo')),
            ),
            SizedBox(height: 14.h),
            Text(context.tr('paymentMethod'), style: TextStyle(fontSize: 12.5.sp, color: cs.outline)),
            SizedBox(height: 8.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: [
                for (final m in _methods)
                  ChoiceChip(
                    label: Text(m == 'bank' || m == 'cash' ? context.tr('method_$m') : m),
                    selected: _method == m,
                    onSelected: (on) => setState(() => _method = on ? m : null),
                  ),
              ],
            ),
            SizedBox(height: 12.h),
            TextField(
              controller: _reference,
              decoration: field(context.tr('paymentReferenceOptional')),
            ),
            SizedBox(height: 16.h),
            Text(context.tr('receiptPhotoOptional'), style: TextStyle(fontSize: 12.5.sp, color: cs.outline)),
            SizedBox(height: 8.h),
            if (_photo != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(_photo!.name, overflow: TextOverflow.ellipsis),
                trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _photo = null)),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: Text(context.tr('camera')),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(context.tr('gallery')),
                    ),
                  ),
                ],
              ),
            if (_error != null) ...[
              SizedBox(height: 12.h),
              Text(_error!, style: TextStyle(color: AppColors.error, fontSize: 12.5.sp)),
            ],
            SizedBox(height: 20.h),
            ElevatedButton(
              key: const Key('record-payment'),
              onPressed: _canSave ? _save : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: Size.fromHeight(50.h),
                shape: const StadiumBorder(),
              ),
              child: _saving
                  ? SizedBox(width: 20.r, height: 20.r, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(context.tr('recordPayment')),
            ),
          ],
        ),
      ),
    );
  }
}
