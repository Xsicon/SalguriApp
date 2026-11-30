import 'package:salguri_core/salguri_core.dart';

import '../core/models/offer.dart';

/// The customer's offers on listings. Making an offer and countering go
/// through the outbox (sent once, by idempotency key, when back online);
/// accepting the business's counter and withdrawing need the connection,
/// since they settle the offer: offline they throw an [ApiError] that
/// [ApiError.isOffline], with a message for a toast.
class SalesRepository {
  SalesRepository._();
  static final SalesRepository instance = SalesRepository._();

  Salguri get _salguri => Salguri.instance;
  ApiClient get _api => _salguri.api;

  static const outboxKind = 'offer';

  /// The customer's offers, newest first: what still waits on this phone,
  /// then what the server has (this device's copy offline).
  Future<Cached<List<Offer>>> myOffers() async {
    final cached = await _salguri.cache.load('my_offers', () => _api.get('/me/offers', query: {'limit': 100}));
    final items = (cached.value as Map<String, dynamic>)['items'] as List;
    return Cached([...queued(), for (final i in items) Offer.fromApi(i as Map<String, dynamic>)], cached.savedAt,
        fromCache: cached.fromCache);
  }

  Future<Offer> offer(String id) async => Offer.fromApi(await _api.get('/me/offers/$id') as Map<String, dynamic>);

  /// Offers made offline that haven't gone yet.
  List<Offer> queued() => [
        for (final item in _salguri.outbox.items.reversed)
          if (item.kind == outboxKind && item.status != OutboxStatus.sent && item.path == '/me/offers')
            Offer.queued(item.id, item.body as Map<String, dynamic>, item.label, item.createdAt.toLocal()),
      ];

  /// Makes an offer on a listing on the market. Offline it is kept and sent
  /// later: this then throws an ApiError that isQueued.
  Future<Offer> make({
    required String listingId,
    required String listingTitle,
    required double amount,
    String? conditions,
    String? financing,
  }) async =>
      Offer.fromApi(await _salguri.outbox.run(
        method: 'POST',
        path: '/me/offers',
        kind: outboxKind,
        label: listingTitle,
        body: {
          'listing_id': listingId,
          'amount': amount,
          'conditions': _text(conditions),
          'financing': financing,
        },
      ) as Map<String, dynamic>);

  /// Answers the business's counter with another amount (queued offline).
  Future<Offer> counter(String offerId, {required double amount, String? note, required String label}) async =>
      Offer.fromApi(await _salguri.outbox.run(
        method: 'POST',
        path: '/me/offers/$offerId/counter',
        kind: 'action',
        label: label,
        body: {'amount': amount, 'note': _text(note)},
      ) as Map<String, dynamic>);

  /// Accepts the business's counter. Needs the connection.
  Future<Offer> acceptCounter(String offerId) =>
      _online(() => _api.post('/me/offers/$offerId/accept-counter', idempotencyKey: randomId()));

  /// Withdraws the offer. Needs the connection.
  Future<Offer> withdraw(String offerId) => _online(() => _api.post('/me/offers/$offerId/withdraw'));

  Future<Offer> _online(Future<dynamic> Function() call) async {
    final offline = ApiError.offline(CoreStrings.of(_salguri.language.value).offlineTryWhenConnected);
    if (!_salguri.connection.online.value) throw offline;
    try {
      return Offer.fromApi(await call() as Map<String, dynamic>);
    } on ApiError catch (e) {
      if (e.isOffline) throw offline;
      rethrow;
    }
  }

  static String? _text(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
}
