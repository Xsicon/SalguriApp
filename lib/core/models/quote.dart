/// A provider's priced quote for a service request (`/me/quotes`).
/// [status]: sent, accepted, declined, withdrawn or expired.
class Quote {
  final String id;
  final String requestId;
  final String businessName;
  final String title;
  final List<({String title, int quantity, double unitPrice, double total})> lines;
  final double total;
  final String? message;
  final DateTime validUntil;
  final String status;

  const Quote({
    required this.id,
    required this.requestId,
    required this.businessName,
    required this.title,
    required this.lines,
    required this.total,
    required this.validUntil,
    required this.status,
    this.message,
  });

  bool get open => status == 'sent';

  factory Quote.fromApi(Map<String, dynamic> j) => Quote(
        id: j['id'] as String,
        requestId: j['request_id'] as String? ?? '',
        businessName: j['business_name'] as String? ?? '',
        title: j['title'] as String? ?? '',
        lines: [
          for (final l in j['lines'] as List? ?? const [])
            (
              title: (l as Map<String, dynamic>)['title'] as String? ?? '',
              quantity: (l['quantity'] as num?)?.toInt() ?? 1,
              unitPrice: (l['unit_price'] as num?)?.toDouble() ?? 0,
              total: (l['total'] as num?)?.toDouble() ?? 0,
            ),
        ],
        total: (j['total'] as num?)?.toDouble() ?? 0,
        message: j['message'] as String?,
        validUntil: DateTime.tryParse(j['valid_until'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        status: j['status'] as String? ?? 'sent',
      );
}
