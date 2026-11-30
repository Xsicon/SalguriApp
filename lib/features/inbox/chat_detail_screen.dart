import '../../core/utils/error_text.dart';
import '../../data/chat_repository.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/chat_message.dart';
import '../../services/unread_badge_controller.dart';
import 'contact_profile_screen.dart';
import '../../core/widgets/warning_badge.dart';

/// File extensions the bubble/preview treat as "show it as an image".
/// Anything else picked (currently only PDFs are offered) renders as a
/// generic document chip instead.
const _kImageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'};

bool _looksLikeImage(String nameOrUrl) {
  final ext = nameOrUrl.split('.').last.toLowerCase().split('?').first;
  return _kImageExtensions.contains(ext);
}

/// An attachment the user picked but hasn't sent yet — held in memory
/// (never a file path, so it works on web too) until they hit Send.
class _PendingAttachment {
  final Uint8List bytes;
  final String fileName;
  final bool isImage;
  const _PendingAttachment({
    required this.bytes,
    required this.fileName,
    required this.isImage,
  });
}

class ChatDetailScreen extends StatefulWidget {
  /// Null when opening a brand-new chat that has no conversation yet — the
  /// row is only created (via [pendingOtherUserId]) once the first message
  /// is actually sent, so backing out beforehand leaves nothing behind.
  final String? conversationId;
  final String name;
  final String? avatarUrl;

  /// Required when [conversationId] is null — identifies who the first
  /// message should be sent to once the user actually sends one.
  final String? pendingOtherUserId;
  final String? pendingOtherRole;

  /// The other participant's user id, whether the conversation already
  /// exists or is still pending — used only to open their profile from the
  /// header (tap their name/avatar), never for sending. Callers with an
  /// existing conversation should pass its other participant's id here too,
  /// not just [pendingOtherUserId] (which is null once a conversation
  /// already exists).
  final String? otherUserId;

  /// A group chat (a lease or job with everyone on it): no profile or blocking.
  final bool group;

  /// The other side's active warning from the Salguri team (business_warning), for the header badge.
  final AccountWarning? warning;


  const ChatDetailScreen({
    super.key,
    required this.conversationId,
    required this.name,
    this.avatarUrl,
    this.pendingOtherUserId,
    this.pendingOtherRole,
    this.otherUserId,
    this.group = false,
    this.warning,
  }) : assert(
          conversationId != null || pendingOtherUserId != null,
          'Either conversationId or pendingOtherUserId must be provided',
        );

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  List<ChatMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  _PendingAttachment? _pendingAttachment;
  Timer? _poll;

  /// Falls back to [ChatDetailScreen.pendingOtherUserId] so a caller opening
  /// a brand-new chat doesn't have to pass the same id twice under two
  /// different names to also get a tappable profile header.
  String? get _profileUserId => widget.group ? null : widget.otherUserId ?? widget.pendingOtherUserId;

  /// The real conversation id once one exists — either passed in, or filled
  /// in the moment the first message is sent.
  String? _conversationId;

  String get _currentUserId => Salguri.instance.account?.uid ?? '';

  /// This customer blocked the business: no writing until unblocked (the
  /// history stays). Blocking works offline and is sent later.
  bool _blocked = false;

  Future<void> _loadBlocked() async {
    final id = _profileUserId;
    if (id == null) return;
    final blocked = (await ChatRepository.instance.blockedBusinesses()).contains(id);
    if (mounted && blocked != _blocked) setState(() => _blocked = blocked);
  }

