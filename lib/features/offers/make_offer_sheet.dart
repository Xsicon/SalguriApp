import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/models/property.dart';
import '../../core/utils/error_text.dart';
import '../../data/sales_repository.dart';
import 'my_offers_screen.dart';

/// Sale listings take offers while on the market (active or under offer).
bool canMakeOffer(Property p) => p.type == 'For Sale' && (p.status == 'active' || p.status == 'under_offer');

/// Opens the "Make an offer" sheet for [property]. Salguri never handles
/// the money: the offer is a record the business answers (accept, reject
/// or counter). Offline the offer waits on the phone and goes once online.
Future<void> showMakeOfferSheet(BuildContext context, Property property) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _MakeOfferSheet(property: property),
  );
  if (sent == true && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyOffersScreen()));
  }
}

class _MakeOfferSheet extends StatefulWidget {
  const _MakeOfferSheet({required this.property});

  final Property property;

  @override
  State<_MakeOfferSheet> createState() => _MakeOfferSheetState();
}

class _MakeOfferSheetState extends State<_MakeOfferSheet> {
  static const _financing = ['cash', 'mortgage', 'other'];

  final _amount = TextEditingController();
  final _conditions = TextEditingController();
  String _finance = 'cash';
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _conditions.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(_amount.text.trim().replaceAll(',', ''));

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final sentText = context.tr('offerSent');
    try {
      await SalesRepository.instance.make(
        listingId: widget.property.id,
        listingTitle: widget.property.title,
        amount: _value!,
        conditions: _conditions.text,
        financing: _finance,
      );
      if (mounted) SalguriToast.success(context, sentText);
      navigator.pop(true);
    } on ApiError catch (e) {
      if (e.isQueued) {
        if (mounted) SalguriToast.info(context, e.message);
        navigator.pop(true);
        return;
      }
      if (mounted) setState(() => _error = e.code == 'OFFER_EXISTS' ? context.tr('offerExists') : errorText(e));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = widget.property;
    final ready = !_sending && (_value ?? 0) >= 1;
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
                Text(context.tr('makeOffer'), style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w800)),
                SizedBox(height: 4.h),
                Text('${p.title} · ${context.tr('askingPrice', {'price': p.price})}',
                    style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant)),
                SizedBox(height: 8.h),
                Text(context.tr('makeOfferIntro'), style: TextStyle(fontSize: 12.5.sp, color: cs.onSurfaceVariant)),
                SizedBox(height: 14.h),
                TextField(
                  key: const Key('offer-amount'),
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: context.tr('offerAmountUsd'),
                    prefixText: '\$ ',
                    border: const OutlineInputBorder(),
                  ),
                ),
                SizedBox(height: 14.h),
                Text(context.tr('offerFinancing'), style: TextStyle(fontSize: 12.5.sp, color: cs.outline)),
                SizedBox(height: 8.h),
                Wrap(spacing: 8.w, runSpacing: 8.h, children: [
                  for (final f in _financing)
                    ChoiceChip(
                      label: Text(context.tr('financing_$f')),
                      selected: _finance == f,
                      onSelected: (_) => setState(() => _finance = f),
                    ),
                ]),
                SizedBox(height: 14.h),
                TextField(
                  controller: _conditions,
                  maxLines: 3,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    labelText: context.tr('offerConditionsOptional'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  SizedBox(height: 4.h),
                  Text(_error!, style: TextStyle(color: cs.error, fontSize: 12.5.sp)),
                ],
                SizedBox(height: 12.h),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('cancel'))),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: FilledButton(
                      key: const Key('send-offer'),
                      onPressed: ready ? _send : null,
                      child: _sending
                          ? SizedBox(width: 18.r, height: 18.r, child: const CircularProgressIndicator(strokeWidth: 2))
                          : Text(context.tr('sendOffer')),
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
