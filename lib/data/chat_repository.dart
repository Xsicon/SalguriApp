import 'dart:typed_data';

import 'package:salguri_core/salguri_core.dart';

import '../core/models/chat_message.dart';
import '../core/models/conversation.dart';
import '../core/models/public_profile.dart';
import '../core/models/review.dart';
import 'real_estate_repository.dart';
import 'services_repository.dart';

/// The customer's chats with businesses, on the new API (`/me/conversations`).
/// Conversations and messages keep an offline copy; messages written
/// offline wait on the phone and are sent once back online (they show as
/// they were written meanwhile). A customer writes to a business; there is
/// no directory of people to browse.
class ChatRepository {
  ChatRepository._();
  static final ChatRepository instance = ChatRepository._();

  Salguri get _salguri => Salguri.instance;
  ChatApi get _chat => _salguri.chat;

  String get _uid => _salguri.account?.uid ?? '';

  Conversation _conversation(Map<String, dynamic> j) {
    final last = DateTime.tryParse(j['last_message_at'] as String? ?? '')?.toLocal();
    final created = DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now();
    return Conversation(
      id: j['id'] as String,
      createdAt: created,
      updatedAt: last ?? created,
      lastMessageText: j['last_message_text'] as String?,
      lastMessageAt: last,
      unreadCount: (j['unread'] as num?)?.toInt() ?? 0,
      participants: [
        ConversationParticipant(
            userId: j['customer_uid'] as String? ?? _uid, displayName: j['customer_name'] as String? ?? '', role: 'customer'),
        ConversationParticipant(
          userId: j['business_id'] as String,
          displayName: j['business_name'] as String? ?? '',
          avatarUrl: j['business_logo_url'] as String?,
          role: 'agent',
          warning: AccountWarning.fromJson(j['business_warning'] as Map?),
        ),
      ],
    );
  }

  Conversation _group(Map<String, dynamic> j) {
    final last = DateTime.tryParse(j['last_message_at'] as String? ?? '')?.toLocal();
    final created = DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now();
    return Conversation(
      id: j['id'] as String,
      createdAt: created,
      updatedAt: last ?? created,
      lastMessageText: j['last_message_text'] as String?,
      lastMessageAt: last,
      unreadCount: (j['unread'] as num?)?.toInt() ?? 0,
      isGroup: true,
      // The group's title stands in for the other side in lists and headers.
      participants: [
        ConversationParticipant(userId: _uid, displayName: '', role: 'customer'),
        ConversationParticipant(userId: j['id'] as String, displayName: j['title'] as String? ?? '', role: 'group'),
      ],
    );
  }

  /// Chats with businesses and group chats together, latest first.
  Future<List<Conversation>> getConversations() async {
    final direct = [for (final c in await _chat.conversations()) _conversation(c)];
    List<Conversation> groups = const [];
    try {
      groups = [for (final g in await _chat.groups()) _group(g)];
    } catch (_) {
      // Groups are extra: the chats with businesses still show without them.
    }
    return [...direct, ...groups]
      ..sort((a, b) => (b.lastMessageAt ?? b.updatedAt).compareTo(a.lastMessageAt ?? a.updatedAt));
  }

  /// Opens the group for one of the customer's leases, jobs or service
  /// requests (contextType lease | job | service_request). Needs a connection.
  Future<Conversation> startGroup({required String contextType, required String contextId}) async =>
      _group(await _chat.startGroup(contextType, contextId));

  /// Opens the conversation with a business ([otherUserId] is the
  /// business's id), about [relatedType]/[relatedId] if given.
  Future<Conversation> getOrCreateConversation({
    required String otherUserId,
    String? otherDisplayName,
    String? otherAvatarUrl,
    String? otherRole,
    String? relatedType,
    String? relatedId,
    String? text,
  }) async =>
      _conversation(await _chat.start({
        'business_id': otherUserId,
        'related_type': relatedType,
        'related_id': relatedId,
        if (text != null && text.trim().isNotEmpty) 'text': text.trim(),
      }, label: text ?? ''));

