import 'package:geolocator/geolocator.dart';
import 'package:salguri_core/salguri_core.dart';

import '../core/models/maintenance_request.dart';
import '../core/models/quote.dart';
import '../core/models/review.dart';
import '../core/models/service_category.dart';
import '../core/models/service_item.dart';
import '../core/models/service_request.dart';
import '../core/models/vendor_marketplace.dart';

/// Every write goes through the outbox: sent now when online, kept on the
/// phone and sent once back online otherwise (then this throws an ApiError
/// that isQueued, whose message says so). A refusal comes back at once.
Future<dynamic> _send(String method, String path, {Object? body, String label = ''}) =>
    Salguri.instance.outbox.run(method: method, path: path, body: body, kind: 'action', label: label);

/// Where a service is needed: the address shown to the provider and the
/// point providers are matched from.
class ServiceLocation {
  final String address;
  final double latitude;
  final double longitude;
  const ServiceLocation({required this.address, required this.latitude, required this.longitude});
}

/// The service catalogue, providers' posts and the customer's service
/// requests. A request is matched to providers nearby by the backend
/// (5, 10, then 20 km); one for the customer's rental goes to their property
/// manager. Salguri takes no payment for services: what's paid to the
/// provider is recorded afterwards, like rent. Reads keep an offline copy;
/// asking for and cancelling a service need a connection.
class ServicesRepository {
  ServicesRepository._();
  static final ServicesRepository instance = ServicesRepository._();

  Salguri get _salguri => Salguri.instance;
  ApiClient get _api => _salguri.api;

  Future<List<Map<String, dynamic>>> _catalogue() async {
    final cached = await _salguri.cache.load('service_categories', () => _api.get('/public/service-categories'));
    return [for (final c in cached.value as List) c as Map<String, dynamic>];
  }

  /// Every service category (names in the person's language); [popular] keeps only the popular ones.
  Future<List<ServiceCategory>> categories({bool popular = false}) async {
    final all = [for (final c in await _catalogue()) ServiceCategory.fromJson(c)];
    return popular ? all.where((c) => c.isPopular).toList() : all;
  }

  /// The services of a category, with their guide prices.
  Future<List<ServiceItem>> items(String categoryId) async {
    final category = (await _catalogue()).where((c) => c['id'] == categoryId).firstOrNull;
    return [
      for (final (i, item) in (category?['items'] as List? ?? const []).indexed)
        ServiceItem(
          id: (item as Map<String, dynamic>)['id'] as String,
          categoryId: categoryId,
          name: item['name'] as String? ?? '',
          price: (item['guide_price'] as num?)?.toDouble() ?? 0,
          iconName: item['icon_name'] as String? ?? 'build_outlined',
          sortOrder: i,
        ),
    ];
  }

