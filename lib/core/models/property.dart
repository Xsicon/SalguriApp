import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import 'agent.dart';

class Property {
  final String id;
  final String title;
  final String location;
  final String price;
  final String priceLabel;
  final int beds;
  final int baths;
  final int sqft;
  final int yearBuilt;
  final double rating;
  final int reviews;
  final String description;
  final List<String> images;
  final List<String> amenities;
  final Agent? agent;

  /// The business's public phone, for Call.
  final String? businessPhone;
  final String type;
  final double latitude;
  final double longitude;

  /// False when the business hasn't pinned the listing on the map yet:
  /// [latitude]/[longitude] then hold a stand-in (central Mogadishu), and
  /// the listing is left off the map.
  final bool hasLocation;
  final String? ownerUserId;
  final String status;

  /// The business that lists it (new API).
  final String? businessId;
  final String? businessName;

  /// apartment, house, villa... (new API).
  final String? propertyType;

  /// A small copy of the cover photo for lists, when there is one.
  final String? thumbnailUrl;

  /// How far it is, when searching near a point.
  final double? distanceKm;
  final List<String> videoUrls;

  /// The listing business's active warning from the Salguri team, for its badge.
  final AccountWarning? businessWarning;

  const Property({
    required this.id,
    required this.title,
    required this.location,
    required this.price,
    this.priceLabel = '',
    required this.beds,
    required this.baths,
    required this.sqft,
    required this.yearBuilt,
    required this.rating,
    this.reviews = 0,
    required this.description,
    required this.images,
    required this.amenities,
    this.agent,
    this.businessPhone,
    this.type = 'For Sale',
    this.latitude = 2.0469,
    this.longitude = 45.3182,
    this.hasLocation = true,
    this.ownerUserId,
    this.status = 'active',
    this.businessId,
    this.businessName,
    this.propertyType,
    this.thumbnailUrl,
    this.distanceKm,
    this.videoUrls = const [],
    this.businessWarning,
  });

  /// The image to show in a list: the small copy when there is one.
  String? get listImage => thumbnailUrl ?? (images.isEmpty ? null : images.first);

  static final _money = NumberFormat.simpleCurrency(name: 'USD', decimalDigits: 0);

  static String _price(num price, String period) =>
      '${_money.format(price)}${switch (period) { 'month' => '/mo', 'year' => '/yr', _ => '' }}';

  static String _place(Map<String, dynamic> j) =>
      [j['district'], j['city']].whereType<String>().where((s) => s.isNotEmpty).join(', ');

  /// A listing card from the feed or search (`/public/listings`).
  factory Property.fromCard(Map<String, dynamic> j) => Property(
        id: j['id'] as String,
        title: j['title'] as String,
        location: _place(j),
        price: _price(j['price'] as num, j['price_period'] as String? ?? 'total'),
        priceLabel: j['price_period'] as String? ?? '',
        beds: j['beds'] as int? ?? 0,
        baths: j['baths'] as int? ?? 0,
        sqft: j['sqft'] as int? ?? 0,
        yearBuilt: 0,
        rating: 0,
        description: '',
        images: [if (j['cover_image_url'] case final String url) url],
        amenities: const [],
        type: j['type'] == 'rent' ? 'For Rent' : 'For Sale',
        hasLocation: j['latitude'] != null && j['longitude'] != null,
      latitude: (j['latitude'] as num?)?.toDouble() ?? 2.0469,
        longitude: (j['longitude'] as num?)?.toDouble() ?? 45.3182,
        status: j['status'] as String? ?? 'unavailable',
        businessId: j['business_id'] as String?,
        businessName: j['business_name'] as String?,
        propertyType: j['property_type'] as String?,
        thumbnailUrl: j['cover_thumbnail_url'] as String?,
        distanceKm: (j['distance_km'] as num?)?.toDouble(),
        businessWarning: AccountWarning.fromJson(j['business_warning'] as Map?),
      );

