/// A support ticket — mirrors `Salgury.API.DTOs.SupportTicketDto`. The chat
/// itself is read/sent through the existing conversation endpoints using
/// [conversationId], not a ticket-specific messaging call.
class SupportTicket {
  final String id;
  final String requesterUserId;
  final String requesterName;
  final String? requesterEmail;
  final String conversationId;
  final String subject;
  final String? category;
  /// open | in_progress | resolved | closed
  final String status;
  final String? assignedAdminUserId;
  final String? assignedAdminName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? resolvedAt;
  final String? lastMessageText;
  final DateTime? lastMessageAt;

  const SupportTicket({
    required this.id,
    required this.requesterUserId,
    required this.requesterName,
    this.requesterEmail,
    required this.conversationId,
    required this.subject,
    this.category,
    required this.status,
    this.assignedAdminUserId,
    this.assignedAdminName,
    required this.createdAt,
    required this.updatedAt,
    this.resolvedAt,
    this.lastMessageText,
    this.lastMessageAt,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> j) => SupportTicket(
        id: j['id'] as String,
        requesterUserId: j['requester_user_id'] as String,
        requesterName: (j['requester_name'] as String?) ?? '',
        requesterEmail: j['requester_email'] as String?,
        conversationId: j['conversation_id'] as String,
        subject: (j['subject'] as String?) ?? '',
        category: j['category'] as String?,
        status: (j['status'] as String?) ?? 'open',
        assignedAdminUserId: j['assigned_admin_user_id'] as String?,
        assignedAdminName: j['assigned_admin_name'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
        updatedAt: DateTime.tryParse(j['updated_at'] as String? ?? '') ?? DateTime.now(),
        resolvedAt: j['resolved_at'] == null ? null : DateTime.tryParse(j['resolved_at'] as String),
        lastMessageText: j['last_message_text'] as String?,
        lastMessageAt:
            j['last_message_at'] == null ? null : DateTime.tryParse(j['last_message_at'] as String),
      );
}
