import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'salguri.dart';

/// What both apps share around their screens: how sizes follow the screen,
/// the text-size limits, the phone portrait lock, the saved theme choice,
/// confirmations for leaving the app and signing out, and the language
/// switch that works before signing in.
abstract final class AppShell {
  /// The design the screens were drawn for.
  static const designSize = Size(390, 844);

  /// Sizes follow the screen only a little: on a small phone they shrink at
  /// most to these factors and on a large one grow at most to the upper
  /// ones, so text never gets tiny on a short phone or huge on a tablet.
  static const minWidthScale = 0.88, maxWidthScale = 1.1;

  /// Short phones (and phones with a large "display size" setting) may
  /// shrink heights further, so a screen that fits on the design phone
  /// fits on them too instead of needing to scroll.
  static const minHeightScale = 0.72, maxHeightScale = 1.1;

  /// The person's own text size setting (after halving its effect, see
  /// [personTextFactor]) stays within this range.
  static const minTextScale = 0.9, maxTextScale = 1.15;

  /// The design size that keeps the scale factors of a [screen] within the
  /// limits above (flutter_screenutil scales by screen / design).
  static Size boundedDesignSize(Size screen) {
    if (screen.isEmpty) return designSize;
    final w = (screen.width / designSize.width).clamp(minWidthScale, maxWidthScale);
    final h = (screen.height / designSize.height).clamp(minHeightScale, maxHeightScale);
    return Size(screen.width / w, screen.height / h);
  }

  /// How much all text follows the screen: by its width only (height made
  /// text tiny on short phones), within [minWidthScale]..[maxWidthScale].
  /// A 360-wide phone gets 0.92, the 390-wide design phone 1.0.
  static double screenTextFactor(Size screen) =>
      screen.width <= 0 ? 1.0 : (screen.width / designSize.width).clamp(minWidthScale, maxWidthScale);

  /// The phone's own text size setting, followed half as strongly and kept
  /// within [minTextScale]..[maxTextScale]: a phone set to 1.15 ("large",
  /// the default on many Android phones) gets 1.075, so text that needs to
  /// be bigger is, without breaking the layouts.
  static double personTextFactor(double setting) =>
      (1 + (setting - 1) * 0.5).clamp(minTextScale, maxTextScale);

  /// The one text size rule of the apps, applied once around every screen:
  /// every text (whatever way its size was written) is scaled by the
  /// screen factor times the person's factor, so text has the same
  /// proportion to the screen on every phone. On a tablet or computer
  /// (600 wide or more) the screen factor is 1.
  ///
  /// The apps' ScreenUtil leaves `.sp` unscaled (fontSizeResolver), so
  /// nothing is scaled twice.
  static Widget clampTextScale(BuildContext context, Widget child) {
    final size = MediaQuery.sizeOf(context);
    final setting = MediaQuery.textScalerOf(context).scale(100) / 100;
    final screen = size.shortestSide >= 600 ? 1.0 : screenTextFactor(size);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(screen * personTextFactor(setting))),
      child: child,
    );
  }

  /// For ScreenUtilInit: `.sp` is the size as written; [clampTextScale]
  /// does all the scaling, for `.sp` and plain sizes alike.
  static double fontSizeAsWritten(num fontSize, Object _) => fontSize.toDouble();

  /// Phones stay upright; tablets and desktops may turn.
  static Future<void> lockPhonesToPortrait() async {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final shortest = view.physicalSize.shortestSide / view.devicePixelRatio;
    if (shortest > 0 && shortest < 600) {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }
}

/// The light, dark or follow-the-phone choice, kept on the device.
class ThemePreference extends ValueNotifier<ThemeMode> {
  ThemePreference._(this._prefs, super.value);

  static const _key = 'salguri.theme_mode';
  final SharedPreferences _prefs;

  /// Loads the saved choice; [legacyDark] is an earlier light/dark switch to carry over.
  static Future<ThemePreference> load({bool? legacyDark}) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    final mode = switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => legacyDark == null ? ThemeMode.system : (legacyDark ? ThemeMode.dark : ThemeMode.light),
    };
    return ThemePreference._(prefs, mode);
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    await _prefs.setString(_key, mode.name);
  }

  /// Whether the screens are dark now, following the phone when the choice is "system".
  bool isDark(BuildContext context) =>
      value == ThemeMode.dark || (value == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);
}

