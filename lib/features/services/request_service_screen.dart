import '../../core/utils/error_text.dart';
import '../../core/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:salguri_core/salguri_core.dart' show SalguriToast;
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/services_repository.dart';
import '../../data/payments_repository.dart';
import '../../core/constants/app_colors.dart';
import '../../core/models/rental.dart';
import '../../core/models/vendor_marketplace.dart';
import 'my_service_requests_screen.dart';

/// Submits a service request — the customer-facing entry point that
/// previously didn't exist anywhere in the app. Two modes:
///   - [directVendor] set: a direct booking with the specific company the
///     customer picked in the Job Marketplace.
///   - [directVendor] null: a request tied to the customer's active leased
///     property, routed through that property's PM's own dispatch rules.
class RequestServiceScreen extends StatefulWidget {
  final VendorMarketplacePost? directVendor;
  const RequestServiceScreen({super.key, this.directVendor});

  @override
  State<RequestServiceScreen> createState() => _RequestServiceScreenState();
}

class _RequestServiceScreenState extends State<RequestServiceScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _category = TextEditingController();

  Rental? _activeRental;
  bool _loadingRental = true;
  bool _submitting = false;

  bool get _isDirect => widget.directVendor != null;

  @override
  void initState() {
    super.initState();
    _category.text = widget.directVendor?.packageLabel ?? '';
    if (_isDirect) {
      _loadingRental = false;
    } else {
      PaymentsRepository.instance.activeRental().catchError((_) => null).then((r) {
        if (!mounted) return;
        setState(() {
          _activeRental = r;
          _loadingRental = false;
        });
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    // A repair for a rental goes to its manager; without one there's nobody to send it to here.
    if (!_isDirect && _activeRental == null) {
      SalguriToast.warning(context, context.tr('svcNeedRental'));
      return;
    }

    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final services = ServicesRepository.instance;
      final categories = await services.categories();
      final typed = _category.text.trim().toLowerCase();
      final categoryId = widget.directVendor?.categoryId ??
          categories.where((c) => typed.isNotEmpty && c.name.toLowerCase().contains(typed)).firstOrNull?.id ??
          categories.first.id;
      final lease = _isDirect ? null : _activeRental?.lease;
      final position = (lease?.listingId == null ? null : await services.listingPosition(lease!.listingId!)) ??
          await services.currentPosition();
      if (position == null) throw StateError('Turn on location so providers near you get the request.');
      await services.request(
        categoryId: categoryId,
        title: _title.text.trim(),
        description: _description.text.trim().isEmpty ? null : _description.text.trim(),
        location: ServiceLocation(
          address: _activeRental?.address ?? _activeRental?.location ?? '',
          latitude: position.latitude,
          longitude: position.longitude,
        ),
        providerId: _isDirect ? widget.directVendor!.businessUserId : null,
        leaseId: lease?.id,
      );
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(context.tr('svcRequestSent'))));
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const MyServiceRequestsScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Text(context.tr('svcRequestService'), style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: _loadingRental
            ? Center(child: CircularProgressIndicator(color: AppColors.primary))
            : (!_isDirect && _activeRental == null)
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.r),
                      child: Text(
                        context.tr('svcNeedLeaseOrMarketplace'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14.sp, color: AppColors.textMuted),
                      ),
                    ),
                  )
                : Form(
                    key: _form,
                    child: ListView(
                      padding: EdgeInsets.all(20.r),
                      children: [
                        if (_isDirect) ...[
                          Container(
                            padding: EdgeInsets.all(14.r),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                            child: Text(
                              context.tr('svcRequestingFromA0', {'a0': widget.directVendor!.companyName}),
                              style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                            ),
                          ),
                          SizedBox(height: 16.h),
                        ] else ...[
                          Container(
                            padding: EdgeInsets.all(14.r),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                            child: Text(
                              context.tr('svcForYourPropertyA0', {'a0': _activeRental!.address}),
                              style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                            ),
                          ),
                          SizedBox(height: 16.h),
                        ],
                        Text(context.tr('svcCategory'), style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
                        SizedBox(height: 6.h),
                        TextFormField(
                          controller: _category,
                          decoration: InputDecoration(hintText: context.tr('svcEGPlumbingCleaningLandscaping')),
                        ),
                        SizedBox(height: 16.h),
                        Text(context.tr('svcTitle'), style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
                        SizedBox(height: 6.h),
                        TextFormField(
                          controller: _title,
                          decoration: InputDecoration(hintText: context.tr('svcEGLeakingKitchenFaucet')),
                          validator: (v) => (v == null || v.trim().isEmpty) ? context.tr('Required') : null,
                        ),
                        SizedBox(height: 16.h),
                        Text(context.tr('svcDescription'), style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
                        SizedBox(height: 6.h),
                        TextFormField(
                          controller: _description,
                          maxLines: 4,
                          decoration: InputDecoration(hintText: context.tr('svcDescribeWhatNeedsToBe')),
                        ),
                        SizedBox(height: 24.h),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _submitting ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              minimumSize: Size.fromHeight(52.h),
                              shape: const StadiumBorder(),
                              elevation: 0,
                            ),
                            child: _submitting
                                ? SizedBox(width: 22.w, height: 22.h, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(context.tr('svcSubmitRequest'), style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}
