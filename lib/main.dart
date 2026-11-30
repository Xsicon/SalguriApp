import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:salguri_core/salguri_core.dart';
import 'core/l10n/app_localizations.dart';
import 'core/l10n/locale_notifier.dart';
import 'core/l10n/material_localizations_fallback.dart';
import 'core/constants/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_notifier.dart';
import 'features/auth/login_screen.dart';
import 'features/splash/splash_screen.dart';
import 'services/push_service.dart';

/// Global route observer so widgets can react when routes are pushed/popped.
final RouteObserver<ModalRoute<void>> routeObserver = RouteObserver<ModalRoute<void>>();

/// Lets non-widget code (push notification tap handlers) navigate without a
/// local BuildContext.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Dark icons until the first page says otherwise (white ones vanished on light pages).
  SystemChrome.setSystemUIOverlayStyle(SystemBars.onLight);
  await Salguri.start(AppKind.customer);
  await AppShell.lockPhonesToPortrait();
  themeNotifier = await ThemePreference.load();
  bindLocaleToAccount();
  _watchSession();
  // Doesn't block app start on push setup — registers/refreshes in the
  // background so a slow FCM handshake never delays first paint.
  unawaited(PushService.initialize());
  runApp(const SalguriApp());
}

/// The server can end a session (signed out everywhere, suspended) or
/// refuse this app version; both are handled here, wherever the person is.
void _watchSession() {
  final api = Salguri.instance.api;
  void toSignIn() {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  // Refused by the server (any 401, suspended): back to sign-in. Why
  // (signed out on all devices, suspended, deleted) shows on that screen
  // from auth.signOutNotice, which also covers a /me that says suspended.
  api.sessionEnded.listen((_) => toSignIn());
  final auth = Salguri.instance.auth;
  auth.signOutNotice.addListener(() {
    final notice = auth.signOutNotice.value;
    if (notice == null) return;
    toSignIn();
    final context = navigatorKey.currentContext;
    if (context != null && context.mounted) SalguriToast.warning(context, notice);
  });
  var updateShown = false;
  api.upgradeRequired.listen((_) {
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted || updateShown) return;
    updateShown = true;
    final l = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(title: Text(l.tr('updateRequiredTitle')), content: Text(l.tr('updateRequiredBody'))),
    );
  });
}

class SalguriApp extends StatelessWidget {
  const SalguriApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Sizes in the screens follow the screen only within limits (see
    // AppShell.boundedDesignSize): small phones don't get tiny text and
    // tablets don't get huge text. Phones stay upright.
    return LayoutBuilder(builder: (context, window) => ScreenUtilInit(
      designSize: AppShell.boundedDesignSize(window.biggest),
      minTextAdapt: true,
      // Text sizes are scaled once, for every text, in AppShell.clampTextScale.
      fontSizeResolver: AppShell.fontSizeAsWritten,
      builder: (context, child) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeNotifier,
        builder: (context, mode, _) {
          return ValueListenableBuilder<Locale>(
            valueListenable: localeNotifier,
            builder: (context, locale, _) {
              return MaterialApp(
                navigatorKey: navigatorKey,
                title: 'Salguri',
                debugShowCheckedModeBanner: false,
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: mode,
                locale: locale,
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  MaterialLocalizationsFallback(),
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  CupertinoLocalizationsFallback(),
                  GlobalCupertinoLocalizations.delegate,
                ],
                navigatorObservers: [routeObserver],
                builder: (context, child) {
                  // Colours read without a BuildContext follow the theme in use.
                  AppColors.syncBrightness(themeNotifier.isDark(context));
                  return SystemBars.wrap(context, AppShell.clampTextScale(context, _OfflineBanner(child: child!)));
                },
                home: const SplashScreen(),
              );
            },
          );
        },
      ),
    ));
  }
}

/// A strip at the top while the phone has no connection.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Salguri.instance.connection.online,
      builder: (context, online, _) => Column(
        children: [
          if (!online)
            Material(
              color: Colors.grey.shade800,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.cloud_off, color: Colors.white, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppLocalizations.of(context).tr('offlineBanner'),
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(child: MediaQuery.removePadding(context: context, removeTop: !online, child: child)),
        ],
      ),
    );
  }
}
