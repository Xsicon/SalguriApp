import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'notification_center.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:salguri_core/salguri_core.dart';

import '../features/notifications/notifications_screen.dart';
import '../main.dart' show navigatorKey;
import 'unread_badge_controller.dart';

/// Runs when a push arrives while the app is backgrounded or terminated.
/// Must be a top-level function — the plugin invokes it on a separate
/// isolate that has no access to any app state built up in `main()`.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: SalguriConfig.fromEnvironment(AppKind.customer).firebaseOptions);
}

/// Wires up Firebase Cloud Messaging: requests permission, registers this
/// device's Firebase Installation ID with the backend (`PUT
/// /me/devices/current`, through salguri_core, at every sign-in and change),
/// and shows a local notification — with sound — for messages that arrive
/// while the app is in the foreground (FCM does not surface a system
/// notification for foreground messages on its own). Tapping a notification,
/// in any app state, opens the Notifications page.
class PushService {
  PushService._();

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  static bool get _somali => Salguri.instance.language.value == 'so';

  static String get _channelName => _somali ? 'Fariimaha' : 'Messages';
  static String get _channelText => _somali ? 'Fariimaha cusub' : 'New chat messages';

  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    // Firebase itself was started by Salguri.start in main().
    FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);

    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(AndroidNotificationChannel('messages', _channelName, description: _channelText, importance: Importance.high));

    await _local.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) => _open(),
    );

    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen(_showForegroundNotification);
    FirebaseMessaging.onMessageOpenedApp.listen((_) => _open());

    // App launched by tapping a notification while fully terminated.
    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) unawaited(_open());

    FirebaseMessaging.instance.onRegistered.listen(_sendId);

    try {
      await FirebaseMessaging.instance.register();
      // onRegistered fires only when Firebase first registers this install
      // (or its id changes), not at every start: an app updated over an
      // install that registered before never hears it again. Asking for the
      // id directly makes sure the backend always has it.
      await _sendId(await FirebaseInstallations.instance.getId());
    } catch (e) {
      debugPrint('[push] registration failed: $e');
    }
  }

  /// salguri_core sends it with this device's registration now, and again
  /// at every sign-in and whenever it comes back online.
  static Future<void> _sendId(String id) async {
    try {
      await Salguri.instance.registerPushToken(id);
    } catch (e) {
      debugPrint('[push] registerPushToken failed: $e');
    }
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ?? message.data['title'] as String? ?? (_somali ? 'Fariin cusub' : 'New message');
    final body = notification?.body ?? message.data['body'] as String? ?? '';
    await _local.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'messages',
          _channelName,
          channelDescription: _channelText,
          importance: Importance.high,
          priority: Priority.high,
          // No explicit `sound:` override — plays the channel's default
          // (system) notification sound.
        ),
        iOS: const DarwinNotificationDetails(presentSound: true, presentAlert: true),
      ),
    );
    unawaited(UnreadBadgeController.instance.refresh());
    // The open app shows it at once: the list and the bell are read again.
    unawaited(NotificationCenter.instance.refresh());
  }

  /// A tap can start the app, so the navigator may not be there yet.
  static Future<NavigatorState?> _navigator() async {
    for (var i = 0; i < 20; i++) {
      final nav = navigatorKey.currentState;
      if (nav != null) return nav;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return null;
  }

  /// The Notifications page lists what arrived and opens each one's screen.
  static Future<void> _open() async {
    unawaited(UnreadBadgeController.instance.refresh());
    final nav = await _navigator();
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    unawaited(nav.push(MaterialPageRoute(builder: (_) => const NotificationsScreen())));
  }
}
