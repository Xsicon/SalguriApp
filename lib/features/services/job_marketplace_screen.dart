import '../../core/utils/error_text.dart';
import '../../core/l10n/app_localizations.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/services_repository.dart';
import '../../core/constants/app_colors.dart';
import '../../core/models/vendor_marketplace.dart';
import '../../core/widgets/warning_badge.dart';
import 'request_service_screen.dart';

/// The Job Marketplace's "discover" half — service-provider companies could
/// already list what they offer (business-app's Service Posts), but nothing
/// let a customer actually browse that list before this. Tapping a listing
/// starts a direct request to that specific company.
class JobMarketplaceScreen extends StatefulWidget {
  const JobMarketplaceScreen({super.key});

  @override
  State<JobMarketplaceScreen> createState() => _JobMarketplaceScreenState();
}

class _JobMarketplaceScreenState extends State<JobMarketplaceScreen> {
  List<VendorMarketplacePost>? _posts;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final posts = await ServicesRepository.instance.servicePosts();
      if (!mounted) return;
      setState(() => _posts = posts);
    } catch (e) {
      if (!mounted) return;
      setState(() => _posts = const []);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorText(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.surface,
        elevation: 0,
        title: Text(context.tr('svcServiceProviders'), style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: _posts == null
            ? Center(child: CircularProgressIndicator(color: AppColors.primary))
            : RefreshIndicator(
                onRefresh: _load,
                child: _posts!.isEmpty
                    ? ListView(children: [
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 80.h),
                          child: Center(
                            child: Text(context.tr('svcNoServiceProvidersAreListed'),
                                style: TextStyle(color: cs.outline)),
                          ),
                        ),
                      ])
                    : ListView.separated(
                        padding: EdgeInsets.all(16.r),
                        itemCount: _posts!.length,
                        separatorBuilder: (_, __) => SizedBox(height: 10.h),
                        itemBuilder: (context, i) => _ProviderCard(post: _posts![i]),
                      ),
              ),
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  final VendorMarketplacePost post;
  const _ProviderCard({required this.post});

  String _initialsFor(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasImage = post.imageUrl?.isNotEmpty ?? false;
    final hasRating = post.reviewCount > 0;
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RequestServiceScreen(directVendor: post)),
      ),
      borderRadius: BorderRadius.circular(14.r),
      child: Container(
        padding: EdgeInsets.all(14.r),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10.r),
                  child: Container(
                    width: 48.w,
                    height: 48.w,
                    color: cs.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: hasImage
                        ? Image(image: CachedNetworkImageProvider(post.imageUrl!),
                            width: 48.w,
                            height: 48.w,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Text(
                              _initialsFor(post.companyName),
                              style: TextStyle(
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          )
                        : Text(
                            _initialsFor(post.companyName),
                            style: TextStyle(
                              fontSize: 15.sp,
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
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(post.companyName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: cs.onSurface)),
                          ),
                          if (post.businessWarning?.isActive ?? false) ...[
                            SizedBox(width: 6.w),
                            AppWarningBadge(warning: post.businessWarning, compact: true),
                          ],
                          if (post.packageLabel?.trim().isNotEmpty ?? false) ...[
                            SizedBox(width: 6.w),
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6.r),
                              ),
                              child: Text(post.packageLabel!.trim(),
                                  style: TextStyle(
                                      fontSize: 10.sp, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            ),
                          ],
                        ],
                      ),
                      SizedBox(height: 2.h),
                      Text(post.title,
                          style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                      if (hasRating) ...[
                        SizedBox(height: 4.h),
                        Row(
                          children: [
                            Icon(Icons.star_rounded, size: 15.r, color: const Color(0xFFF59E0B)),
                            SizedBox(width: 3.w),
                            Text(post.rating.toStringAsFixed(1),
                                style: TextStyle(fontSize: 12.5.sp, fontWeight: FontWeight.w700, color: cs.onSurface)),
                            SizedBox(width: 4.w),
                            Text('(${post.reviewCount})',
                                style: TextStyle(fontSize: 12.sp, color: cs.outline)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (post.description?.trim().isNotEmpty ?? false) ...[
              SizedBox(height: 10.h),
              Text(post.description!.trim(),
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.sp, color: cs.outline)),
            ],
            SizedBox(height: 8.h),
            Text('\$${post.rate}/${post.rateUnit}',
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.primary)),
          ],
        ),
      ),
    );
  }
}