  /// Oldest first, then the ones still waiting on this phone.
  Future<List<ChatMessage>> getMessages(String conversationId, {bool group = false}) async {
    final page = await _chat.messages(conversationId, group: group);
    return [
      for (final m in page.items.reversed)
        ChatMessage(
          id: m['id'] as String,
          conversationId: conversationId,
          senderId: m['sender_uid'] as String? ?? '',
          content: group && m['sender_uid'] != _uid && (m['sender_name'] as String? ?? '').isNotEmpty
              ? '${m['sender_name']}: ${m['text'] ?? ''}'
              : m['text'] as String? ?? '',
          imageUrl: m['image_url'] as String?,
          isRead: true,
          createdAt: DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        ),
      for (final item in _chat.pending(conversationId, group: group))
        ChatMessage(
          id: item.id,
          conversationId: conversationId,
          senderId: _uid,
          content: (item.body as Map<String, dynamic>?)?['text'] as String? ?? '',
          isRead: false,
          createdAt: item.createdAt.toLocal(),
        ),
    ];
  }

  /// Sends a message (and a photo or PDF, uploaded first); queued offline.
  Future<void> sendMessage(
          {required String conversationId,
          required String content,
          Uint8List? attachment,
          String extension = 'jpg',
          bool group = false,
          }) =>
      _chat.send(conversationId, text: content, image: attachment, imageExtension: extension, label: content, group: group);

  Future<void> markMessagesAsRead(String conversationId, {bool group = false}) =>
      _chat.read(conversationId, group: group);

  /// Businesses this customer blocked (blocks made offline included).
  Future<Set<String>> blockedBusinesses() => _chat.blocked();

  /// Blocks or unblocks a business; it isn't told. Queued offline.
  Future<void> setBlocked(String businessId, {required bool block}) => _chat.setBlocked(businessId, block: block);

  /// A business's public page (this device's copy offline).
  Future<PublicProfile> businessProfile(String businessId) async {
    final j = (await _salguri.cache.load('business/$businessId', () => _salguri.api.get('/public/businesses/$businessId'))).value
        as Map<String, dynamic>;
    return PublicProfile(
      id: j['id'] as String,
      fullName: j['name'] as String?,
      isBusiness: true,
      companyName: j['name'] as String?,
      businessType: switch (j['category']) {
        'asset_management' => 'property_manager',
        'operational_services' => 'service_provider',
        _ => null,
      },
      tagline: j['tagline'] as String?,
      yearsInBusiness: (j['years_in_business'] as num?)?.toInt(),
      phone: j['phone'] as String?,
      email: j['email'] as String?,
      officeAddress: j['city'] as String?,
      isVerified: j['verified'] as bool? ?? false,
      businessAvatarUrl: j['logo_url'] as String?,
      warning: AccountWarning.fromJson(j['warning'] as Map?),
    );
  }

  /// The reviews customers left a provider (this device's copy offline).
  Future<BusinessReviews> businessReviews(String businessId) async {
    final page = (await _salguri.cache.load('business/$businessId/reviews',
            () => _salguri.api.get('/public/businesses/$businessId/reviews', query: {'limit': 50})))
        .value as Map<String, dynamic>;
    final reviews = [
      for (final r in page['items'] as List)
        Review(
          id: (r as Map<String, dynamic>)['id'] as String,
          reviewerUserId: '',
          reviewerName: r['customer_name'] as String? ?? '',
          rating: (r['rating'] as num).toInt(),
          comment: r['comment'] as String?,
          createdAt: DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        ),
    ];
    return BusinessReviews(
      averageRating: reviews.isEmpty ? null : reviews.fold<int>(0, (s, r) => s + r.rating) / reviews.length,
      reviewCount: reviews.length,
      reviews: reviews,
    );
  }

  /// Businesses the customer deals with, to start a chat: who they rent
  /// from and the providers of their service requests. {id, full_name, role}.
  Future<List<Map<String, dynamic>>> businessesToContact() async {
    final found = <String, Map<String, dynamic>>{};
    try {
      for (final l in (await RealEstateRepository.instance.myLeases()).value) {
        found.putIfAbsent(l.businessId, () => {'id': l.businessId, 'full_name': l.propertyTitle, 'role': 'agent'});
      }
    } catch (_) {}
    try {
      for (final r in await ServicesRepository.instance.myRequests()) {
        if (r.assignedAgentId case final id?) {
          found.putIfAbsent(id, () => {'id': id, 'full_name': r.assignedAgentName ?? '', 'role': 'vendor'});
        }
      }
    } catch (_) {}
    return found.values.toList();
  }
}