/// The words of the shared confirmations, from each app's translations.
class ShellTexts {
  const ShellTexts({
    required this.exitTitle,
    required this.exitBody,
    required this.exit,
    required this.signOutTitle,
    required this.signOutBody,
    required this.signOutPending,
    required this.signOut,
    required this.cancel,
  });

  final String exitTitle, exitBody, exit, signOutTitle, signOutBody, signOut, cancel;

  /// "{count} actions are still waiting to be sent..." with {count} filled in.
  final String signOutPending;
}

/// On the first screen of a flow (sign in, home), Back asks before closing
/// the app instead of closing it at once. Elsewhere Back works as usual.
class ConfirmExit extends StatelessWidget {
  const ConfirmExit({super.key, required this.texts, required this.child, this.onBack});

  final ShellTexts texts;
  final Widget child;

  /// A step back inside the screen first (e.g. from another tab to Home):
  /// return true when it handled Back.
  final bool Function()? onBack;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (onBack?.call() == true) return;
          final navigator = Navigator.of(context);
          if (navigator.canPop()) {
            navigator.pop();
            return;
          }
          final leave = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(texts.exitTitle),
              content: Text(texts.exitBody),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(texts.cancel)),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(texts.exit)),
              ],
            ),
          );
          if (leave == true) await SystemNavigator.pop();
        },
        child: child,
      );
}

/// Asks before signing out, and says so when actions written offline are
/// still waiting (they are kept and sent at the next sign-in on this device).
Future<bool> confirmSignOut(BuildContext context, ShellTexts texts) async {
  final pending = Salguri.isStarted ? Salguri.instance.outbox.pending : 0;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(texts.signOutTitle),
      content: Text(pending > 0 ? '${texts.signOutBody}\n\n${texts.signOutPending.replaceAll('{count}', '$pending')}' : texts.signOutBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(texts.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(texts.signOut)),
      ],
    ),
  );
  return ok == true;
}

/// The language switch, usable on any screen, signed in or not: a small
/// pill with a globe and "EN" or "SO" that opens a menu with the full
/// names (English, Soomaali). The choice is kept on the device and, once
/// signed in, on the account.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, this.color});

  /// The text and icon colour, e.g. white over a coloured header; the theme's by default.
  final Color? color;

  static const names = {'en': 'English', 'so': 'Soomaali'};

  /// Stands in before Salguri.start (widget tests of single screens).
  static final _unstarted = ValueNotifier('en');

  @override
  Widget build(BuildContext context) {
    final language = Salguri.isStarted ? Salguri.instance.language : _unstarted;
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<String>(
      valueListenable: language,
      builder: (context, current, _) {
        final fg = color ?? scheme.onSurface;
        return PopupMenuButton<String>(
          key: const Key('language-button'),
          tooltip: names[current],
          initialValue: current,
          position: PopupMenuPosition.under,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onSelected: (code) => Salguri.isStarted ? Salguri.instance.setLanguage(code) : language.value = code,
          itemBuilder: (_) => [
            for (final e in names.entries)
              PopupMenuItem(
                value: e.key,
                height: 40,
                child: Row(children: [
                  SizedBox(
                    width: 26,
                    // The app's own font, from its text theme.
                    child: Text(e.key.toUpperCase(),
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(fontWeight: FontWeight.w800, color: scheme.primary, fontSize: 11)),
                  ),
                  Expanded(child: Text(e.value, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 12.5, color: scheme.onSurface))),
                  if (e.key == current) Icon(Icons.check_rounded, size: 16, color: scheme.primary),
                ]),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.fromLTRB(7, 3, 4, 3),
            decoration: BoxDecoration(
              color: fg.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: fg.withValues(alpha: 0.22)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.language_rounded, size: 15, color: fg),
              const SizedBox(width: 4),
              Text(current.toUpperCase(), style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.5)),
              Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: fg),
            ]),
          ),
        );
      },
    );
  }
}

/// iPhone-style widgets have no Somali texts in Flutter: use English ones for Somali.
class CupertinoLocalizationsFallback extends LocalizationsDelegate<CupertinoLocalizations> {
  const CupertinoLocalizationsFallback();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'so';

  @override
  Future<CupertinoLocalizations> load(Locale locale) => DefaultCupertinoLocalizations.load(locale);

  @override
  bool shouldReload(covariant LocalizationsDelegate<CupertinoLocalizations> old) => false;
}
