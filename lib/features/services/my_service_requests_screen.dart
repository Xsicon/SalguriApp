import '../../data/chat_repository.dart';
import '../../core/utils/error_text.dart';
import '../../core/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/services_repository.dart';
import '../../core/constants/app_colors.dart';
import '../../core/models/vendor_marketplace.dart';
import '../inbox/chat_detail_screen.dart';

/// Status list for the customer's own service requests — mirrors the
/// existing "My Applications"/"My Leases" pattern. Previously there was no
/// way for a customer to even create one of these, let alone track it.
class MyServiceRequestsScreen extends StatefulWidget {
  const MyServiceRequestsScreen({super.key});

  @override
  State<MyServiceRequestsScreen> createState() => _MyServiceRequestsScreenState();
}

class _MyServiceRequestsScreenState extends State<MyServiceRequestsScreen> {
  List<PropertyServiceRequest>? _requests;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final requests = await ServicesRepository.instance.myPropertyRequests();
      if (!mounted) return;
      setState(() => _requests = requests);
    } catch (e) {
      if (!mounted) return;
      setState(() => _requests = const []);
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
        title: Text(context.tr('svcMyServiceRequests'), style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: _requests == null
            ? Center(child: CircularProgressIndicator(color: AppColors.primary))
            : RefreshIndicator(
                onRefresh: _load,
                child: _requests!.isEmpty
                    ? ListView(children: [
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 80.h),
                          child: Center(
                            child: Text("You haven't requested any services yet.",
                                style: TextStyle(color: cs.outline)),
                          ),
                        ),
                      ])
                    : ListView.separated(
                        padding: EdgeInsets.all(16.r),
                        itemCount: _requests!.length,
                        separatorBuilder: (_, __) => SizedBox(height: 10.h),
                        itemBuilder: (context, i) => _RequestCard(request: _requests![i]),
                      ),
              ),
      ),
    );
  }
}

class _RequestCard extends StatefulWidget {
  final PropertyServiceRequest request;
  const _RequestCard({required this.request});

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  bool _openingChat = false;

  Color _statusColor(String status) => switch (status) {
        'completed' => AppColors.success,
        'declined' || 'cancelled' => AppColors.error,
        'awaiting_assignment' || 'pending_approval' || 'awaiting_vendor_response' => AppColors.warning,
        _ => AppColors.primary,
      };

  Future<void> _openChat() async {
    final r = widget.request;
    final businessUserId = r.assignedBusinessUserId;
    final companyName = r.assignedCompanyName;
    if (businessUserId == null || companyName == null || _openingChat) return;
    setState(() => _openingChat = true);
    try {
      final conversation = await ChatRepository.instance.getOrCreateConversation(
        otherUserId: businessUserId,
        otherDisplayName: companyName,
        otherRole: 'vendor',
      );
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatDetailScreen(
            conversationId: conversation.id,
            name: companyName,
            otherUserId: businessUserId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorText(e))),
      );
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = widget.request;
    final canMessage = r.assignedBusinessUserId != null;
    return Container(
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
            children: [
              Expanded(
                child: Text(r.title,
                    style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w800, color: cs.onSurface)),
              ),
              SizedBox(width: 8.w),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: _statusColor(r.status).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(r.statusLabel,
                    style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: _statusColor(r.status))),
              ),
            ],
          ),
          SizedBox(height: 4.h),
          Row(
            children: [
              if (r.assignedCompanyName != null) ...[
                Flexible(
                  child: Text(r.assignedCompanyName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                ),
                Text('  •  ', style: TextStyle(fontSize: 12.sp, color: cs.outline)),
              ],
              Text(r.relativeAge(DateTime.now()), style: TextStyle(fontSize: 12.sp, color: cs.outline)),
            ],
          ),
          if (r.propertyLabel != null) ...[
            SizedBox(height: 2.h),
            Text(r.propertyLabel!, style: TextStyle(fontSize: 12.sp, color: cs.outline)),
          ],
          if (r.description?.trim().isNotEmpty ?? false) ...[
            SizedBox(height: 8.h),
            Text(r.description!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5.sp, color: cs.onSurfaceVariant, height: 1.35)),
          ],
          if (canMessage) ...[
            SizedBox(height: 10.h),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openingChat ? null : _openChat,
                icon: _openingChat
                    ? SizedBox(
                        width: 14.r,
                        height: 14.r,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                      )
                    : Icon(Icons.chat_bubble_outline, size: 16.r),
                label: Text(context.tr('svcMessageA0', {'a0': r.assignedCompanyName}),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(color: cs.outlineVariant),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.r)),
                  padding: EdgeInsets.symmetric(vertical: 9.h),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