  Future<void> _toggleBlocked() async {
    final id = _profileUserId;
    if (id == null) return;
    final block = !_blocked;
    if (block) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.tr('blockConfirmTitle')),
          content: Text(ctx.tr('blockConfirmBody')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: Text(ctx.tr('blockConversation')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _blocked = block);
    try {
      await ChatRepository.instance.setBlocked(id, block: block);
    } catch (e) {
      if (!mounted) return;
      setState(() => _blocked = !block);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  void initState() {
    super.initState();
    _conversationId = widget.conversationId;
    _loadBlocked();
    final id = _conversationId;
    if (id != null) {
      _loadMessages(id);
      _subscribeToMessages(id);
      _markRead(id);
    } else {
      // Nothing to load yet — this is a pending, not-yet-created chat.
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _loadMessages(String conversationId, {bool scroll = true}) async {
    try {
      final msgs = await ChatRepository.instance.getMessages(conversationId, group: widget.group);
      if (mounted) {
        setState(() {
          _messages = msgs;
          _isLoading = false;
        });
        if (scroll) _scrollToBottom();
      }
    } catch (e) {
      debugPrint('Error loading messages: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _subscribeToMessages(String conversationId) {
    // A few seconds' refresh instead of a live socket; offline, the last
    // copy and the messages waiting to be sent stay shown.
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) async {
      final before = _messages.length;
      await _loadMessages(conversationId, scroll: false);
      if (!mounted || _messages.length == before) return;
      _scrollToBottom();
      if (!_messages.last.isMine(_currentUserId)) _markRead(conversationId);
    });
  }

  /// Marking read doesn't touch the `conversations` table, so the inbox
  /// badge's realtime subscription (which only watches that table) would
  /// never learn about it — refresh it directly instead.
  Future<void> _markRead(String conversationId) async {
    await ChatRepository.instance.markMessagesAsRead(conversationId, group: widget.group);
    unawaited(UnreadBadgeController.instance.refresh());
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// First message in a brand-new chat — the conversation row is created
  /// now, not before. If the user had backed out before this point, nothing
  /// would ever have been created.
  /// The first message starts the conversation and goes with it; offline,
  /// both are kept and sent once back online (this throws a queued error).
  /// A photo or PDF with it follows as the next message.
  Future<String> _startConversation(String text) async {
    final conv = await ChatRepository.instance.getOrCreateConversation(otherUserId: widget.pendingOtherUserId!, text: text);
    _conversationId = conv.id;
    _subscribeToMessages(conv.id);
    return conv.id;
  }

  /// Sends whatever is queued up — the typed text, the picked attachment
  /// (if any), or both together in one message. Nothing leaves the device
  /// until this is called; picking a photo/document only stages a preview.
  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final attachment = _pendingAttachment;
    if ((text.isEmpty && attachment == null) || _isSending) return;

    _messageController.clear();
    setState(() {
      _isSending = true;
      _pendingAttachment = null;
    });

    try {
      final starting = _conversationId == null;
      final id = _conversationId ?? await _startConversation(text);
      if (!starting || attachment != null) {
        await ChatRepository.instance.sendMessage(
          conversationId: id,
          group: widget.group,
          content: starting ? '' : text,
          attachment: attachment?.bytes,
          extension: attachment == null ? 'jpg' : attachment.fileName.split('.').last.toLowerCase(),
        );
      }
      // Shown at once: sent, or waiting on this phone until back online.
      await _loadMessages(id);
    } catch (e) {
      debugPrint('Error sending message: $e');
      if (e is ApiError && e.isQueued) {
        // Offline first message: kept on this phone and sent later.
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
          if (attachment != null) setState(() => _pendingAttachment = attachment);
        }
        return;
      }
      if (mounted) {
        final l = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              attachment != null ? errorText(e) : l.tr('failedToSendMessage'),
            ),
          ),
        );
        // Let them retry without re-picking the file.
        if (attachment != null) {
          setState(() => _pendingAttachment = attachment);
        }
        if (text.isNotEmpty) _messageController.text = text;
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    final ext = picked.name.contains('.') ? picked.name.split('.').last : 'jpg';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}-attachment.$ext';
    if (!mounted) return;
    setState(() => _pendingAttachment = _PendingAttachment(
          bytes: bytes,
          fileName: fileName,
          isImage: true,
        ));
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null || !mounted) return;
    final safeName = file.name.replaceAll(RegExp(r'[^\w.\- ]'), '_');
    final fileName = '${DateTime.now().millisecondsSinceEpoch}-$safeName';
    setState(() => _pendingAttachment = _PendingAttachment(
          bytes: bytes,
          fileName: fileName,
          isImage: false,
        ));
  }

