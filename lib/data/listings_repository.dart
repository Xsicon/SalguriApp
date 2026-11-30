import 'package:salguri_core/salguri_core.dart';

import '../core/models/agent.dart';
import '../core/models/property.dart';

/// What to look for in the listing feed (`GET /public/listings`). Every
/// field is optional.
class ListingFilter {
  const ListingFilter({
    this.type,
    this.propertyType,
    this.city,
    this.district,
    this.query,
    this.minPrice,
    this.maxPrice,
    this.minBeds,
    this.minBaths,
    this.minSqft,
    this.maxSqft,
    this.amenities = const [],
    this.businessId,
    this.latitude,
    this.longitude,
    this.radiusKm,
    this.sort,
  });

  /// rent | sale
  final String? type;
  final String? propertyType;
  final String? city;
  final String? district;

  /// A word from the title or location.
  final String? query;
  final num? minPrice;
  final num? maxPrice;
  final int? minBeds;
  final int? minBaths;
  final int? minSqft;
  final int? maxSqft;
  final List<String> amenities;
  final String? businessId;

  /// Near a point ("near me"); without a radius the circle widens 5 → 10 → 20 km.
  final double? latitude;
  final double? longitude;
  final int? radiusKm;

  /// newest (default), price_asc, price_desc or distance.
  final String? sort;

  Map<String, Object?> toQuery() => {
        'type': type,
        'property_type': propertyType,
        'city': city,
        'district': district,
        'q': (query?.trim().isEmpty ?? true) ? null : query!.trim(),
        'min_price': minPrice,
        'max_price': maxPrice,
        'min_beds': minBeds,
        'min_baths': minBaths,
        'min_sqft': minSqft,
        'max_sqft': maxSqft,
        'business_id': businessId,
        'amenity': amenities,
        'latitude': latitude,
        'longitude': longitude,
        'radius_km': radiusKm,
        'sort': sort,
      };

  /// Stable text for this filter, to keep each search's offline copy apart.
  String get cacheKey {
    final parts = [
      for (final e in toQuery().entries)
        if (e.key != 'amenity' && e.value != null) '${e.key}=${e.value}',
      for (final a in [...amenities]..sort()) 'amenity=$a',
    ];
    return parts.isEmpty ? 'all' : parts.join('&');
  }
}

/// Listings for the customer app: the feed and search, details, the
/// featured carousel, market numbers and saved listings. Reads keep an
/// offline copy (shown with "last updated" when there's no connection);
/// saving and unsaving are queued, so they work offline too.
class ListingsRepository {
  ListingsRepository._();
  static final ListingsRepository instance = ListingsRepository._();

  Salguri get _salguri => Salguri.instance;
  ApiClient get _api => _salguri.api;
  OfflineCache get _cache => _salguri.cache;

  /// The first page of listings matching [filter].
  Future<Cached<List<Property>>> search([ListingFilter filter = const ListingFilter(), int limit = 30]) async {
    final cached = await _cache.load('listings/${filter.cacheKey}/$limit', () => _api.get('/public/listings', query: _query(filter, limit)));
    return Cached(_cards((cached.value as Map<String, dynamic>)['items']), cached.savedAt, fromCache: cached.fromCache);
  }

  /// A business's listings on the market (this device's copy offline).
  Future<List<Property>> ofBusiness(String businessId, {int limit = 3}) async {
    final cached = await _cache.load('listings/business/$businessId',
        () => _api.get('/public/listings', query: {'business_id': businessId, 'limit': limit}));
    return _cards((cached.value as Map<String, dynamic>)['items']);
  }

  /// The next page, after [cursor] (no offline copy: only the first page is kept).
  Future<Page<Property>> more(ListingFilter filter, String cursor, {int limit = 30}) async =>
      Page.fromJson(await _api.get('/public/listings', query: {..._query(filter, limit), 'cursor': cursor}) as Map<String, dynamic>,
          Property.fromCard);

  Map<String, Object?> _query(ListingFilter filter, int limit) => {...filter.toQuery(), 'limit': limit};

  /// Promoted listings, for the featured carousel.
  Future<Cached<List<Property>>> featured({int limit = 10}) async {
    final cached = await _cache.load('listings/featured', () => _api.get('/public/listings/featured', query: {'limit': limit}));
    return Cached(_cards(cached.value), cached.savedAt, fromCache: cached.fromCache);
  }