  /// The phone's position, for matching providers nearby; null when the
  /// person says no or location is off.
  Future<({double latitude, double longitude})?> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium));
      return (latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Where a listing is (for a repair in the customer's rental).
  Future<({double latitude, double longitude})?> listingPosition(String listingId) async {
    try {
      final listing = await _api.get('/public/listings/$listingId') as Map<String, dynamic>;
      final lat = (listing['latitude'] as num?)?.toDouble();
      final lng = (listing['longitude'] as num?)?.toDouble();
      return lat == null || lng == null ? null : (latitude: lat, longitude: lng);
    } on ApiError {
      return null;
    }
  }

  /// Asks for a service. With [leaseId] it goes to the property manager of
  /// that rental; with [providerId] to that provider first; otherwise to
  /// the best providers near [location].
  Future<ServiceRequest> request({
    required String categoryId,
    String? itemId,
    required String title,
    String? description,
    bool urgent = false,
    DateTime? preferredAt,
    required ServiceLocation location,
    String? providerId,
    String? leaseId,
    String? accessNotes,
    num? budget,
  }) async {
    String? text(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    return ServiceRequest.fromApi(await _send('POST', '/me/service-requests', body: {
      'category_id': categoryId,
      'item_id': itemId,
      'title': title.trim(),
      'description': text(description),
      'urgency': urgent ? 'urgent' : 'normal',
      'preferred_at': preferredAt?.toUtc().toIso8601String(),
      'address': location.address,
      'latitude': location.latitude,
      'longitude': location.longitude,
      'provider_id': providerId,
      'lease_id': leaseId,
      'access_notes': text(accessNotes),
      'budget': budget,
    }) as Map<String, dynamic>);
  }

  /// The customer's requests, newest first (this device's copy offline).
  Future<List<ServiceRequest>> myRequests() async {
    final cached = await _salguri.cache.load('my_service_requests', () => _api.get('/me/service-requests', query: {'limit': 100}));
    return [
      for (final r in (cached.value as Map<String, dynamic>)['items'] as List) ServiceRequest.fromApi(r as Map<String, dynamic>),
    ];
  }

  /// Requests still under way (not completed or cancelled).
  Future<List<ServiceRequest>> activeRequests() async =>
      [for (final r in await myRequests()) if (r.status != 'completed' && r.status != 'cancelled') r];

  /// The same requests, in the shape of the property-request list.
  Future<List<PropertyServiceRequest>> myPropertyRequests() async {
    final cached = await _salguri.cache.load('my_service_requests', () => _api.get('/me/service-requests', query: {'limit': 100}));
    return [
      for (final r in (cached.value as Map<String, dynamic>)['items'] as List)
        PropertyServiceRequest.fromApi(r as Map<String, dynamic>),
    ];
  }

  /// Repairs asked for in one rental.
  Future<List<MaintenanceRequest>> repairsFor(String leaseId) async {
    final cached = await _salguri.cache.load('my_service_requests', () => _api.get('/me/service-requests', query: {'limit': 100}));
    return [
      for (final r in (cached.value as Map<String, dynamic>)['items'] as List)
        if ((r as Map<String, dynamic>)['lease_id'] == leaseId)
          MaintenanceRequest(
            id: r['id'] as String,
            rentalId: leaseId,
            userId: '',
            title: r['title'] as String? ?? '',
            description: r['description'] as String? ?? '',
            category: r['category_name'] as String? ?? 'general',
            status: ServiceRequest.trackingStatus(r),
            reportedAt: DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
            resolvedAt: DateTime.tryParse(r['completed_at'] as String? ?? '')?.toLocal(),
          ),
    ];
  }

  Future<ServiceRequest> requestById(String id) async =>
      ServiceRequest.fromApi(await _api.get('/me/service-requests/$id') as Map<String, dynamic>);

  Future<ServiceRequest> cancel(String id, {String? reason}) async =>
      ServiceRequest.fromApi(await _send('POST', '/me/service-requests/$id/cancel', body: {'reason': reason}) as Map<String, dynamic>);

  /// Looks for a provider again after nobody took the request.
  Future<ServiceRequest> retry(String id) async =>
      ServiceRequest.fromApi(await _send('POST', '/me/service-requests/$id/retry') as Map<String, dynamic>);

  /// The customer's review of a finished service, if they gave one.
  Future<Review?> myReview(String requestId) async {
    try {
      return _review(await _api.get('/me/service-requests/$requestId/review') as Map<String, dynamic>);
    } on ApiError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<Review> review(String requestId, {required int rating, String? comment}) async => _review(await _send('PUT', 
        '/me/service-requests/$requestId/review',
        body: {'rating': rating, 'comment': (comment == null || comment.trim().isEmpty) ? null : comment.trim()},
      ) as Map<String, dynamic>);

  Review _review(Map<String, dynamic> j) => Review(
        id: j['id'] as String,
        reviewerUserId: _salguri.account?.uid ?? '',
        reviewerName: j['customer_name'] as String? ?? '',
        rating: (j['rating'] as num).toInt(),
        comment: j['comment'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );

  /// Quotes providers sent for [requestId], newest first (this device's copy offline).
  Future<List<Quote>> quotesFor(String requestId) async {
    final cached = await _salguri.cache.load('my_quotes', () => _api.get('/me/quotes', query: {'limit': 100}));
    return [
      for (final q in (cached.value as Map<String, dynamic>)['items'] as List)
        if ((q as Map<String, dynamic>)['request_id'] == requestId) Quote.fromApi(q),
    ];
  }

  /// Accepts (the job's price becomes the quote's) or declines; queued offline.
  Future<Quote> answerQuote(String quoteId, {required bool accept, String? note}) async =>
      Quote.fromApi(await _send('POST', '/me/quotes/$quoteId/answer', body: {
        'accept': accept,
        'note': (note == null || note.trim().isEmpty) ? null : note.trim(),
      }) as Map<String, dynamic>);

  /// Providers' service posts, promoted first.
  Future<List<VendorMarketplacePost>> servicePosts({String? categoryId}) async {
    final cached = await _salguri.cache.load('service_posts/${categoryId ?? 'all'}',
        () => _api.get('/public/service-posts', query: {'category_id': categoryId, 'limit': 50}));
    final value = cached.value;
    final list = value is List ? value : (value as Map<String, dynamic>)['items'] as List;
    return [for (final p in list) VendorMarketplacePost.fromApi(p as Map<String, dynamic>)];
  }
}
