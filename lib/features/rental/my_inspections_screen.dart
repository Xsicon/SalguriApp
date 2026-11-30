import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri/core/l10n/app_localizations.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/models/document_template.dart';
import '../../core/utils/error_text.dart';
import '../../data/real_estate_repository.dart';
import 'document_signing_screen.dart';

/// The tenant's inspections: seen from the moment they're scheduled, the
/// report once it's done, and signing when everyone signs off. Works
/// offline from the last copy.
class MyInspectionsScreen extends StatefulWidget {
  const MyInspectionsScreen({super.key});

  @override
  State<MyInspectionsScreen> createState() => _MyInspectionsScreenState();
}

class _MyInspectionsScreenState extends State<MyInspectionsScreen> {
  List<MyInspectionSummary>? _inspections;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final inspections = await RealEstateRepository.instance.myInspections();
      if (!mounted) return;
      setState(() {
        _inspections = inspections.value;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    }
  }

  Future<void> _sign(MyInspectionSummary inspection) async {
    final account = Salguri.instance.account;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DocumentSigningScreen(
          linkPath: RealEstateRepository.inspectionReportPath(inspection.id),
          signPath: RealEstateRepository.inspectionSignaturePath(inspection.id),
          signerRole: 'tenant',
          signerDisplayName: account?.fullName ?? account?.email ?? '',
        ),
      ),
    );
    await _load();
  }

  Future<void> _openReport(MyInspectionSummary inspection) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final document = await RealEstateRepository.instance.document(RealEstateRepository.inspectionReportPath(inspection.id));
      await launchUrl(Uri.parse(document.url), mode: LaunchMode.externalApplication);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('myInspections'))),
      body: SafeArea(
        child: Builder(builder: (context) {
          final inspections = _inspections;
          if (inspections == null && _error == null) {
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
          if (inspections!.isEmpty) {
            return Center(child: Text(context.tr('noInspectionsYet')));
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 32.h),
              itemCount: inspections.length,
              separatorBuilder: (_, _) => SizedBox(height: 10.h),
              itemBuilder: (_, i) => _InspectionCard(
                inspection: inspections[i],
                onSign: () => _sign(inspections[i]),
                onReport: () => _openReport(inspections[i]),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _InspectionCard extends StatelessWidget {
  final MyInspectionSummary inspection;
  final VoidCallback onSign;
  final VoidCallback onReport;
  const _InspectionCard({required this.inspection, required this.onSign, required this.onReport});

  (String, Color) _statusStyle(BuildContext context) => switch (inspection.status) {
        'published' || 'report_ready' => (context.tr('inspectionReportReady'), AppColors.success),
        'in_progress' => (context.tr('inspectionInProgress'), AppColors.warning),
        'signature_required' => (context.tr('inspectionSignatureRequired'), AppColors.warning),
        'signed' => (context.tr('inspectionSigned'), AppColors.success),
        'archived' => (context.tr('inspectionArchived'), AppColors.textMuted),
        _ => (context.tr('inspectionScheduled'), AppColors.textSecondary),
      };

  @override
  Widget build(BuildContext context) {
    final (label, color) = _statusStyle(context);
    final toSign = inspection.status == 'signature_required';
    // The report shows once management published it (before that the
    // server says in_progress, even when the report is written).
    final hasReport = inspection.hasReport && const {'published', 'signed', 'archived'}.contains(inspection.status);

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      inspection.title.isEmpty ? inspection.propertyTitle : inspection.title,
                      style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                    SizedBox(height: 3.h),
                    Text(
                      [
                        if (inspection.propertyTitle.isNotEmpty) inspection.propertyTitle,
                        if (inspection.scheduledAt case final at?) DateFormat.yMMMd().add_jm().format(at),
                      ].join(' · '),
                      style: TextStyle(fontSize: 12.sp, color: AppColors.textMuted),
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
          if (toSign) ...[
            SizedBox(height: 12.h),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onSign,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                child: Text(context.tr('viewAndSign')),
              ),
            ),
          ] else if (hasReport) ...[
            SizedBox(height: 12.h),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onReport,
                icon: Icon(inspection.sealed ? Icons.verified_outlined : Icons.description_outlined, size: 18.r),
                label: Text(context.tr(inspection.sealed ? 'viewSealedReport' : 'viewReport')),
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
