/// The Job Marketplace + service-request models — mirrors
/// `Salgury.API.DTOs.VendorManagementDtos` on the backend. Distinct from
/// `service_request.dart`'s legacy `ServiceRequest` (that one auto-assigns to
/// a real-estate agent and is unrelated to Operational Services companies).
///
/// JSON keys are snake_case — the backend serializes with
/// `JsonNamingPolicy.SnakeCaseLower` in both directions.
library;

import 'package:salguri_core/salguri_core.dart';

class VendorMarketplacePost {
  final String id;
  final String businessUserId;
  final String companyName;
  final String title;
  final String? description;
  final num rate;
  final String rateUnit;
  final String? packageLabel;
  final String? imageUrl;
  // Aggregated across the poster's own technicians (see backend
  // OperationsRepository.GetMarketplacePostsAsync) — a separate, older
  // rating system from the per-service-request customer reviews, but the
  // only track-record signal this listing endpoint currently returns.
  final num rating;
  final int reviewCount;
  final String? contactName;
  final String? contactEmail;
  final String? contactPhone;

  /// The service category it's listed under (from the API).
  final String? categoryId;

  /// The provider's active warning from the Salguri team, for its badge.
  final AccountWarning? businessWarning;

  const VendorMarketplacePost({
    required this.id,
    required this.businessUserId,
    required this.companyName,
    required this.title,
    required this.rate,
    required this.rateUnit,
    this.description,
    this.packageLabel,
    this.imageUrl,
    this.rating = 0,
    this.reviewCount = 0,
    this.contactName,
    this.contactEmail,
    this.contactPhone,
    this.categoryId,
    this.businessWarning,
  });

  /// A provider's post from `/public/service-posts`.
  factory VendorMarketplacePost.fromApi(Map<String, dynamic> j) => VendorMarketplacePost(
        id: j['id'] as String,
        businessUserId: j['business_id'] as String,
        companyName: j['business_name'] as String? ?? 'Service Provider',
        title: j['title'] as String? ?? '',
        description: j['description'] as String?,
        rate: j['rate'] as num? ?? 0,
        rateUnit: switch (j['rate_unit']) { 'hour' => 'hr', 'visit' => 'visit', _ => 'job' },
        packageLabel: j['category_name'] as String?,
        imageUrl: j['image_url'] as String?,
        categoryId: j['category_id'] as String?,
        rating: j['rating'] as num? ?? 0,
        reviewCount: (j['review_count'] as num?)?.toInt() ?? 0,
        businessWarning: AccountWarning.fromJson(j['business_warning'] as Map?),
      );

  factory VendorMarketplacePost.fromJson(Map<String, dynamic> j) => VendorMarketplacePost(
        id: j['id'] as String,
        businessUserId: j['business_user_id'] as String,
        companyName: (j['company_name'] as String?) ?? 'Service Provider',
        title: (j['title'] as String?) ?? '',
        description: j['description'] as String?,
        rate: (j['rate'] as num?) ?? 0,
        rateUnit: (j['rate_unit'] as String?) ?? 'hr',
        packageLabel: j['package_label'] as String?,
        imageUrl: j['image_url'] as String?,
        rating: (j['rating'] as num?) ?? 0,
        reviewCount: (j['review_count'] as num?)?.toInt() ?? 0,
        contactName: j['contact_name'] as String?,
        contactEmail: j['contact_email'] as String?,
        contactPhone: j['contact_phone'] as String?,
      );
}

class PropertyServiceRequest {
  final String id;
  final String scope; // property | direct
  final String? propertyLabel;
  final String? pmBusinessUserId;
  final String? pmCompanyName;
  final String? vendorBusinessUserId;
  final String? vendorCompanyName;
  final String category;
  final String title;
  final String? description;
  /// awaiting_assignment | pending_approval | awaiting_vendor_response |
  /// assigned | in_progress | completed | declined | cancelled
  final String status;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  const PropertyServiceRequest({
    required this.id,
    required this.scope,
    required this.category,
    required this.title,
    required this.status,
    required this.createdAt,
    this.propertyLabel,
    this.pmBusinessUserId,
    this.pmCompanyName,
    this.vendorBusinessUserId,
    this.vendorCompanyName,
    this.description,
    this.resolvedAt,
  });

  /// A request from `/me/service-requests`, in this list's terms.
  factory PropertyServiceRequest.fromApi(Map<String, dynamic> j) => PropertyServiceRequest(
        id: j['id'] as String,
        scope: j['lease_id'] == null ? 'direct' : 'property',
        pmCompanyName: j['manager_name'] as String?,
        vendorBusinessUserId: j['provider_id'] as String?,
        vendorCompanyName: j['provider_name'] as String?,
        category: j['category_name'] as String? ?? 'general',
        title: j['title'] as String? ?? '',
        description: j['description'] as String?,
        status: switch (j['status']) {
          'with_manager' => 'pending_approval',
          'accepted' => 'assigned',
          'in_progress' => 'in_progress',
          'completed' => 'completed',
          'cancelled' => 'cancelled',
          'unmatched' => 'declined',
          _ => 'awaiting_assignment',
        },
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        resolvedAt: DateTime.tryParse(j['completed_at'] as String? ?? '')?.toLocal(),
      );

  factory PropertyServiceRequest.fromJson(Map<String, dynamic> j) => PropertyServiceRequest(
        id: j['id'] as String,
        scope: (j['scope'] as String?) ?? 'property',
        propertyLabel: j['property_label'] as String?,
        pmBusinessUserId: j['pm_business_user_id'] as String?,
        pmCompanyName: j['pm_company_name'] as String?,
        vendorBusinessUserId: j['vendor_business_user_id'] as String?,
        vendorCompanyName: j['vendor_company_name'] as String?,
        category: (j['category'] as String?) ?? 'general',
        title: (j['title'] as String?) ?? '',
        description: j['description'] as String?,
        status: (j['status'] as String?) ?? 'awaiting_assignment',
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
        resolvedAt: j['resolved_at'] == null ? null : DateTime.tryParse(j['resolved_at'] as String),
      );

  String get statusLabel => switch (status) {
        'awaiting_assignment' => 'Finding a provider',
        'pending_approval' => 'Being reviewed',
        'awaiting_vendor_response' => 'Awaiting response',
        'assigned' => 'Assigned',
        'in_progress' => 'In progress',
        'completed' => 'Completed',
        'declined' => 'Declined',
        'cancelled' => 'Cancelled',
        _ => status,
      };

  /// Whichever business is actually assigned right now — a vendor once
  /// dispatched, otherwise the property manager handling the request —
  /// i.e. who the customer would actually want to message about it.
  String? get assignedBusinessUserId => vendorBusinessUserId ?? pmBusinessUserId;
  String? get assignedCompanyName => vendorCompanyName ?? pmCompanyName;

  /// Short relative age, e.g. "now", "5m", "3h", "2d" — same convention as
  /// AppNotification.relativeTime.
  String relativeAge(DateTime now) {
    final diff = now.difference(createdAt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
