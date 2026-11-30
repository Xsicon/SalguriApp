import 'package:salguri_core/salguri_core.dart';
import '../../core/widgets/warning_badge.dart';
import '../../data/chat_repository.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/public_profile.dart';
import '../../core/models/review.dart';

/// "Tap their name/avatar in a chat to see who they are" — the same idea as
/// opening someone's profile from a DM on any social/messaging app. Reached
/// from the chat header.
///
/// Personal identity (their own name/avatar) and business identity (company
/// logo, name, contact details) are rendered as two distinct sections — a
/// business's logo is never used as this person's own avatar, and vice
/// versa; see [PublicProfile.businessAvatarUrl] vs [PublicProfile.avatarUrl].
String initialsFor(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
}

class ContactProfileScreen extends StatefulWidget {
  final String userId;

  /// Shown immediately while the real profile loads, so the screen isn't
  /// blank — already known from the conversation list/header.
  final String fallbackName;
  final String? fallbackAvatarUrl;

  /// The warning badge known from the chat (business_warning), shown until the profile loads.
  final AccountWarning? fallbackWarning;

  const ContactProfileScreen({
    super.key,
    required this.userId,
    required this.fallbackName,
    this.fallbackAvatarUrl,
    this.fallbackWarning,
  });

  @override
  State<ContactProfileScreen> createState() => _ContactProfileScreenState();
}

