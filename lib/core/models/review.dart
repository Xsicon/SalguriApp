/// A customer's rating (and optional comment) for a service provider, left
/// after a specific completed service request.
class Review {
  final String id;
  final String reviewerUserId;
  final String reviewerName;
  final String? reviewerAvatarUrl;
  final int rating;
  final String? comment;
  final DateTime createdAt;

  const Review({
    required this.id,
    required this.reviewerUserId,
    required this.reviewerName,
    this.reviewerAvatarUrl,
    required this.rating,
    this.comment,
    required this.createdAt,
  });

  factory Review.fromJson(Map<String, dynamic> json) => Review(
        id: json['id'] as String,
        reviewerUserId: json['reviewer_user_id'] as String,
        reviewerName: json['reviewer_name'] as String? ?? 'A customer',
        reviewerAvatarUrl: json['reviewer_avatar_url'] as String?,
        rating: (json['rating'] as num).toInt(),
        comment: json['comment'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

/// A provider's aggregate rating plus their most recent reviews.
class BusinessReviews {
  final double? averageRating;
  final int reviewCount;
  final List<Review> reviews;

  const BusinessReviews({
    this.averageRating,
    required this.reviewCount,
    required this.reviews,
  });

  factory BusinessReviews.fromJson(Map<String, dynamic> json) => BusinessReviews(
        averageRating: (json['average_rating'] as num?)?.toDouble(),
        reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
        reviews: (json['reviews'] as List? ?? [])
            .map((e) => Review.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
