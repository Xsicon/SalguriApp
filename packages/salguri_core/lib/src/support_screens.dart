import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'api/api_error.dart';
import 'support.dart';

/// The words the support screens show, from each app's own translations.
class SupportTexts {
  const SupportTexts({
    required this.title,
    required this.intro,
    required this.liveChat,
    required this.liveChatHint,
    required this.liveChatClosed,
    required this.request,
    required this.requestHint,
    required this.yourConversations,
    required this.noConversations,
    required this.subject,
    required this.message,
    required this.send,
    required this.cancel,
    required this.typeMessage,
    required this.typing,
    required this.waitingForAgent,
    required this.chattingWith,
    required this.today,
    required this.yesterday,
    required this.offline,
    required this.closed,
    required this.endChat,
    required this.endChatConfirm,
    required this.notSent,
    required this.retry,
    required this.remove,
    required this.statusWaiting,
    required this.statusActive,
    required this.statusResolved,
    required this.statusClosed,
    required this.noPins,
    required this.liveLabel,
    required this.requestLabel,
    required this.attachPhoto,
  });

  final String title, intro, liveChat, liveChatHint, liveChatClosed, request, requestHint, yourConversations, noConversations;
  final String subject, message, send, cancel, typeMessage, typing, waitingForAgent;

  /// "{name} from Salguri support".
  final String Function(String name) chattingWith;
  final String today, yesterday, offline, closed, endChat, endChatConfirm, notSent, retry, remove;
  final String statusWaiting, statusActive, statusResolved, statusClosed, noPins, liveLabel, requestLabel, attachPhoto;

  String status(String s) => switch (s) {
        'active' => statusActive,
        'resolved' => statusResolved,
        'closed' => statusClosed,
        _ => statusWaiting,
      };
}

/// Picks a photo for a message: its bytes and extension, or null if cancelled.
typedef SupportPickImage = Future<({Uint8List bytes, String extension})?> Function(BuildContext context);

/// Wide screens (desktop) get the content centred at a readable width.
Widget _readable(Widget child) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: child));

/// Contact Salguri support: chat with a representative while one is online,
/// or send a request the team answers later; with the person's earlier
/// conversations below.
class SupportCenterScreen extends StatefulWidget {
  const SupportCenterScreen({super.key, required this.api, required this.texts, this.topic, this.pickImage});

  final SupportApi api;
  final SupportTexts texts;

  /// customer_app or business_app.
  final String? topic;
  final SupportPickImage? pickImage;

  @override
  State<SupportCenterScreen> createState() => _SupportCenterScreenState();
}

class _SupportCenterScreenState extends State<SupportCenterScreen> {
  bool _live = false;
  bool _starting = false;
  List<Map<String, dynamic>> _conversations = const [];
  bool _loading = true;