class _ContactProfileScreenState extends State<ContactProfileScreen> {
  PublicProfile? _profile;
  String? _error;
  BusinessReviews? _reviews;
  bool _reviewsLoading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ChatRepository.instance.businessProfile(widget.userId);
      if (!mounted) return;
      setState(() => _profile = p);
      // Reviews only make sense for service providers — customers rate the
      // provider that did the job, not property managers or individuals.
      if (p.isBusiness && p.businessType == 'service_provider') {
        _loadReviews();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _loadReviews() async {
    setState(() => _reviewsLoading = true);
    try {
      final r = await ChatRepository.instance.businessReviews(widget.userId);
      if (!mounted) return;
      setState(() => _reviews = r);
    } catch (_) {
      // Non-critical — the rest of the profile still renders fine without
      // reviews if this call fails.
    } finally {
      if (mounted) setState(() => _reviewsLoading = false);
    }
  }

  Future<void> _launch(Uri uri) async {
    try {
      await launchUrl(uri);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('couldNotOpenThat'))),
      );
    }
  }

  String _initialsFor(String name) => initialsFor(name);

  String? _businessTypeLabel(String? type) => switch (type) {
        'property_manager' => context.tr('propertyManager'),
        'service_provider' => context.tr('serviceProvider'),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = _profile;
    // The personal name falls back to the fallback passed in from the chat
    // header (never to a company name) — that fallback already carries
    // whatever the conversation list itself showed for this person.
    final personalName = (p?.fullName?.trim().isNotEmpty ?? false)
        ? p!.fullName!.trim()
        : widget.fallbackName;
    final personalAvatarUrl = p?.avatarUrl ?? widget.fallbackAvatarUrl;
    final isBusiness = p?.isBusiness ?? false;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        elevation: 0,
        title: Text(
          context.tr('profile'),
          style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 32.h),
          children: [
            if (_error != null) ...[
              Container(
                padding: EdgeInsets.all(14.r),
                decoration: BoxDecoration(
                  color: AppColors.errorSoft,
                  borderRadius: BorderRadius.circular(14.r),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: AppColors.error, size: 18.r),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(
                        context.tr('couldNotLoadProfile'),
                        style: TextStyle(fontSize: 12.5.sp, color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16.h),
            ],
            // ── Profile (personal identity) ──────────────────────────────
            Center(
              child: CircleAvatar(
                radius: 48.r,
                backgroundColor: cs.surfaceContainerHighest,
                backgroundImage: (personalAvatarUrl != null && personalAvatarUrl.isNotEmpty)
                    ? CachedNetworkImageProvider(personalAvatarUrl)
                    : null,
                child: (personalAvatarUrl == null || personalAvatarUrl.isEmpty)
                    ? Text(
                        _initialsFor(personalName),
                        style: TextStyle(
                          fontSize: 28.sp,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      )
                    : null,
              ),
            ),
            SizedBox(height: 16.h),
            Text(
              personalName,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.w800, color: cs.onSurface),
            ),
            if ((p?.warning ?? widget.fallbackWarning)?.isActive ?? false) ...[
              SizedBox(height: 6.h),
              Center(child: AppWarningBadge(warning: p?.warning ?? widget.fallbackWarning)),
            ],
            if (p?.role?.trim().isNotEmpty ?? false) ...[
              SizedBox(height: 4.h),
              Text(
                p!.role!.trim(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: cs.outline),
              ),
            ],
            SizedBox(height: 24.h),
            if (p == null && _error == null)
              const Center(child: CircularProgressIndicator(color: AppColors.primary)),
            // ── Business Information ─────────────────────────────────────
            // A completely separate section — never merges the company logo
            // into the personal avatar above, or company contact details
            // into the personal identity.
            if (isBusiness) ...[
              Text(
                context.tr('businessInformation').toUpperCase(),
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: cs.outline,
                ),
              ),
              SizedBox(height: 10.h),
              Container(
                padding: EdgeInsets.all(16.r),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(18.r),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14.r),
                          child: Container(
                            width: 56.w,
                            height: 56.w,
                            color: cs.surfaceContainerHighest,
                            alignment: Alignment.center,
                            child: (p?.businessAvatarUrl?.isNotEmpty ?? false)
                                ? Image(image: CachedNetworkImageProvider(p!.businessAvatarUrl!),
                                    fit: BoxFit.cover,
                                    width: 56.w,
                                    height: 56.w,
                                    errorBuilder: (_, _, _) => Text(
                                      _initialsFor(
                                        (p.companyName?.trim().isNotEmpty ?? false)
                                            ? p.companyName!.trim()
                                            : personalName,
                                      ),
                                      style: TextStyle(
                                        fontSize: 18.sp,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  )
                                : Text(
                                    _initialsFor(
                                      (p?.companyName?.trim().isNotEmpty ?? false)
                                          ? p!.companyName!.trim()
                                          : personalName,
                                    ),
                                    style: TextStyle(
                                      fontSize: 18.sp,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              NameWithWarning(
                                warning: p?.warning,
                                compact: true,
                                name: Text(
                                  (p?.companyName?.trim().isNotEmpty ?? false)
                                      ? p!.companyName!.trim()
                                      : personalName,
                                  style: TextStyle(
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Row(
                                children: [
                                  Text(
                                    _businessTypeLabel(p?.businessType) ?? context.tr('business'),
                                    style: TextStyle(
                                      fontSize: 12.5.sp,
                                      fontWeight: FontWeight.w600,
                                      color: cs.outline,
                                    ),
                                  ),
                                  if (p?.isVerified ?? false) ...[
                                    SizedBox(width: 6.w),
                                    Icon(Icons.verified,
                                        size: 14.r, color: AppColors.primary),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (p?.tagline?.trim().isNotEmpty ?? false) ...[
                      SizedBox(height: 12.h),
                      Text(
                        p!.tagline!.trim(),
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontStyle: FontStyle.italic,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (p?.yearsInBusiness != null) ...[
                      SizedBox(height: 14.h),
                      _InfoRow(
                        icon: Icons.work_history_outlined,
                        label: context.tr('yearsInBusiness'),
                        value: '${p!.yearsInBusiness}',
                      ),
                    ],
                    if (p?.phone?.trim().isNotEmpty ?? false) ...[
                      SizedBox(height: 14.h),
                      _InfoRow(
                        icon: Icons.phone_outlined,
                        label: context.tr('phone'),
                        value: p!.phone!.trim(),
                        onTap: () => _launch(Uri(scheme: 'tel', path: p.phone!.trim())),
                      ),
                    ],
                    if (p?.email?.trim().isNotEmpty ?? false) ...[
                      SizedBox(height: 14.h),
                      _InfoRow(
                        icon: Icons.email_outlined,
                        label: context.tr('email'),
                        value: p!.email!.trim(),
                        onTap: () => _launch(Uri(scheme: 'mailto', path: p.email!.trim())),
                      ),
                    ],
                    if (p?.officeAddress?.trim().isNotEmpty ?? false) ...[
                      SizedBox(height: 14.h),
                      _InfoRow(
                        icon: Icons.location_on_outlined,
                        label: context.tr('officeAddress'),
                        value: p!.officeAddress!.trim(),
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (p != null) ...[
              // Not a business account — a single contact-details card, same
              // as before.
              Container(
                padding: EdgeInsets.all(16.r),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(18.r),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    if (p.phone?.trim().isNotEmpty ?? false) ...[
                      _InfoRow(
                        icon: Icons.phone_outlined,
                        label: context.tr('phone'),
                        value: p.phone!.trim(),
                        onTap: () => _launch(Uri(scheme: 'tel', path: p.phone!.trim())),
                      ),
                      SizedBox(height: 14.h),
                    ],
                    if (p.email?.trim().isNotEmpty ?? false)
                      _InfoRow(
                        icon: Icons.email_outlined,
                        label: context.tr('email'),
                        value: p.email!.trim(),
                        onTap: () => _launch(Uri(scheme: 'mailto', path: p.email!.trim())),
                      ),
                    if ((p.phone?.trim().isEmpty ?? true) &&
                        (p.email?.trim().isEmpty ?? true))
                      Text(
                        context.tr('noContactDetails'),
                        style: TextStyle(fontSize: 12.5.sp, color: cs.outline),
                      ),
                  ],
                ),
              ),
            ],
            // ── Reviews & Ratings ─────────────────────────────────────────
            // Service providers only — customers rate the work done for
            // their own completed service requests.
            if ((p?.isBusiness ?? false) && p?.businessType == 'service_provider') ...[
              SizedBox(height: 24.h),
              Text(
                context.tr('reviewsAndRatings').toUpperCase(),
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: cs.outline,
                ),
              ),
              SizedBox(height: 10.h),
              if (_reviewsLoading && _reviews == null)
                const Center(child: CircularProgressIndicator(color: AppColors.primary))
              else if (_reviews == null || _reviews!.reviewCount == 0)
                Container(
                  padding: EdgeInsets.all(16.r),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(18.r),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    context.tr('noReviewsYet'),
                    style: TextStyle(fontSize: 12.5.sp, color: cs.outline),
                  ),
                )
              else
                _ReviewsCard(reviews: _reviews!),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10.r),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30.w,
            height: 30.h,
            decoration: BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Icon(icon, size: 15.r, color: AppColors.primary),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: cs.outline),
                ),
                SizedBox(height: 2.h),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5.sp,
                    fontWeight: FontWeight.w700,
                    color: onTap != null ? AppColors.primary : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StarRow extends StatelessWidget {
  final double rating;
  final double size;
  const _StarRow({required this.rating, this.size = 16});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = rating >= i + 1;
        final half = !filled && rating > i && rating < i + 1;
        return Icon(
          half ? Icons.star_half_rounded : Icons.star_rounded,
          size: size,
          color: (filled || half) ? const Color(0xFFF59E0B) : cs.outlineVariant,
        );
      }),
    );
  }
}

class _ReviewsCard extends StatelessWidget {
  final BusinessReviews reviews;
  const _ReviewsCard({required this.reviews});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                (reviews.averageRating ?? 0).toStringAsFixed(1),
                style: TextStyle(fontSize: 22.sp, fontWeight: FontWeight.w900, color: cs.onSurface),
              ),
              SizedBox(width: 8.w),
              _StarRow(rating: reviews.averageRating ?? 0, size: 18.r),
              SizedBox(width: 8.w),
              Text(
                '(${context.tr('reviewCount', {'count': '${reviews.reviewCount}'})})',
                style: TextStyle(fontSize: 12.5.sp, color: cs.outline),
              ),
            ],
          ),
          for (final r in reviews.reviews) ...[
            Padding(
              padding: EdgeInsets.only(top: 16.h),
              child: Divider(height: 1.h, color: AppColors.border),
            ),
            Padding(
              padding: EdgeInsets.only(top: 14.h),
              child: _ReviewTile(review: r),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final Review review;
  const _ReviewTile({required this.review});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasAvatar = review.reviewerAvatarUrl?.isNotEmpty ?? false;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 17.r,
          backgroundColor: cs.surfaceContainerHighest,
          backgroundImage: hasAvatar ? CachedNetworkImageProvider(review.reviewerAvatarUrl!) : null,
          child: hasAvatar
              ? null
              : Text(
                  initialsFor(review.reviewerName),
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      review.reviewerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: cs.onSurface),
                    ),
                  ),
                  _StarRow(rating: review.rating.toDouble(), size: 13.r),
                ],
              ),
              if (review.comment?.trim().isNotEmpty ?? false) ...[
                SizedBox(height: 4.h),
                Text(
                  review.comment!.trim(),
                  style: TextStyle(fontSize: 12.5.sp, color: cs.onSurfaceVariant, height: 1.4),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
