import 'document_template.dart';
import 'payments.dart';

/// The tenant's current rental. From the API it is their signed lease and
/// where its rent stands ([Rental.fromLease]).
class Rental {
  final String id;
  final String userId;
  final String? propertyId;
  final String address;
  final String location;
  final double monthlyRent;
  final DateTime nextDueDate;
  final bool isPaid;
  final String leaseStatus;
  final int beds;
  final double baths;
  final int sqft;
  final DateTime? leaseStart;
  final DateTime? leaseEnd;
  final String leaseTerm;
  final double securityDeposit;
  final String imageUrl;

  /// This month's rent: paid, waiting (recorded, not confirmed yet), due,
  /// overdue or upcoming.
  final String rentStatus;

  /// The business it's rented from.
  final String? businessId;

  /// The lease behind it, when it comes from the API.
  final MyLeaseSummary? lease;

  const Rental({
    required this.id,
    required this.userId,
    this.propertyId,
    required this.address,
    required this.location,
    required this.monthlyRent,
    required this.nextDueDate,
    required this.isPaid,
    this.leaseStatus = 'active',
    this.beds = 0,
    this.baths = 0,
    this.sqft = 0,
    this.leaseStart,
    this.leaseEnd,
    this.leaseTerm = '12 Months (Fixed)',
    this.securityDeposit = 0,
    this.imageUrl = '',
    this.rentStatus = 'upcoming',
    this.businessId,
    this.lease,
  });

  Rental copyWith({bool? isPaid}) {
    return Rental(
      id: id,
      userId: userId,
      propertyId: propertyId,
      address: address,
      location: location,
      monthlyRent: monthlyRent,
      nextDueDate: nextDueDate,
      isPaid: isPaid ?? this.isPaid,
      leaseStatus: leaseStatus,
      beds: beds,
      baths: baths,
      sqft: sqft,
      leaseStart: leaseStart,
      leaseEnd: leaseEnd,
      leaseTerm: leaseTerm,
      securityDeposit: securityDeposit,
      imageUrl: imageUrl,
      rentStatus: rentStatus,
      businessId: businessId,
      lease: lease,
    );
  }

  /// From the signed lease and, when it could be loaded, its rent ledger.
  factory Rental.fromLease(MyLeaseSummary lease, RentLedger? ledger) {
    final next = ledger?.nextToPay;
    final current = ledger?.current;
    // A paid month never hides an older one still owed.
    final behind = ledger?.months.any((m) => m.status == 'overdue') ?? false;
    final months = lease.startDate != null && lease.endDate != null
        ? ((lease.endDate!.year - lease.startDate!.year) * 12 + lease.endDate!.month - lease.startDate!.month).clamp(1, 1200)
        : null;
    return Rental(
      id: lease.id,
      userId: lease.tenantUid,
      propertyId: lease.listingId,
      address: lease.unitLabel.isEmpty ? lease.propertyTitle : '${lease.propertyTitle} — ${lease.unitLabel}',
      location: lease.propertyAddress,
      monthlyRent: lease.monthlyRent,
      nextDueDate: next?.dueDate ?? lease.startDate ?? DateTime.now(),
      isPaid: current?.status == 'paid' && !behind,
      leaseStatus: lease.status,
      leaseStart: lease.startDate,
      leaseEnd: lease.endDate,
      leaseTerm: months == null ? '—' : '$months',
      securityDeposit: lease.depositAmount ?? 0,
      rentStatus: behind ? 'overdue' : current?.status ?? next?.status ?? 'upcoming',
      businessId: lease.businessId,
      lease: lease,
    );
  }

  factory Rental.fromJson(Map<String, dynamic> json) {
    return Rental(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      propertyId: json['property_id'] as String?,
      address: json['address'] as String,
      location: json['location'] as String,
      monthlyRent: (json['monthly_rent'] as num).toDouble(),
      nextDueDate: DateTime.parse(json['next_due_date'] as String),
      isPaid: json['is_paid'] as bool? ?? false,
      leaseStatus: json['lease_status'] as String? ?? 'unavailable',
      beds: json['beds'] as int? ?? 0,
      baths: (json['baths'] as num?)?.toDouble() ?? 0,
      sqft: json['sqft'] as int? ?? 0,
      leaseStart: json['lease_start'] != null
          ? DateTime.parse(json['lease_start'] as String)
          : null,
      leaseEnd: json['lease_end'] != null
          ? DateTime.parse(json['lease_end'] as String)
          : null,
      leaseTerm: json['lease_term'] as String? ?? '12 Months (Fixed)',
      securityDeposit: (json['security_deposit'] as num?)?.toDouble() ?? 0,
      imageUrl: json['image_url'] as String? ?? '',
    );
  }
}