  SupportTexts get t => widget.texts;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final availability = await widget.api.availability();
    List<Map<String, dynamic>> list = _conversations;
    try {
      list = await widget.api.conversations();
    } on ApiError {
      // Offline with nothing kept yet.
    }
    if (!mounted) return;
    setState(() {
      _live = availability['live_chat'] == true;
      _conversations = list;
      _loading = false;
    });
  }

  Future<void> _start(String kind) async {
    final subject = TextEditingController();
    final message = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(kind == 'live' ? t.liveChat : t.request),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (kind == 'request')
              TextField(controller: subject, maxLength: 150, decoration: InputDecoration(labelText: t.subject)),
            TextField(
              controller: message,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 4000,
              decoration: InputDecoration(labelText: t.message),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, message.text.trim().isNotEmpty), child: Text(t.send)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _starting = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final started = await widget.api.start(
        kind: kind,
        text: message.text.trim(),
        topic: widget.topic,
        subject: subject.text.trim().isEmpty ? null : subject.text.trim(),
      );
      final id = (started['conversation'] as Map<String, dynamic>)['id'] as String;
      if (!mounted) return;
      await navigator.push(MaterialPageRoute(builder: (_) => SupportChatScreen(api: widget.api, id: id, texts: t, pickImage: widget.pickImage)));
    } on ApiError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _starting = false);
      unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(t.title)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _readable(ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.intro, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            _Option(
              icon: Icons.chat_bubble_outline,
              title: t.liveChat,
              subtitle: _live ? t.liveChatHint : t.liveChatClosed,
              filled: true,
              onTap: _live && !_starting ? () => _start('live') : null,
            ),
            const SizedBox(height: 12),
            _Option(
              icon: Icons.description_outlined,
              title: t.request,
              subtitle: t.requestHint,
              onTap: _starting ? null : () => _start('request'),
            ),
            const SizedBox(height: 12),
            Text(t.noPins, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.outline)),
            const SizedBox(height: 24),
            Text(t.yourConversations, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (_conversations.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text(t.noConversations, style: TextStyle(color: scheme.outline)))
            else
              for (final c in _conversations) _ConversationTile(c: c, texts: t, onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => SupportChatScreen(api: widget.api, id: c['id'] as String, texts: t, pickImage: widget.pickImage)));
                unawaited(_load());
              }),
          ],
        )),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.title, required this.subtitle, this.onTap, this.filled = false});

  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final background = filled && enabled ? scheme.primary : scheme.surface;
    final foreground = filled && enabled ? scheme.onPrimary : scheme.onSurface;
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: filled && enabled ? null : Border.all(color: scheme.outlineVariant),
          ),
          child: Row(children: [
            Icon(icon, color: enabled ? (filled ? foreground : scheme.primary) : scheme.outline),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: enabled ? foreground : scheme.outline)),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(fontSize: 13, color: enabled ? foreground.withValues(alpha: 0.75) : scheme.outline)),
              ]),
            ),
            Icon(Icons.chevron_right, color: enabled ? foreground.withValues(alpha: 0.7) : scheme.outlineVariant),
          ]),
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.c, required this.texts, required this.onTap});

  final Map<String, dynamic> c;
  final SupportTexts texts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final last = c['last_message'] as Map<String, dynamic>?;
    final unread = (c['unread_for_requester'] as num?)?.toInt() ?? 0;
    final at = DateTime.tryParse(last?['created_at'] as String? ?? c['updated_at'] as String? ?? '')?.toLocal();
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: scheme.outlineVariant)),
      child: ListTile(
        onTap: onTap,
        leading: Icon(c['kind'] == 'live' ? Icons.chat_bubble_outline : Icons.description_outlined, color: scheme.primary),
        title: Text(c['subject'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(last?['text'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (at != null) Text(_shortTime(at, texts), style: TextStyle(fontSize: 11, color: scheme.outline)),
          const SizedBox(height: 4),
          unread > 0
              ? CircleAvatar(radius: 10, backgroundColor: scheme.primary, child: Text('$unread', style: TextStyle(fontSize: 11, color: scheme.onPrimary)))
              : Text(texts.status(c['status'] as String? ?? ''), style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

String _shortTime(DateTime at, SupportTexts t) {
  final now = DateTime.now();
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return DateFormat.Hm().format(at);
  if (day == today.subtract(const Duration(days: 1))) return t.yesterday;
  return DateFormat('d MMM').format(at);
}

/// One support conversation: messages with their times and delivery ticks,
/// "typing..." while an agent writes, the connection state, and a composer
/// that keeps working offline.
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key, required this.api, required this.id, required this.texts, this.pickImage});

  final SupportApi api;
  final String id;
  final SupportTexts texts;
  final SupportPickImage? pickImage;

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> with WidgetsBindingObserver {
  late final SupportSession _session = SupportSession(widget.api, widget.id);
  final _text = TextEditingController();

  SupportTexts get t => widget.texts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_changed);
    _session.open();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _session.visible = state == AppLifecycleState.resumed;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_changed);
    _session.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    await _session.send(text: text);
  }

  Future<void> _attach() async {
    final picked = await widget.pickImage!(context);
    if (picked == null) return;
    await _session.send(text: _text.text.trim().isEmpty ? null : _text.text.trim(), image: picked.bytes, imageExtension: picked.extension);
    _text.clear();
  }

  Future<void> _end() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(t.endChatConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t.endChat)),
        ],
      ),
    );
    if (ok == true) await _session.close();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = _session;
    final subtitle = s.agentTyping
        ? t.typing
        : s.agentName == null && !s.closed
            ? t.waitingForAgent
            : t.status(s.status);
    final messages = s.messages;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.agentName == null ? t.title : t.chattingWith(s.agentName!), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(subtitle, style: TextStyle(fontSize: 12, color: s.agentTyping ? scheme.primary : scheme.onSurfaceVariant)),
        ]),
        actions: [
          if (!s.closed && !s.loading) IconButton(tooltip: t.endChat, onPressed: _end, icon: const Icon(Icons.close)),
        ],
      ),
      body: _readable(Column(children: [
        if (s.offline)
          Container(
            width: double.infinity,
            color: scheme.errorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(t.offline, style: TextStyle(color: scheme.onErrorContainer, fontSize: 13)),
          ),
        Expanded(
          child: s.loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  itemCount: messages.length + (s.agentTyping ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (s.agentTyping && i == 0) return _TypingRow(text: t.typing);
                    final index = messages.length - 1 - (i - (s.agentTyping ? 1 : 0));
                    final m = messages[index];
                    final previous = index > 0 ? messages[index - 1] : null;
                    final newDay = previous == null || !_sameDay(previous.createdAt, m.createdAt);
                    return Column(children: [
                      if (newDay) _DayChip(text: _dayLabel(m.createdAt)),
                      _Bubble(
                        m: m,
                        texts: t,
                        read: m.mine && m.seq > 0 && m.seq <= s.teamReadSeq,
                        delivered: m.mine && m.seq > 0 && m.seq <= s.teamDeliveredSeq,
                        onRetry: m.failed ? () => s.retry(m.id) : null,
                        onRemove: m.failed ? () => s.discard(m.id) : null,
                      ),
                    ]);
                  },
                ),
        ),
        if (s.closed)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: scheme.surfaceContainerHighest,
            child: Text(t.closed, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
          )
        else
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (widget.pickImage != null)
                  IconButton(tooltip: t.attachPhoto, onPressed: _attach, icon: const Icon(Icons.photo_outlined)),
                Expanded(
                  child: CallbackShortcuts(
                    bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 4000,
                      textInputAction: TextInputAction.newline,
                      onChanged: (_) => s.typing(),
                      decoration: InputDecoration(
                        hintText: t.typeMessage,
                        counterText: '',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(tooltip: t.send, onPressed: _send, icon: const Icon(Icons.send)),
              ]),
            ),
          ),
      ])),
    );
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  String _dayLabel(DateTime at) {
    final now = DateTime.now();
    if (_sameDay(at, now)) return t.today;
    if (_sameDay(at, now.subtract(const Duration(days: 1)))) return t.yesterday;
    return DateFormat('d MMMM y').format(at);
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ),
    );
  }
}

