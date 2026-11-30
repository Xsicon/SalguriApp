import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/payments.dart';
import '../../core/models/rental.dart';
import '../../core/utils/error_text.dart';
import '../../data/payments_repository.dart';
import '../../data/real_estate_repository.dart';
import '../rental/my_rental_screen.dart';

/// The properties this customer rents or has rented, each with its status.
/// A lease still to be signed isn't a rented property yet. Works offline
/// from this device's copy; tapping one opens its lease, payments and repairs.
class MyPropertiesScreen extends StatefulWidget {
  const MyPropertiesScreen({super.key});

  @override
  State<MyPropertiesScreen> createState() => _MyPropertiesScreenState();
}

class _MyPropertiesScreenState extends State<MyPropertiesScreen> {
  List<Rental>? _rentals;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final leases = await RealEstateRepository.instance.myLeases();
      final rented = leases.value.where((l) => l.status != 'pending_signature');
      final rentals = await Future.wait(rented.map((lease) async {
        RentLedger? ledger;
        if (lease.status == 'signed') {
          try {
            ledger = await PaymentsRepository.instance.rent(lease.id);
          } catch (_) {
            // Never opened before, and offline: the property still shows.
          }
        }
        return Rental.fromLease(lease, ledger);
      }));
      if (!mounted) return;
      setState(() {
        _rentals = rentals.where(_isCurrent).toList() + rentals.where((r) => !_isCurrent(r)).toList();
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    }
  }

  bool _isCurrent(Rental rental) => rental.leaseStatus == 'signed';

  Future<void> _open(Rental rental) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MyRentalScreen(rental: rental)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rentals = _rentals;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('myProperties'))),
      body: SafeArea(
        child: Builder(builder: (context) {
          if (rentals == null && _error == null) return const Center(child: CircularProgressIndicator());
          if (rentals == null) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.r),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    SizedBox(height: 12.h),
                    TextButton(onPressed: _load, child: Text(context.tr('retry'))),
                  ],
                ),
              ),
            );
          }
          if (rentals.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.r),
                child: Text(context.tr('myPropertiesEmpty'), textAlign: TextAlign.center),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 32.h),
              itemCount: rentals.length,
              separatorBuilder: (_, _) => SizedBox(height: 12.h),
              itemBuilder: (context, i) => _PropertyCard(
                rental: rentals[i],
                current: _isCurrent(rentals[i]),
                onTap: () => _open(rentals[i]),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _PropertyCard extends StatelessWidget {
  const _PropertyCard({required this.rental, required this.current, required this.onTap});

  final Rental rental;
  final bool current;
  final VoidCallback onTap;

  (String, Color) _status(BuildContext context) {
    if (!current) return (context.tr('rentedBefore'), AppColors.textMuted);
    return switch (rental.rentStatus) {
      'paid' => (context.tr('rentStatus_paid'), AppColors.success),
      'waiting' => (context.tr('rentStatus_waiting'), AppColors.primary),
      'due' => (context.tr('rentStatus_due'), AppColors.warning),
      'overdue' => (context.tr('rentStatus_overdue'), AppColors.error),
      _ => (context.tr('rentStatus_upcoming'), AppColors.textMuted),
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, color) = _status(context);
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(14.r),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(12.r),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10.r),
                child: SizedBox(
                  width: 64.r,
                  height: 64.r,
                  child: rental.imageUrl.isEmpty
                      ? ColoredBox(
                          color: cs.surfaceContainerHighest,
                          child: Icon(Icons.home_work_outlined, color: cs.onSurfaceVariant),
                        )
                      : CachedNetworkImage(imageUrl: rental.imageUrl, fit: BoxFit.cover),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rental.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700)),
                    if (rental.location.isNotEmpty) ...[
                      SizedBox(height: 2.h),
                      Text(rental.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
                    ],
                    SizedBox(height: 8.h),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr('myPropertyRent', {'amount': '\$${rental.monthlyRent.toStringAsFixed(0)}'}),
                            style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(label, style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: color)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
