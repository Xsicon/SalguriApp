import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// The kind of event a notification represents. Mirrors the backend's
/// `notifications.type` column (see `NotificationService.NotifyAsync` call
/// sites) — drives the leading icon/color here and how the host screen
/// routes when the user taps it.
enum AppNotificationType { message, application, lease, deposit, service, viewing, support, moderation, offer, deal, system }

AppNotificationType appNotificationTypeFromString(String? raw) => switch (raw) {
      'message' => AppNotificationType.message,
      'application' => AppNotificationType.application,
      'lease' => AppNotificationType.lease,
      'deposit' || 'payment' => AppNotificationType.deposit,
      'inspection' => AppNotificationType.lease,
      'service' => AppNotificationType.service,
      'viewing' => AppNotificationType.viewing,
      'support' => AppNotificationType.support,
      'moderation' || 'warning' => AppNotificationType.moderation,
      'offer' => AppNotificationType.offer,
      'deal' => AppNotificationType.deal,
      _ => AppNotificationType.system,
    };

extension AppNotificationTypeUi on AppNotificationType {
  IconData get icon => switch (this) {
        AppNotificationType.message => Icons.chat_bubble_outline,
        AppNotificationType.application => Icons.assignment_outlined,
        AppNotificationType.lease => Icons.description_outlined,
        AppNotificationType.deposit => Icons.account_balance_wallet_outlined,
        AppNotificationType.service => Icons.handyman_outlined,
        AppNotificationType.viewing => Icons.event_outlined,
        AppNotificationType.support => Icons.support_agent,
        AppNotificationType.moderation => Icons.warning_amber_rounded,
        AppNotificationType.offer => Icons.local_offer_outlined,
        AppNotificationType.deal => Icons.handshake_outlined,
        AppNotificationType.system => Icons.info_outline,
      };

  Color get color => switch (this) {
        AppNotificationType.message => const Color(0xFF0EA5E9),
        AppNotificationType.application => AppColors.primary,
        AppNotificationType.lease => AppColors.success,
        AppNotificationType.deposit => AppColors.warning,
        AppNotificationType.service => const Color(0xFF8B5CF6),
        AppNotificationType.viewing => AppColors.primary,
        AppNotificationType.support => AppColors.primary,
        AppNotificationType.moderation => const Color(0xFFD97706),
        AppNotificationType.offer => AppColors.primary,
        AppNotificationType.deal => AppColors.success,
        AppNotificationType.system => AppColors.textMuted,
      };
}

class AppNotification {
  final String id;
  final AppNotificationType type;
  final String title;
  final String body;
  final DateTime time;
  final bool read;

  /// Related record id (conversation/application/lease id) for routing.
  final String? targetId;

  /// What it is about exactly (rent_due, quote_received, lease_ready_to_sign…): picks its icon.
  final String key;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.time,
    this.read = false,
    this.targetId,
    this.key = '',
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        type: appNotificationTypeFromString(j['type'] as String?),
        title: (j['title'] as String?) ?? '',
        body: (j['body'] as String?) ?? '',
        time: DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        read: (j['read'] as bool?) ?? false,
        targetId: (j['related_id'] ?? j['related_entity_id']) as String?,
        key: j['key'] as String? ?? '',
      );

  AppNotification copyWith({bool? read}) => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        time: time,
        read: read ?? this.read,
        targetId: targetId,
        key: key,
      );

  /// Short relative age, e.g. "now", "5m", "3h", "2d" ([nowLabel] for under a minute).
  String relativeTime(DateTime now, {String nowLabel = 'now'}) {
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return nowLabel;
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    return '${diff.inDays}d';
  }
}

/// The icon and colour for a notification's exact subject, so a rent
/// reminder, a quote and a technician on the way each look like what they are.
extension AppNotificationLook on AppNotification {
  IconData get icon {
    final k = key;
    if (k.startsWith('rent_overdue')) return Icons.event_busy_outlined;
    if (k.startsWith('rent_')) return Icons.payments_outlined;
    if (k.startsWith('receipt_') || k.startsWith('payment_')) return Icons.receipt_long_outlined;
    if (k == 'lease_ready_to_sign' || k.startsWith('lease_signed')) return Icons.draw_outlined;
    if (k.startsWith('lease_renewal')) return Icons.autorenew_rounded;
    if (k.startsWith('lease_termination') || k == 'lease_terminated' || k == 'lease_ended') return Icons.logout_rounded;
    if (k.startsWith('lease_')) return Icons.description_outlined;
    if (k.startsWith('inspection')) return Icons.fact_check_outlined;
    if (k.startsWith('quote_')) return Icons.request_quote_outlined;
    if (k == 'service_job_en_route') return Icons.directions_car_outlined;
    if (k == 'service_job_arrived') return Icons.location_on_outlined;
    if (k == 'service_job_completed') return Icons.task_alt_rounded;
    if (k == 'service_job_parts_needed' || k == 'service_job_on_hold') return Icons.pause_circle_outline;
    if (k.contains('unmatched')) return Icons.search_off_rounded;
    if (k.contains('cancelled') || k.contains('declined')) return Icons.cancel_outlined;
    if (k.startsWith('maintenance_')) return Icons.build_outlined;
    if (k.startsWith('service_')) return Icons.handyman_outlined;
    if (k.startsWith('viewing_confirmed')) return Icons.event_available_outlined;
    if (k.startsWith('viewing_')) return Icons.event_outlined;
    if (k == 'application_approved') return Icons.verified_outlined;
    if (k == 'application_rejected' || k == 'application_closed') return Icons.unpublished_outlined;
    if (k.startsWith('application_')) return Icons.assignment_outlined;
    if (k.startsWith('saved_search') || k.startsWith('price_')) return Icons.notifications_active_outlined;
    return type.icon;
  }

  Color get color {
    final k = key;
    if (k.startsWith('rent_overdue') || k.contains('rejected') || k.contains('cancelled') || k.contains('unmatched')) return AppColors.error;
    if (k.contains('approved') || k.contains('confirmed') || k.endsWith('completed') || k == 'lease_fully_signed') return AppColors.success;
    if (k.startsWith('rent_') || k.startsWith('quote_') || k.contains('parts_needed') || k.contains('on_hold')) return AppColors.warning;
    return type.color;
  }
}
