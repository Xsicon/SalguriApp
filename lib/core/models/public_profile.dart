import 'package:salguri_core/salguri_core.dart';
/// A safe-to-share subset of another user's identity — what you see when
/// tapping their name/avatar in a chat, same idea as opening someone's
/// profile from a DM.
class PublicProfile {
  final String id;
  final String? fullName;
  final String? avatarUrl;
  final String? role;
  final bool isBusiness;
  final String? companyName;
  final String? businessType;
  final String? tagline;
  final int? yearsInBusiness;
  final String? phone;
  final String? email;
  final String? officeAddress;
  final bool isVerified;
  /// The company logo/avatar — kept separate from [avatarUrl] (the
  /// individual's own personal avatar) so the UI can render "Profile" and
  /// "Business Information" as two distinct sections instead of merging a
  /// business's logo into the personal avatar slot.
  final String? businessAvatarUrl;

  /// The business's active warning from the Salguri team, for its badge.
  final AccountWarning? warning;

  const PublicProfile({
    required this.id,
    this.fullName,
    this.avatarUrl,
    this.role,
    this.isBusiness = false,
    this.companyName,
    this.businessType,
    this.tagline,
    this.yearsInBusiness,
    this.phone,
    this.email,
    this.officeAddress,
    this.isVerified = false,
    this.businessAvatarUrl,
    this.warning,
  });

  factory PublicProfile.fromJson(Map<String, dynamic> json) => PublicProfile(
        id: json['id'] as String,
        fullName: json['full_name'] as String?,
        avatarUrl: json['avatar_url'] as String?,
        role: json['role'] as String?,
        isBusiness: json['is_business'] as bool? ?? false,
        companyName: json['company_name'] as String?,
        businessType: json['business_type'] as String?,
        tagline: json['tagline'] as String?,
        yearsInBusiness: (json['years_in_business'] as num?)?.toInt(),
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        officeAddress: json['office_address'] as String?,
        isVerified: json['is_verified'] as bool? ?? false,
        businessAvatarUrl: json['business_avatar_url'] as String?,
        warning: AccountWarning.fromJson((json['warning'] ?? json['business_warning']) as Map?),
      );
}
