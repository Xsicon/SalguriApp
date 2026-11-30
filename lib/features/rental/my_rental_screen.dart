import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../data/services_repository.dart';
import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/maintenance_request.dart';
import '../../core/models/payments.dart';
import '../../core/models/rental.dart';
import '../../data/payments_repository.dart';
import '../services/service_request_screen.dart';
import 'my_inspections_screen.dart';
import 'my_leases_screen.dart';
import 'pay_rent_screen.dart';

class MyRentalScreen extends StatefulWidget {
  final Rental rental;

  const MyRentalScreen({super.key, required this.rental});

  @override
  State<MyRentalScreen> createState() => _MyRentalScreenState();
}

class _MyRentalScreenState extends State<MyRentalScreen> {
  List<MaintenanceRequest> _maintenanceRequests = [];
  RentLedger? _ledger;
  List<PaymentReceipt> _receipts = const [];
  bool _isLoading = true;
  late Rental _rental;

  Rental get rental => _rental;

  @override
  void initState() {
    super.initState();
    _rental = widget.rental;
    _loadRentalDetails();
  }

  bool get _isDemoRental => rental.id == 'demo';

  Future<void> _loadRentalDetails() async {
    // Nothing to load for the demo rental (not a real lease)
    if (_isDemoRental) {
      setState(() => _isLoading = false);
      return;
    }
    setState(() => _isLoading = true);
    final payments = PaymentsRepository.instance;
    try {
      final ledger = await payments.rent(rental.id);
      final receipts = await payments.receipts(leaseId: rental.id);
      if (!mounted) return;
      setState(() {
        _ledger = ledger;
        _receipts = receipts;
        if (rental.lease case final lease?) _rental = Rental.fromLease(lease, ledger);
      });
    } catch (e) {
      debugPrint('Error loading rent: $e');
    }
    try {
      final requests = await ServicesRepository.instance.repairsFor(rental.id);
      if (mounted) setState(() => _maintenanceRequests = requests);
    } catch (e) {
      debugPrint('Error loading repairs: $e');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _recordPayment({String kind = 'rent'}) async {
    final recorded = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PayRentScreen(rental: rental, kind: kind)),
    );
    if (recorded == true && mounted) await _loadRentalDetails();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context, cs, l),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: AppColors.primary))
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: _loadRentalDetails,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildPropertyHero(cs, l),
                            _buildRentStatusCard(cs, l),
                            _buildRentMonths(cs, l),
                            _buildReceipts(cs, l),
                            _buildQuickInfoGrid(cs, l),
                            _buildLeaseSummary(cs, l),
                            _buildInspectionsLink(context, cs),
                            _buildMaintenance(context, cs, l),
                            SizedBox(height: 16.h),
                            _buildCancelRental(cs, l),
                            SizedBox(height: 32.h),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Header ----------

  Widget _buildHeader(BuildContext context, ColorScheme cs, AppLocalizations l) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 4.h),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.arrow_back, color: cs.onSurface),
          ),
          Expanded(
            child: Text(
              l.tr('myRental'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 18.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Property Hero ----------

  Widget _buildPropertyHero(ColorScheme cs, AppLocalizations l) {
    final imageUrl = rental.imageUrl.isNotEmpty
        ? rental.imageUrl
        : 'https://images.unsplash.com/photo-1545324418-cc1a3fa10c00?w=800';

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 0.h),
      child: Container(
        height: 220.h,
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16.r),
          boxShadow: [
            BoxShadow(
              color: cs.shadow.withValues(alpha: 0.1),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(image: CachedNetworkImageProvider(imageUrl),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                color: cs.surfaceContainerHighest,
                child: Center(
                  child:
                      Icon(Icons.apartment, color: cs.outline, size: 48.r),
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                  stops: [0.3, 1.0],
                ),
              ),
            ),
            Positioned(
              top: 14.h,
              right: 14.w,
              child: Container(
                padding:
                    EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Text(
                  '${rental.leaseStatus.toUpperCase()} ${l.tr('lease')}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 16.h,
              left: 16.w,
              right: 16.w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rental.address,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Row(
                    children: [
                      Icon(Icons.location_on,
                          color: Colors.white70, size: 14.r),
                      SizedBox(width: 4.w),
                      Text(
                        rental.location,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13.sp,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Rent Status Card ----------

  Widget _buildRentStatusCard(ColorScheme cs, AppLocalizations l) {
    final dueFormatted =
        DateFormat('MMM d, yyyy').format(rental.nextDueDate);
    final dueLabel = l.tr('rentStatus_${rental.rentStatus}').toUpperCase();

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 0.h),
      child: Container(
        padding: EdgeInsets.all(20.r),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(16.r),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.tr('rentStatus'),
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      '\$${rental.monthlyRent.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6.r),
                  ),
                  child: Text(
                    dueLabel,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),
            Row(
              children: [
                Icon(Icons.calendar_today,
                    color: Colors.white70, size: 16.r),
                SizedBox(width: 8.w),
                Text(
                  '${l.tr('due')} $dueFormatted',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14.sp,
                  ),
                ),
              ],
            ),
            SizedBox(height: 16.h),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('record-rent'),
                onPressed: _recordPayment,
                icon: Icon(Icons.receipt_long_outlined, size: 20.r),
                label: Text(l.tr('recordPayment')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                  elevation: 0,
                  padding: EdgeInsets.symmetric(vertical: 14.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  textStyle: GoogleFonts.poppins(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Rent month by month ----------

  (String, Color) _statusStyle(AppLocalizations l, String status) => switch (status) {
        'paid' => (l.tr('rentStatus_paid'), AppColors.success),
        'waiting' => (l.tr('rentStatus_waiting'), AppColors.primary),
        'due' => (l.tr('rentStatus_due'), AppColors.warning),
        'overdue' => (l.tr('rentStatus_overdue'), AppColors.error),
        _ => (l.tr('rentStatus_upcoming'), AppColors.textMuted),
      };

  Widget _sectionTitle(ColorScheme cs, String title) => Padding(
        padding: EdgeInsets.only(bottom: 10.h),
        child: Text(title, style: TextStyle(color: cs.onSurface, fontSize: 18.sp, fontWeight: FontWeight.w700)),
      );

  Widget _buildRentMonths(ColorScheme cs, AppLocalizations l) {
    final months = [...?_ledger?.months.reversed];
    if (months.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 20.h, 16.w, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(cs, l.tr('rentByMonth')),
          Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: Column(
              children: [
                for (final m in months.take(12))
                  ListTile(
                    dense: true,
                    title: Text(DateFormat.yMMMM().format(DateTime.parse('${m.period}-01'))),
                    subtitle: Text([
                      l.tr('rentMonthLine', {
                        'due': DateFormat.yMMMd().format(m.dueDate),
                        'paid': m.paid.toStringAsFixed(0),
                        'rent': m.rent.toStringAsFixed(0),
                      }),
                      if ((m.invoiceNumber ?? '').isNotEmpty) m.invoiceNumber!,
                    ].join(' · ')),
                    trailing: Builder(builder: (_) {
                      final (label, color) = _statusStyle(l, m.status);
                      return Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.sp));
                    }),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceipts(ColorScheme cs, AppLocalizations l) {
    final lease = rental.lease;
    final depositOpen = lease != null && (lease.depositAmount ?? 0) > 0 && lease.depositStatus != 'paid';
    final depositRecorded = _receipts.any((r) => r.kind == 'deposit' && r.status == 'submitted');
    if (_receipts.isEmpty && !depositOpen) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 20.h, 16.w, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(cs, l.tr('myPayments')),
          for (final r in _receipts)
            Container(
              margin: EdgeInsets.only(bottom: 8.h),
              padding: EdgeInsets.all(12.r),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(r.queued ? Icons.cloud_upload_outlined : Icons.receipt_long_outlined, color: AppColors.primary, size: 20.r),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '\$${r.amount.toStringAsFixed(r.amount == r.amount.roundToDouble() ? 0 : 2)} · '
                          '${r.kind == 'deposit' ? l.tr('securityDeposit') : (r.period == null ? l.tr('rent') : DateFormat.yMMMM().format(DateTime.parse('${r.period}-01')))}',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.sp),
                        ),
                        Text(
                          [DateFormat.yMMMd().format(r.paidAt), if (r.method != null) r.method!, r.recipient].join(' · '),
                          style: TextStyle(fontSize: 12.sp, color: cs.outline),
                        ),
                        if (r.status == 'rejected' && (r.rejectionReason ?? '').isNotEmpty)
                          Text(r.rejectionReason!, style: TextStyle(fontSize: 12.sp, color: AppColors.error)),
                      ],
                    ),
                  ),
                  Text(
                    r.queued ? l.tr('receipt_queued') : l.tr('receipt_${r.status}'),
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                      color: switch (r.status) {
                        'confirmed' => AppColors.success,
                        'rejected' => AppColors.error,
                        _ => AppColors.primary,
                      },
                    ),
                  ),
                ],
              ),
            ),
          if (depositOpen && !depositRecorded)
            OutlinedButton.icon(
              onPressed: () => _recordPayment(kind: 'deposit'),
              icon: const Icon(Icons.savings_outlined),
              label: Text(l.tr('submitDeposit')),
            ),
        ],
      ),
    );
  }

  // ---------- Quick Info Grid ----------

  Widget _buildQuickInfoGrid(ColorScheme cs, AppLocalizations l) {
    final bedsLabel = rental.beds > 0 ? '${rental.beds} Beds' : '--';
    final bathsLabel = rental.baths > 0
        ? '${rental.baths % 1 == 0 ? rental.baths.toInt() : rental.baths} Baths'
        : '--';
    final sqftLabel = rental.sqft > 0
        ? NumberFormat('#,###').format(rental.sqft)
        : '--';

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 0.h),
      child: Row(
        children: [
          _buildInfoTile(cs, Icons.bed_outlined, bedsLabel, l.tr('rooms')),
          SizedBox(width: 10.w),
          _buildInfoTile(cs, Icons.bathtub_outlined, bathsLabel, l.tr('toilets')),
          SizedBox(width: 10.w),
          _buildInfoTile(cs, Icons.square_foot_outlined, sqftLabel, l.tr('sqFt')),
        ],
      ),
    );
  }

  Widget _buildInfoTile(
      ColorScheme cs, IconData icon, String value, String label) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 16.h),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.1)),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.primary, size: 24.r),
            SizedBox(height: 8.h),
            Text(
              value,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 14.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 2.h),
            Text(
              label,
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontSize: 10.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Lease Summary ----------

  Widget _buildLeaseSummary(ColorScheme cs, AppLocalizations l) {
    final dateFormat = DateFormat('MMM dd, yyyy');
    final startDate = rental.leaseStart != null
        ? dateFormat.format(rental.leaseStart!)
        : '--';
    final endDate = rental.leaseEnd != null
        ? dateFormat.format(rental.leaseEnd!)
        : '--';
    final depositLabel = rental.securityDeposit > 0
        ? '\$${rental.securityDeposit.toStringAsFixed(2)}'
        : '\$${rental.monthlyRent.toStringAsFixed(2)}';

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 20.h, 16.w, 0.h),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l.tr('leaseSummary'),
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MyLeasesScreen()),
                ),
                child: Text(
                  l.tr('viewAll'),
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Container(
            padding: EdgeInsets.all(16.r),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.05)),
            ),
            child: Column(
              children: [
                _buildLeaseRow(cs, l.tr('leaseTerm'), int.tryParse(rental.leaseTerm) == null ? rental.leaseTerm : l.tr('nMonths', {'n': rental.leaseTerm})),
                _leaseRowDivider(cs),
                _buildLeaseRow(cs, l.tr('startDate'), startDate),
                _leaseRowDivider(cs),
                _buildLeaseRow(cs, l.tr('endDate'), endDate),
                _leaseRowDivider(cs),
                _buildLeaseRow(cs, l.tr('securityDeposit'), depositLabel),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaseRow(ColorScheme cs, String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 10.h),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 14.sp,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 14.sp,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _leaseRowDivider(ColorScheme cs) {
    return Divider(
        height: 1.h, color: cs.outlineVariant.withValues(alpha: 0.3));
  }

  // ---------- Inspections ----------

  Widget _buildInspectionsLink(BuildContext context, ColorScheme cs) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 0.h),
      child: InkWell(
        borderRadius: BorderRadius.circular(14.r),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const MyInspectionsScreen()),
        ),
        child: Container(
          padding: EdgeInsets.all(16.r),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.05)),
          ),
          child: Row(
            children: [
              Icon(Icons.fact_check_outlined, color: AppColors.primary, size: 22.r),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('Inspections'),
                        style: TextStyle(color: cs.onSurface, fontSize: 15.sp, fontWeight: FontWeight.w700)),
                    SizedBox(height: 2.h),
                    Text(context.tr('Reports and sign-off requests for your unit'),
                        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.sp)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Maintenance ----------

  IconData _categoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'plumbing':
        return Icons.plumbing;
      case 'electrical':
        return Icons.electrical_services;
      case 'hvac':
        return Icons.ac_unit;
      default:
        return Icons.build_outlined;
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'in_progress':
        return const Color(0xFFD97706);
      case 'resolved':
        return const Color(0xFF16A34A);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  Color _statusBgColor(String status) {
    switch (status.toLowerCase()) {
      case 'in_progress':
        return const Color(0xFFFEF3C7);
      case 'resolved':
        return const Color(0xFFDCFCE7);
      default:
        return const Color(0xFFEEF2FF);
    }
  }

  Widget _buildMaintenance(BuildContext context, ColorScheme cs, AppLocalizations l) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 20.h, 16.w, 0.h),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l.tr('maintenance'),
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
              GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ServiceRequestScreen(rental: rental),
                    ),
                  );
                },
                child: Row(
                  children: [
                    Icon(Icons.add, color: AppColors.primary, size: 18.r),
                    SizedBox(width: 4.w),
                    Text(
                      l.tr('newRequest'),
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          if (_maintenanceRequests.isEmpty)
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(24.r),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.05)),
              ),
              child: Column(
                children: [
                  Icon(Icons.check_circle_outline,
                      color: cs.outline, size: 36.r),
                  SizedBox(height: 8.h),
                  Text(
                    l.tr('noMaintenanceRequests'),
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 14.sp,
                    ),
                  ),
                ],
              ),
            )
          else
            ..._maintenanceRequests.map((req) {
              final dateFormat = DateFormat('MMM dd, yyyy');
              final dateLabel = req.status == 'resolved' && req.resolvedAt != null
                  ? 'Resolved on ${dateFormat.format(req.resolvedAt!)}'
                  : 'Reported on ${dateFormat.format(req.reportedAt)}';
              final statusLabel = req.status.toUpperCase().replaceAll('_', ' ');
              final sColor = _statusColor(req.status);
              final sBgColor = _statusBgColor(req.status);
              final catIcon = _categoryIcon(req.category);
              final catBgColor = _statusBgColor(req.status);
              final catIconColor = _statusColor(req.status);

              return Padding(
                padding: EdgeInsets.only(bottom: 10.h),
                child: Container(
                  padding: EdgeInsets.all(14.r),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.05)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48.w,
                        height: 48.h,
                        decoration: BoxDecoration(
                          color: catBgColor,
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        child: Icon(catIcon, color: catIconColor, size: 24.r),
                      ),
                      SizedBox(width: 14.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    req.title,
                                    style: TextStyle(
                                      color: cs.onSurface,
                                      fontSize: 14.sp,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 8.w, vertical: 3.h),
                                  decoration: BoxDecoration(
                                    color: sBgColor,
                                    borderRadius: BorderRadius.circular(4.r),
                                  ),
                                  child: Text(
                                    statusLabel,
                                    style: TextStyle(
                                      color: sColor,
                                      fontSize: 10.sp,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 4.h),
                            Text(
                              dateLabel,
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 12.sp,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // ---------- Ending the lease ----------

  Widget _buildCancelRental(ColorScheme cs, AppLocalizations l) {
    final lease = rental.lease;
    if (lease == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MyLeaseScreen(lease: lease)));
            if (mounted) await _loadRentalDetails();
          },
          icon: Icon(Icons.event_busy_outlined, size: 18.r),
          label: Text(l.tr('askToEndEarly')),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: const BorderSide(color: AppColors.error),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
            padding: EdgeInsets.symmetric(vertical: 14.h),
            textStyle: GoogleFonts.poppins(
              fontSize: 14.sp,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
