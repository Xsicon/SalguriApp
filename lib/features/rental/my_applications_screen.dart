import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../core/constants/app_colors.dart';
import '../../core/models/document_template.dart';
import '../../core/utils/error_text.dart';
import '../../data/real_estate_repository.dart';
import 'package:salguri/core/l10n/app_localizations.dart';

/// Tenant's "My Applications" — every rental application this account has
/// submitted, across every property/owner, with its current review status.
class MyApplicationsScreen extends StatefulWidget {
  const MyApplicationsScreen({super.key});

  @override
  State<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends State<MyApplicationsScreen> {
  List<MyApplicationSummary>? _applications;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final applications = (await RealEstateRepository.instance.myApplications()).value;
      if (!mounted) return;
      setState(() {
        _applications = applications;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    }
  }

  Future<void> _withdraw(MyApplicationSummary application) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('withdrawQuestion')),
        content: Text(context.tr('withdrawBody', {'title': application.propertyTitle})),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(context.tr('cancel'))),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(context.tr('withdraw')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await RealEstateRepository.instance.withdraw(application.id);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorText(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('applicationsTitle'))),
      body: SafeArea(
        child: Builder(builder: (context) {
          final applications = _applications;
          if (applications == null && _error == null) {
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
          if (applications!.isEmpty) {
            return Center(child: Text(context.tr('noApplicationsYet')));
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 32.h),
              itemCount: applications.length,
              separatorBuilder: (context, index) => SizedBox(height: 10.h),
              itemBuilder: (context, i) => _ApplicationCard(
                application: applications[i],
                onWithdraw: () => _withdraw(applications[i]),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  final MyApplicationSummary application;
  final VoidCallback onWithdraw;
  const _ApplicationCard({required this.application, required this.onWithdraw});

  (String, Color) _statusStyle(BuildContext context) => switch (application.status) {
        'approved' => (context.tr('appApproved'), AppColors.success),
        'on_hold' => (context.tr('appOnHold'), AppColors.textSecondary),
        'incomplete' => (context.tr('appIncomplete'), AppColors.error),
        'withdrawn' => (context.tr('appWithdrawn'), AppColors.textMuted),
        'closed' => (context.tr('appPropertyTaken'), AppColors.textMuted),
        'rejected' => (context.tr('appNotAccepted'), AppColors.error),
        _ => (context.tr('appUnderReview'), AppColors.warning),
      };

  @override
  Widget build(BuildContext context) {
    final (label, color) = _statusStyle(context);
    final canWithdraw = application.status == 'under_review' ||
        application.status == 'on_hold' ||
        application.status == 'approved';
    final noteVisible = (application.status == 'incomplete' || application.status == 'on_hold' || application.status == 'rejected') &&
        (application.reviewerNotes ?? '').isNotEmpty;

    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  application.propertyTitle,
                  style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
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
          SizedBox(height: 4.h),
          Text(
            context.tr('submittedOn', {'date': _formatDate(application.submittedAt)}),
            style: TextStyle(fontSize: 12.sp, color: AppColors.textMuted),
          ),
          if (noteVisible) ...[
            SizedBox(height: 8.h),
            Text(
              application.reviewerNotes!,
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
                color: application.status == 'incomplete' || application.status == 'rejected' ? AppColors.error : AppColors.textSecondary,
              ),
            ),
          ],
          if (canWithdraw) ...[
            SizedBox(height: 12.h),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onWithdraw,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: BorderSide(color: AppColors.error),
                  shape: const StadiumBorder(),
                ),
                child: Text(context.tr('withdrawApplication')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime d) {
    return DateFormat.yMMMd().format(d);
  }
}