  /// A listing's full details (`/public/listings/{id}`).
  factory Property.fromListing(Map<String, dynamic> j) {
    final agent = j['agent'] as Map<String, dynamic>?;
    final business = j['business'] as Map<String, dynamic>?;
    final thumbs = (j['thumbnail_urls'] as List? ?? const []);
    return Property(
      id: j['id'] as String,
      title: j['title'] as String,
      location: [if (j['address'] case final String a when a.isNotEmpty) a, _place(j)].join(', '),
      price: _price(j['price'] as num, j['price_period'] as String? ?? 'total'),
      priceLabel: j['price_period'] as String? ?? '',
      beds: j['beds'] as int? ?? 0,
      baths: j['baths'] as int? ?? 0,
      sqft: j['sqft'] as int? ?? 0,
      yearBuilt: j['year_built'] as int? ?? 0,
      rating: 0,
      description: j['description'] as String? ?? '',
      images: [for (final u in j['image_urls'] as List? ?? const []) u as String],
      amenities: [for (final a in j['amenities'] as List? ?? const []) a as String],
      agent: agent == null
          ? null
          : Agent(
              id: agent['uid'] as String,
              name: agent['name'] as String? ?? '',
              role: agent['title'] as String? ?? (business?['name'] as String? ?? ''),
              rating: 0,
              deals: 0,
              avatarUrl: agent['avatar_url'] as String?,
              userId: agent['uid'] as String,
              warning: AccountWarning.fromJson(agent['warning'] as Map?),
            ),
      type: j['type'] == 'rent' ? 'For Rent' : 'For Sale',
      hasLocation: j['latitude'] != null && j['longitude'] != null,
      latitude: (j['latitude'] as num?)?.toDouble() ?? 2.0469,
      longitude: (j['longitude'] as num?)?.toDouble() ?? 45.3182,
      status: j['status'] as String? ?? 'unavailable',
      businessId: business?['id'] as String?,
      businessName: business?['name'] as String?,
      businessPhone: business?['phone'] as String?,
      propertyType: j['property_type'] as String?,
      thumbnailUrl: thumbs.isEmpty ? null : thumbs.first as String?,
      videoUrls: [for (final v in j['video_urls'] as List? ?? const []) v as String],
      businessWarning: AccountWarning.fromJson((business?['warning'] ?? j['business_warning']) as Map?),
    );
  }

  bool get isAvailableToApply => type == 'For Rent' && status == 'active';

  factory Property.fromJson(Map<String, dynamic> json) {
    return Property(
      id: json['id'] as String,
      title: json['title'] as String,
      location: json['location'] as String,
      price: json['price'] as String,
      priceLabel: json['price_label'] as String? ?? '',
      beds: json['beds'] as int? ?? 0,
      baths: json['baths'] as int? ?? 0,
      sqft: json['sqft'] as int? ?? 0,
      yearBuilt: json['year_built'] as int? ?? 2024,
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      reviews: json['reviews'] as int? ?? 0,
      description: json['description'] as String? ?? '',
      images: List<String>.from(json['images'] ?? []),
      amenities: List<String>.from(json['amenities'] ?? []),
      agent: json['agent'] != null ? Agent.fromJson(json['agent']) : null,
      type: json['type'] as String? ?? 'For Sale',
      hasLocation: json['latitude'] != null && json['longitude'] != null,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 2.0469,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 45.3182,
      ownerUserId: json['owner_user_id'] as String?,
      status: json['status'] as String? ?? 'unavailable',
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'location': location,
    'price': price,
    'price_label': priceLabel,
    'beds': beds,
    'baths': baths,
    'sqft': sqft,
    'year_built': yearBuilt,
    'description': description,
    'images': images,
    'amenities': amenities,
    if (agent != null) 'agent_id': agent!.id,
    'type': type,
    // No pin: written as missing, so reading it back keeps it off the map.
    'latitude': hasLocation ? latitude : null,
    'longitude': hasLocation ? longitude : null,
  };
}