class _TypingRow extends StatelessWidget {
  const _TypingRow({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Text(text, style: TextStyle(fontStyle: FontStyle.italic, fontSize: 13, color: Theme.of(context).colorScheme.primary)),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.texts, required this.read, required this.delivered, this.onRetry, this.onRemove});

  final SupportMessage m;
  final SupportTexts texts;
  final bool read, delivered;
  final VoidCallback? onRetry, onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final time = DateFormat.Hm().format(m.createdAt);
    if (m.sender == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 24),
        child: Text('${m.text ?? ''}  ·  $time', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: scheme.onSurfaceVariant)),
      );
    }
    final mine = m.mine;
    final background = mine ? scheme.primary : scheme.surfaceContainerHighest;
    final foreground = mine ? scheme.onPrimary : scheme.onSurface;
    final tick = !mine
        ? null
        : m.failed
            ? Icon(Icons.error_outline, size: 14, color: scheme.error)
            : m.pending
                ? Icon(Icons.schedule, size: 13, color: foreground.withValues(alpha: 0.7))
                : Icon(read || delivered ? Icons.done_all : Icons.done, size: 14,
                    color: read ? Colors.lightBlueAccent : foreground.withValues(alpha: 0.7));
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78 > 520 ? 520 : MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (!mine && (m.senderName ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(m.senderName!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: scheme.primary)),
              ),
            if (m.imageUrl != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(m.imageUrl!, height: 180, fit: BoxFit.cover)),
              ),
            if ((m.text ?? '').isNotEmpty) SelectableText(m.text!, style: TextStyle(color: foreground, height: 1.35)),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(time, style: TextStyle(fontSize: 11, color: foreground.withValues(alpha: 0.7))),
              if (tick != null) ...[const SizedBox(width: 4), tick],
            ]),
            if (m.failed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(m.error ?? texts.notSent, style: TextStyle(fontSize: 12, color: foreground)),
                  TextButton(onPressed: onRetry, style: TextButton.styleFrom(foregroundColor: foreground), child: Text(texts.retry)),
                  TextButton(onPressed: onRemove, style: TextButton.styleFrom(foregroundColor: foreground), child: Text(texts.remove)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