  Future<void> _pickAttachment() async {
    if (_isSending) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.r)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 8.h),
            ListTile(
              leading: const Icon(Icons.photo_outlined, color: AppColors.primary),
              title: Text(context.tr('photo')),
              onTap: () => Navigator.of(sheetContext).pop('photo'),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined, color: AppColors.primary),
              title: Text(context.tr('documentPdf')),
              onTap: () => Navigator.of(sheetContext).pop('document'),
            ),
            SizedBox(height: 8.h),
          ],
        ),
      ),
    );
    if (choice == 'photo') {
      await _pickPhoto();
    } else if (choice == 'document') {
      await _pickDocument();
    }
  }

  void _removePendingAttachment() => setState(() => _pendingAttachment = null);

  void _openFullImage(String url) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: _FullImageViewer(url: url),
        ),
      ),
    );
  }

  Future<void> _openAttachment(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('couldNotOpenFile'))),
      );
    }
  }

  String _formatTime(DateTime dt) {
    return DateFormat('h:mm a').format(dt.toLocal());
  }

  String? _dateDividerLabel(int index) {
    final msg = _messages[index];
    final msgDate = msg.createdAt.toLocal();
    final today = DateTime.now();

    if (index == 0) {
      return _dateLabel(msgDate, today);
    }

    final prevDate = _messages[index - 1].createdAt.toLocal();
    if (msgDate.year != prevDate.year ||
        msgDate.month != prevDate.month ||
        msgDate.day != prevDate.day) {
      return _dateLabel(msgDate, today);
    }
    return null;
  }

  String _dateLabel(DateTime date, DateTime today) {
    final l = AppLocalizations.of(context);
    if (date.year == today.year && date.month == today.month && date.day == today.day) {
      return l.tr('todayLabel');
    }
    final yesterday = today.subtract(const Duration(days: 1));
    if (date.year == yesterday.year &&
        date.month == yesterday.month &&
        date.day == yesterday.day) {
      return l.tr('yesterdayLabel');
    }
    return DateFormat('MMM d, yyyy').format(date).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(cs),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : _buildMessageList(cs, l),
            ),
            _buildInputBar(cs, l),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(ColorScheme cs) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          bottom: BorderSide(color: AppColors.primary.withValues(alpha: 0.1)),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Icon(Icons.arrow_back, color: cs.onSurface),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: InkWell(
              onTap: _profileUserId == null ? null : _openProfile,
              borderRadius: BorderRadius.circular(10.r),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20.r,
                    backgroundImage: widget.avatarUrl != null
                        ? CachedNetworkImageProvider(widget.avatarUrl!)
                        : null,
                    backgroundColor: cs.surfaceContainerHighest,
                    child: widget.avatarUrl == null
                        ? Icon(Icons.person, color: cs.outline, size: 20.r)
                        : null,
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Text(
                      widget.name,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.warning?.isActive ?? false) ...[
                    SizedBox(width: 6.w),
                    AppWarningBadge(warning: widget.warning, compact: true),
                  ],
                  if (_profileUserId != null)
                    Icon(Icons.chevron_right, color: cs.outline, size: 20.r),
                ],
              ),
            ),
          ),
          if (_profileUserId != null)
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: cs.onSurface),
              onSelected: (_) => _toggleBlocked(),
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  value: 'block',
                  child: Text(ctx.tr(_blocked ? 'unblockConversation' : 'blockConversation')),
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _openProfile() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ContactProfileScreen(
          userId: _profileUserId!,
          fallbackName: widget.name,
          fallbackAvatarUrl: widget.avatarUrl,
          fallbackWarning: widget.warning,
        ),
      ),
    );
  }

  Widget _buildMessageList(ColorScheme cs, AppLocalizations l) {
    if (_messages.isEmpty) {
      return Center(
        child: Text(
          l.tr('noMessagesYet'),
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15.sp),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.all(16.r),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final msg = _messages[index];
        final dividerLabel = _dateDividerLabel(index);

        return Column(
          children: [
            if (dividerLabel != null) ...[
              if (index > 0) SizedBox(height: 16.h),
              Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    dividerLabel,
                    style: TextStyle(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: cs.outline,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 16.h),
            ],
            Padding(
              padding: EdgeInsets.only(bottom: 12.h),
              child: msg.isMine(_currentUserId)
                  ? _buildSentBubble(msg, cs)
                  : _buildReceivedBubble(msg, cs),
            ),
          ],
        );
      },
    );
  }

  /// The image/document itself — tapping an image opens it full-screen
  /// (rather than the old fixed 192x128 cropped-cover thumbnail, which cut
  /// tall screenshots down to an unreadable sliver); a document opens in a
  /// new browser tab / the device's PDF viewer.
  Widget _buildAttachment(String url, ColorScheme cs) {
    if (_looksLikeImage(url)) {
      return GestureDetector(
        onTap: () => _openFullImage(url),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: 160.w, maxHeight: 240.h),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12.r),
            child: Image(image: CachedNetworkImageProvider(url),
              fit: BoxFit.cover,
              loadingBuilder: (_, child, progress) {
                if (progress == null) return child;
                return SizedBox(
                  width: 192.w,
                  height: 160.h,
                  child: const Center(
                    child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2),
                  ),
                );
              },
              errorBuilder: (_, _, _) => Container(
                width: 192.w,
                height: 128.h,
                color: cs.surfaceContainerHighest,
                child: Icon(Icons.broken_image_outlined, color: cs.outline, size: 32.r),
              ),
            ),
          ),
        ),
      );
    }
    return InkWell(
      onTap: () => _openAttachment(url),
      borderRadius: BorderRadius.circular(12.r),
      child: Container(
        width: 220.w,
        padding: EdgeInsets.all(10.r),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Row(
          children: [
            Icon(Icons.picture_as_pdf_outlined, color: cs.primary, size: 26.r),
            SizedBox(width: 10.w),
            Expanded(
              child: Text(
                'Document',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
              ),
            ),
            Icon(Icons.open_in_new, color: cs.outline, size: 16.r),
          ],
        ),
      ),
    );
  }

  Widget _buildReceivedBubble(ChatMessage msg, ColorScheme cs) {
    final hasText = msg.content.trim().isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        CircleAvatar(
          radius: 16.r,
          backgroundImage:
              widget.avatarUrl != null ? CachedNetworkImageProvider(widget.avatarUrl!) : null,
          backgroundColor: cs.surfaceContainerHighest,
          child: widget.avatarUrl == null
              ? Icon(Icons.person, color: cs.outline, size: 16.r)
              : null,
        ),
        SizedBox(width: 8.w),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasText)
                Container(
                  padding: EdgeInsets.all(12.r),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(16.r),
                      topRight: Radius.circular(16.r),
                      bottomRight: Radius.circular(16.r),
                    ),
                  ),
                  child: Text(
                    msg.content,
                    style: TextStyle(fontSize: 14.sp, color: cs.onSurface, height: 1.4),
                  ),
                ),
              if (msg.imageUrl != null) ...[
                if (hasText) SizedBox(height: 6.h),
                _buildAttachment(msg.imageUrl!, cs),
              ],
              SizedBox(height: 4.h),
              Padding(
                padding: EdgeInsets.only(left: 4.w),
                child: Text(
                  _formatTime(msg.createdAt),
                  style: TextStyle(fontSize: 10.sp, color: cs.outline),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSentBubble(ChatMessage msg, ColorScheme cs) {
    final hasText = msg.content.trim().isNotEmpty;
    return Align(
      alignment: Alignment.centerRight,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (hasText)
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            padding: EdgeInsets.all(12.r),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16.r),
                topRight: Radius.circular(16.r),
                bottomLeft: Radius.circular(16.r),
              ),
            ),
            child: Text(
              msg.content,
              style: TextStyle(fontSize: 14.sp, color: AppColors.white, height: 1.4),
            ),
          ),
        if (msg.imageUrl != null) ...[
          if (hasText) SizedBox(height: 6.h),
          _buildAttachment(msg.imageUrl!, cs),
        ],
        SizedBox(height: 4.h),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _formatTime(msg.createdAt),
              style: TextStyle(fontSize: 10.sp, color: cs.outline),
            ),
            if (msg.isRead) ...[
              SizedBox(width: 4.w),
              Icon(Icons.done_all, size: 14.r, color: AppColors.primary),
            ],
          ],
        ),
      ],
    ),
    );
  }

  Widget _buildInputBar(ColorScheme cs, AppLocalizations l) {
    if (_blocked) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(16.r),
        color: cs.surfaceContainerHighest,
        child: Text(
          l.tr('conversationBlocked'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant),
        ),
      );
    }
    final pending = _pendingAttachment;
    return Container(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          top: BorderSide(color: AppColors.primary.withValues(alpha: 0.05)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pending != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: EdgeInsets.all(6.r),
                margin: EdgeInsets.only(bottom: 8.h),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8.r),
                      child: pending.isImage
                          ? Image.memory(
                              pending.bytes,
                              width: 44.w,
                              height: 44.h,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 44.w,
                              height: 44.h,
                              color: cs.surface,
                              alignment: Alignment.center,
                              child: Icon(Icons.picture_as_pdf_outlined, color: cs.primary),
                            ),
                    ),
                    SizedBox(width: 8.w),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 160.w),
                      child: Text(
                        pending.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.sp, color: cs.onSurface),
                      ),
                    ),
                    IconButton(
                      onPressed: _isSending ? null : _removePendingAttachment,
                      icon: Icon(Icons.close, size: 18.r, color: cs.outline),
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.all(6.r),
                    ),
                  ],
                ),
              ),
            ),
          ],
          Container(
        padding: EdgeInsets.fromLTRB(8.w, 4.h, 8.w, 4.h),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(24.r),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: _isSending ? null : _pickAttachment,
              icon: Icon(Icons.add_circle_outline, color: cs.outline),
            ),
            Expanded(
              child: TextField(
                controller: _messageController,
                onSubmitted: (_) => _sendMessage(),
                decoration: InputDecoration(
                  hintText: l.tr('typeMessage'),
                  hintStyle: TextStyle(color: cs.outline, fontSize: 14.sp),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 8.h),
                  isDense: true,
                ),
                style: TextStyle(color: cs.onSurface, fontSize: 14.sp),
                maxLines: 4,
                minLines: 1,
                textInputAction: TextInputAction.send,
              ),
            ),
            GestureDetector(
              onTap: _isSending ? null : _sendMessage,
              child: Container(
                width: 40.w,
                height: 40.h,
                decoration: BoxDecoration(
                  color: _isSending ? AppColors.primary.withValues(alpha: 0.5) : AppColors.primary,
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: _isSending
                    ? Padding(
                        padding: EdgeInsets.all(10.r),
                        child: const CircularProgressIndicator(
                          color: AppColors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Icon(Icons.send, color: AppColors.white, size: 20.r),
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

/// Full-screen, pinch-to-zoom view of a chat image — reached by tapping an
/// image bubble, since the inline thumbnail alone can't show a tall
/// screenshot in full.
class _FullImageViewer extends StatelessWidget {
  final String url;
  const _FullImageViewer({required this.url});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // LayoutBuilder hands the image an explicit, screen-sized box up
            // front. Without this, InteractiveViewer gives its child
            // effectively unbounded constraints to measure against (it needs
            // the child's natural size to compute pan bounds), so a photo's
            // real pixel dimensions become its logical layout size — e.g. a
            // 3000px-wide photo renders 3000 logical pixels wide, many times
            // the phone's screen width, with no bounded box for `fit` to
            // resolve against. That's what showed as "rendering width fixed
            // to the image's width instead of the phone's width": the image
            // started already zoomed in past the edges of the screen.
            LayoutBuilder(
              builder: (context, constraints) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: SizedBox(
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  child: Image(image: CachedNetworkImageProvider(url),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 48,
                    ),
                    loadingBuilder: (_, child, progress) {
                      if (progress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    },
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