  Future<Cached<Property>> details(String id) async {
    final cached = await _cache.load('listing/$id', () => _api.get('/public/listings/$id'));
    return Cached(Property.fromListing(cached.value as Map<String, dynamic>), cached.savedAt, fromCache: cached.fromCache);
  }

  Future<List<Property>> similar(String id) async {
    final cached = await _cache.load('listing/$id/similar', () => _api.get('/public/listings/$id/similar'));
    return _cards(cached.value);
  }

  /// How many listings are on the market: {listings, for_rent, for_sale}.
  Future<Map<String, dynamic>> stats() async =>
      (await _cache.load('listings/stats', () => _api.get('/public/listings/stats'))).value as Map<String, dynamic>;

  /// The agencies behind [listings], those with the most first. (There's no
  /// ranking of agencies yet; this is the honest stand-in for "top agents".)
  List<Agent> agenciesIn(List<Property> listings, {int limit = 5}) {
    final counts = <String, ({String name, int count})>{};
    for (final p in listings) {
      final id = p.businessId;
      if (id == null) continue;
      final seen = counts[id];
      counts[id] = (name: p.businessName ?? '', count: (seen?.count ?? 0) + 1);
    }
    final sorted = counts.entries.toList()..sort((a, b) => b.value.count.compareTo(a.value.count));
    return [
      for (final e in sorted.take(limit))
        Agent(id: e.key, name: e.value.name, role: 'Agency', propertyCount: e.value.count),
    ];
  }

  // ── Saved listings ──

  /// The person's saved listings with their collection names, newest first.
  Future<Cached<List<SavedListing>>> saved({String? collection}) async {
    final cached = await _cache.load('saved/${collection ?? 'all'}',
        () => _api.get('/me/saved-listings', query: {'collection': collection, 'limit': 100}));
    final items = (cached.value as Map<String, dynamic>)['items'] as List;
    return Cached([for (final i in items) SavedListing.fromJson(i as Map<String, dynamic>)], cached.savedAt,
        fromCache: cached.fromCache);
  }

  Future<List<String>> collections() async =>
      [for (final c in (await _cache.load('saved/collections', () => _api.get('/me/saved-listings/collections'))).value as List) c as String];

  /// Whether [listingId] is saved, from the saved list (this device's copy when offline).
  Future<bool> isSaved(String listingId) async =>
      (await saved()).value.any((s) => s.listingId == listingId) || _savedLocally.contains(listingId);

  final Set<String> _savedLocally = {};

  /// Saves (or moves) a listing. Queued, so it works offline.
  Future<void> save(String listingId, {String? collection}) async {
    _savedLocally.add(listingId);
    await _salguri.outbox.add(
      method: 'PUT',
      path: '/me/saved-listings/$listingId',
      body: {'collection': collection},
      kind: 'save_listing',
      label: 'Save listing',
    );
  }

  Future<void> unsave(String listingId) async {
    _savedLocally.remove(listingId);
    await _salguri.outbox.add(method: 'DELETE', path: '/me/saved-listings/$listingId', kind: 'unsave_listing', label: 'Remove saved listing');
    // The saved list on this device follows at once.
    for (final key in ['saved/all']) {
      final copy = await _cache.read(key);
      if (copy == null) continue;
      final json = Map<String, dynamic>.from(copy.value as Map);
      json['items'] = [for (final i in json['items'] as List) if ((i as Map)['listing_id'] != listingId) i];
      await _cache.write(key, json);
    }
  }

  static List<Property> _cards(Object? list) => [for (final c in list as List) Property.fromCard(c as Map<String, dynamic>)];
}

/// A saved listing; [listing] is null when it's no longer on the market.
class SavedListing {
  const SavedListing({required this.listingId, required this.collection, required this.savedAt, required this.available, this.listing});

  final String listingId;
  final String collection;
  final DateTime savedAt;
  final bool available;
  final Property? listing;

  factory SavedListing.fromJson(Map<String, dynamic> j) => SavedListing(
        listingId: j['listing_id'] as String,
        collection: j['collection'] as String? ?? 'default',
        savedAt: DateTime.parse(j['saved_at'] as String),
        available: j['available'] as bool? ?? false,
        listing: j['listing'] == null ? null : Property.fromCard(j['listing'] as Map<String, dynamic>),
      );
}
