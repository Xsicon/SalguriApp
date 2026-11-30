import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/l10n/app_localizations.dart';

/// Support with the Salguri team (requests and live chat), on the screens
/// shared by both apps, in this app's words.
SupportTexts supportTexts(BuildContext context) {
  String tr(String key) => context.tr(key);
  return SupportTexts(
    title: tr('supTitle'),
    intro: tr('supIntro'),
    liveChat: tr('supLiveChat'),
    liveChatHint: tr('supLiveChatHint'),
    liveChatClosed: tr('supLiveChatClosed'),
    request: tr('supRequest'),
    requestHint: tr('supRequestHint'),
    yourConversations: tr('supYourConversations'),
    noConversations: tr('supNoConversations'),
    subject: tr('supSubject'),
    message: tr('supMessage'),
    send: tr('supSend'),
    cancel: tr('supCancel'),
    typeMessage: tr('supTypeMessage'),
    typing: tr('supTyping'),
    waitingForAgent: tr('supWaitingForAgent'),
    chattingWith: (name) => tr('supChattingWith').replaceAll('{name}', name),
    today: tr('supToday'),
    yesterday: tr('supYesterday'),
    offline: tr('supOffline'),
    closed: tr('supClosed'),
    endChat: tr('supEndChat'),
    endChatConfirm: tr('supEndChatConfirm'),
    notSent: tr('supNotSent'),
    retry: tr('supRetry'),
    remove: tr('supRemove'),
    statusWaiting: tr('supStatusWaiting'),
    statusActive: tr('supStatusActive'),
    statusResolved: tr('supStatusResolved'),
    statusClosed: tr('supStatusClosed'),
    noPins: tr('supNoPins'),
    liveLabel: tr('supLiveLabel'),
    requestLabel: tr('supRequestLabel'),
    attachPhoto: tr('supAttachPhoto'),
  );
}

Future<({Uint8List bytes, String extension})?> _pickImage(BuildContext context) async {
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
  if (picked == null) return null;
  final name = picked.name.toLowerCase();
  return (bytes: await picked.readAsBytes(), extension: name.contains('.') ? name.split('.').last : 'jpg');
}

/// The support centre: start a live chat or a request, see earlier conversations.
Future<void> openSupportCenter(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(
    builder: (ctx) => SupportCenterScreen(api: Salguri.instance.support, texts: supportTexts(ctx), topic: 'customer_app', pickImage: _pickImage)));

/// One support conversation, for instance from a notification.
Future<void> openSupportChat(BuildContext context, String id) => Navigator.of(context).push(MaterialPageRoute(
    builder: (ctx) => SupportChatScreen(api: Salguri.instance.support, id: id, texts: supportTexts(ctx), pickImage: _pickImage)));
