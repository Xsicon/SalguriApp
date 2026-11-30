/// Rent month by month and payment receipts, as the API returns them
/// (`/me/leases/{id}/rent`, `/me/payment-receipts`). Salguri doesn't take
/// these payments: the tenant records what they paid and the business that
/// received it confirms it.
library;

DateTime? _date(Object? raw) => raw is String && raw.isNotEmpty ? DateTime.tryParse(raw)?.toLocal() : null;

/// One month of rent. [status]: paid, waiting (recorded, not yet
/// confirmed), due (within 7 days), overdue or upcoming.
class RentMonth {
  final String period; // yyyy-MM
  final DateTime dueDate;
  final double rent;
  final double paid;
  final double waiting;
  final String status;

  /// The month's invoice number (INV-2026-000123), once it has one.
  final String? invoiceNumber;

  const RentMonth({
    required this.period,
    required this.dueDate,
    required this.rent,
    required this.paid,
    required this.waiting,
    required this.status,
    this.invoiceNumber,
  });

  double get stillToPay => (rent - paid - waiting).clamp(0, double.infinity).toDouble();

  factory RentMonth.fromApi(Map<String, dynamic> j) => RentMonth(
        period: j['period'] as String,
        dueDate: _date(j['due_date']) ?? DateTime.now(),
        rent: (j['rent'] as num?)?.toDouble() ?? 0,
        paid: (j['paid'] as num?)?.toDouble() ?? 0,
        waiting: (j['waiting'] as num?)?.toDouble() ?? 0,
        status: j['status'] as String? ?? 'upcoming',
        invoiceNumber: j['invoice_number'] as String?,
      );
}

class RentLedger {
  final String leaseId;
  final String propertyTitle;
  final double monthlyRent;
  final String depositStatus;
  final List<RentMonth> months;

  const RentLedger({
    required this.leaseId,
    required this.propertyTitle,
    required this.monthlyRent,
    required this.depositStatus,
    required this.months,
  });

  /// The month to pay next: the first not paid or waiting, else the last.
  RentMonth? get nextToPay =>
      months.where((m) => m.status == 'overdue' || m.status == 'due' || m.status == 'upcoming').firstOrNull ??
      months.lastOrNull;

  /// This month, if the lease runs this month.
  RentMonth? get current {
    final now = DateTime.now();
    final period = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    return months.where((m) => m.period == period).firstOrNull;
  }

  factory RentLedger.fromApi(Map<String, dynamic> j) => RentLedger(
        leaseId: j['lease_id'] as String,
        propertyTitle: j['property_title'] as String? ?? '',
        monthlyRent: (j['monthly_rent'] as num?)?.toDouble() ?? 0,
        depositStatus: j['deposit_status'] as String? ?? 'unpaid',
        months: [for (final m in j['months'] as List? ?? const []) RentMonth.fromApi(m as Map<String, dynamic>)],
      );
}

/// A payment the tenant recorded (or the business recorded for them).
/// [kind]: rent, deposit or service; [status]: submitted, confirmed or
/// rejected (the server's accepted is read as confirmed).
class PaymentReceipt {
  final String id;
  final String kind;
  final String status;

  /// customer (recorded by the tenant) or business (recorded by the business).
  final String source;
  final String businessName;
  final String? leaseId;

  /// For a service payment: the request it was for.
  final String? serviceRequestId;
  final String? period;
  final double amount;
  final DateTime paidAt;
  final String recipient;
  final String? method;
  final String? reference;
  final String? note;
  final String? fileUrl;
  final String? rejectionReason;
  final DateTime createdAt;

  /// The invoice it pays, and its number.
  final String? invoiceId;
  final String? invoiceNumber;

  /// True while it waits on this phone to be sent (recorded offline).
  final bool queued;

  const PaymentReceipt({
    required this.id,
    required this.kind,
    required this.status,
    required this.source,
    required this.businessName,
    required this.amount,
    required this.paidAt,
    required this.recipient,
    required this.createdAt,
    this.leaseId,
    this.serviceRequestId,
    this.period,
    this.method,
    this.reference,
    this.note,
    this.fileUrl,
    this.rejectionReason,
    this.invoiceId,
    this.invoiceNumber,
    this.queued = false,
  });

  factory PaymentReceipt.fromApi(Map<String, dynamic> j) => PaymentReceipt(
        id: j['id'] as String,
        kind: j['kind'] as String? ?? 'rent',
        status: switch (j['status'] as String?) {
          'accepted' || 'confirmed' => 'confirmed',
          'rejected' => 'rejected',
          _ => 'submitted',
        },
        source: j['source'] as String? ?? 'customer',
        businessName: j['business_name'] as String? ?? '',
        leaseId: j['lease_id'] as String?,
        serviceRequestId: j['service_request_id'] as String?,
        period: j['period'] as String?,
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        paidAt: _date(j['paid_at']) ?? DateTime.now(),
        recipient: j['recipient'] as String? ?? '',
        method: j['method'] as String?,
        reference: j['reference'] as String?,
        note: j['note'] as String?,
        fileUrl: j['file_url'] as String?,
        rejectionReason: j['rejection_reason'] as String?,
        createdAt: _date(j['created_at']) ?? DateTime.now(),
        invoiceId: j['invoice_id'] as String?,
        invoiceNumber: j['invoice_number'] as String?,
      );

  /// A receipt still in the outbox, from the body it will be sent with.
  factory PaymentReceipt.queued(String id, Map<String, dynamic> body, DateTime createdAt) => PaymentReceipt(
        id: id,
        kind: body['kind'] as String? ?? 'rent',
        status: 'submitted',
        source: 'customer',
        businessName: '',
        leaseId: body['lease_id'] as String?,
        serviceRequestId: body['service_request_id'] as String?,
        period: body['period'] as String?,
        amount: (body['amount'] as num?)?.toDouble() ?? 0,
        paidAt: _date(body['paid_at']) ?? createdAt,
        recipient: body['recipient'] as String? ?? '',
        method: body['method'] as String?,
        reference: body['reference'] as String?,
        createdAt: createdAt,
        invoiceId: body['invoice_id'] as String?,
        queued: true,
      );
}
