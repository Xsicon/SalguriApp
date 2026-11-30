/// A customer's invoices (`/me/invoices`): rent, deposits and services.
/// Salguri never takes the money: the customer pays the business outside
/// Salguri and uploads a receipt against the invoice; the business accepts
/// or rejects it. Accepted receipts covering the total make it paid.
library;

DateTime? _date(Object? raw) => raw is String && raw.isNotEmpty ? DateTime.tryParse(raw)?.toLocal() : null;

double _money(Object? raw) => (raw as num?)?.toDouble() ?? 0;

class InvoiceLine {
  final String description;
  final int quantity;
  final double unitPrice;
  final double amount;

  const InvoiceLine({required this.description, required this.quantity, required this.unitPrice, required this.amount});

  factory InvoiceLine.fromApi(Map<String, dynamic> j) => InvoiceLine(
        description: j['description'] as String? ?? '',
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        unitPrice: _money(j['unit_price']),
        amount: _money(j['amount']),
      );
}

class Invoice {
  final String id;

  /// Per issuing business, e.g. INV-2026-000123.
  final String number;

  /// rent | deposit | service
  final String kind;

  /// draft | sent | proof_uploaded | overdue | paid | cancelled. Anything
  /// unknown is read as sent (waiting), never as paid.
  final String status;
  final String issuerName;
  final String? issuerPhone;
  final String? issuerBusinessId;
  final String? propertyTitle;
  final String? leaseId;
  final String? serviceRequestId;
  final String title;
  final List<InvoiceLine> lines;
  final double subtotal;
  final double? tax;
  final double total;
  final String currency;

  /// Accepted receipts so far, and receipts waiting for the business.
  final double paid;
  final double pending;
  final DateTime issueDate;
  final DateTime dueDate;

  /// For rent: the month, yyyy-MM.
  final String? period;

  /// Why it was cancelled.
  final String? statusReason;
  final String? note;
  final DateTime? paidAt;

  const Invoice({
    required this.id,
    required this.number,
    required this.kind,
    required this.status,
    required this.issuerName,
    required this.title,
    required this.lines,
    required this.subtotal,
    required this.total,
    required this.currency,
    required this.paid,
    required this.pending,
    required this.issueDate,
    required this.dueDate,
    this.issuerPhone,
    this.issuerBusinessId,
    this.propertyTitle,
    this.leaseId,
    this.serviceRequestId,
    this.tax,
    this.period,
    this.statusReason,
    this.note,
    this.paidAt,
  });

  static const _known = {'draft', 'sent', 'proof_uploaded', 'overdue', 'paid', 'cancelled'};

  factory Invoice.fromApi(Map<String, dynamic> j) {
    final status = j['status'] as String? ?? 'sent';
    return Invoice(
      id: j['id'] as String,
      number: j['number'] as String? ?? '',
      kind: j['kind'] as String? ?? 'service',
      status: _known.contains(status) ? status : 'sent',
      issuerName: j['issuer_name'] as String? ?? '',
      issuerPhone: j['issuer_phone'] as String?,
      issuerBusinessId: j['issuer_business_id'] as String?,
      propertyTitle: j['property_title'] as String?,
      leaseId: j['lease_id'] as String?,
      serviceRequestId: j['service_request_id'] as String?,
      title: j['title'] as String? ?? '',
      lines: [for (final l in j['lines'] as List? ?? const []) InvoiceLine.fromApi(l as Map<String, dynamic>)],
      subtotal: _money(j['subtotal']),
      tax: (j['tax'] as num?)?.toDouble(),
      total: _money(j['total']),
      currency: j['currency'] as String? ?? 'USD',
      paid: _money(j['paid']),
      pending: _money(j['pending']),
      issueDate: _date(j['issue_date']) ?? DateTime.now(),
      dueDate: _date(j['due_date']) ?? DateTime.now(),
      period: j['period'] as String?,
      statusReason: j['status_reason'] as String?,
      note: j['note'] as String?,
      paidAt: _date(j['paid_at']),
    );
  }

  /// A receipt can be uploaded against it.
  bool get payable => status == 'sent' || status == 'proof_uploaded' || status == 'overdue';

  /// What is left once accepted and waiting receipts are counted.
  double get stillToPay => (total - paid - pending).clamp(0, double.infinity).toDouble();

  bool get overdue => status == 'overdue';
}
