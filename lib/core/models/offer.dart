/// A customer's offer on a listing (`/me/offers`). Salguri never handles
/// the money: an offer is a record of what was offered and agreed.
library;

DateTime? _date(Object? raw) => raw is String && raw.isNotEmpty ? DateTime.tryParse(raw)?.toLocal() : null;

/// One amount in the back and forth: [side] buyer or business.
class OfferCounter {
  final String side;
  final double amount;
  final String? note;
  final DateTime at;

  const OfferCounter({required this.side, required this.amount, required this.at, this.note});

  factory OfferCounter.fromApi(Map<String, dynamic> j) => OfferCounter(
        side: j['side'] as String? ?? 'business',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String?,
        at: _date(j['at']) ?? DateTime.now(),
      );
}

class Offer {
  final String id;
  final String listingId;
  final String listingTitle;
  final String businessName;

  /// sale or rent.
  final String kind;

  /// The amount on the table now, and what the buyer first offered.
  final double amount;
  final double firstAmount;
  final String? conditions;

  /// cash | mortgage | other
  final String financing;
  final DateTime expiresAt;

  /// submitted (waiting for the business) | countered (waiting for you) |
  /// accepted | rejected | withdrawn | expired. Unknown is read as submitted.
  final String status;
  final String? statusReason;
  final List<OfferCounter> counters;
  final String? dealId;
  final DateTime createdAt;

  /// True while it waits on this phone to be sent (made offline).
  final bool queued;

  const Offer({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.businessName,
    required this.kind,
    required this.amount,
    required this.firstAmount,
    required this.financing,
    required this.expiresAt,
    required this.status,
    required this.counters,
    required this.createdAt,
    this.conditions,
    this.statusReason,
    this.dealId,
    this.queued = false,
  });

  static const _known = {'submitted', 'countered', 'accepted', 'rejected', 'withdrawn', 'expired'};

  factory Offer.fromApi(Map<String, dynamic> j) {
    final status = j['status'] as String? ?? 'submitted';
    return Offer(
      id: j['id'] as String,
      listingId: j['listing_id'] as String? ?? '',
      listingTitle: j['listing_title'] as String? ?? '',
      businessName: j['business_name'] as String? ?? '',
      kind: j['kind'] as String? ?? 'sale',
      amount: (j['amount'] as num?)?.toDouble() ?? 0,
      firstAmount: (j['first_amount'] as num?)?.toDouble() ?? 0,
      conditions: j['conditions'] as String?,
      financing: j['financing'] as String? ?? 'other',
      expiresAt: _date(j['expires_at']) ?? DateTime.now(),
      status: _known.contains(status) ? status : 'submitted',
      statusReason: j['status_reason'] as String?,
      counters: [for (final c in j['counters'] as List? ?? const []) OfferCounter.fromApi(c as Map<String, dynamic>)],
      dealId: j['deal_id'] as String?,
      createdAt: _date(j['created_at']) ?? DateTime.now(),
    );
  }

  /// An offer still in the outbox, from the body it will be sent with.
  factory Offer.queued(String id, Map<String, dynamic> body, String title, DateTime createdAt) => Offer(
        id: id,
        listingId: body['listing_id'] as String? ?? '',
        listingTitle: title,
        businessName: '',
        kind: 'sale',
        amount: (body['amount'] as num?)?.toDouble() ?? 0,
        firstAmount: (body['amount'] as num?)?.toDouble() ?? 0,
        conditions: body['conditions'] as String?,
        financing: body['financing'] as String? ?? 'other',
        expiresAt: createdAt.add(const Duration(days: 14)),
        status: 'submitted',
        counters: const [],
        createdAt: createdAt,
        queued: true,
      );

  bool get open => status == 'submitted' || status == 'countered';

  /// The business answered with another amount: the customer's turn.
  bool get waitingForYou => status == 'countered';
}
