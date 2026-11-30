import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/invoice.dart';
import '../../core/utils/error_text.dart';
import '../../data/payments_repository.dart';
import 'my_invoices_screen.dart';

/// Recording a payment of an invoice made outside Salguri (EVC Plus, Zaad,
/// a bank, cash), with a photo of the receipt if there is one. The
/// business that is owed accepts or rejects it. Works offline: it waits on
/// the phone, photo included, and goes once back online (sent once, by its
/// idempotency key). Pops `true` once it's recorded.
class PayInvoiceScreen extends StatefulWidget {
  const PayInvoiceScreen({super.key, required this.invoice});

  final Invoice invoice;

  @override
  State<PayInvoiceScreen> createState() => _PayInvoiceScreenState();
}

class _PayInvoiceScreenState extends State<PayInvoiceScreen> {
  static const _methods = ['EVC Plus', 'Zaad', 'Sahal', 'eDahab', 'bank', 'cash'];

  final _amount = TextEditingController();
  final _recipient = TextEditingController();
  final _reference = TextEditingController();
  DateTime _paidAt = DateTime.now();
  String? _method;
  XFile? _photo;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final left = widget.invoice.stillToPay > 0 ? widget.invoice.stillToPay : widget.invoice.total;
    _amount.text = left == left.roundToDouble() ? left.toStringAsFixed(0) : left.toStringAsFixed(2);
    _recipient.text = widget.invoice.issuerName;
  }

  @override
  void dispose() {
    _amount.dispose();
    _recipient.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source, imageQuality: 70, maxWidth: 1800);
    if (picked != null) setState(() => _photo = picked);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: _paidAt, firstDate: DateTime(now.year - 1), lastDate: now);
    if (picked != null) setState(() => _paidAt = picked);
  }

  double? get _amountValue => double.tryParse(_amount.text.trim().replaceAll(',', ''));

  bool get _canSave => !_saving && (_amountValue ?? 0) > 0 && _recipient.text.trim().length >= 2;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final online = Salguri.instance.connection.online.value;
    final done = context.tr(online ? 'paymentRecorded' : 'paymentQueued');
    final method = _method == null ? null : (_method == 'bank' || _method == 'cash' ? context.tr('method_$_method') : _method);
    try {
      final photo = _photo;
      await PaymentsRepository.instance.recordInvoice(
        invoice: widget.invoice,
        amount: _amountValue!,
        paidAt: _paidAt,
        recipient: _recipient.text,
        method: method,
        reference: _reference.text,
        receipt: photo == null ? null : await photo.readAsBytes(),
        receiptExtension: photo == null ? 'jpg' : photo.name.split('.').last.toLowerCase(),
      );
      if (mounted) SalguriToast.success(context, done);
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
    final invoice = widget.invoice;
    InputDecoration field(String label) => InputDecoration(
          labelText: label,
          filled: true,
          fillColor: cs.surfaceContainerLowest,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r)),
        );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('recordInvoicePaymentTitle'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 32.h),
              children: [
                Container(
                  padding: EdgeInsets.all(14.r),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Row(children: [
                    Icon(Icons.info_outline, color: AppColors.primary, size: 20.r),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(context.tr('recordPaymentIntro'), style: TextStyle(fontSize: 12.5.sp, color: cs.onSurface)),
                    ),
                  ]),
                ),
                SizedBox(height: 16.h),
                Text(invoiceKindLabel(context, invoice), style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w700)),
                Text(
                  [
                    if (invoice.number.isNotEmpty) context.tr('invoiceNumberLine', {'number': invoice.number}),
                    '${context.tr('invoiceTotal')}: ${invoiceMoney(invoice.total)}',
                  ].join(' · '),
                  style: TextStyle(fontSize: 12.5.sp, color: cs.outline),
                ),
                SizedBox(height: 16.h),
                TextField(
                  key: const Key('invoice-payment-amount'),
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
                TextField(controller: _reference, decoration: field(context.tr('paymentReferenceOptional'))),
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
                  Row(children: [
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
                  ]),
                if (_error != null) ...[
                  SizedBox(height: 12.h),
                  Text(_error!, style: TextStyle(color: AppColors.error, fontSize: 12.5.sp)),
                ],
                SizedBox(height: 20.h),
                ElevatedButton(
                  key: const Key('record-invoice-payment'),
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
        ),
      ),
    );
  }
}
