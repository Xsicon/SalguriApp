import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The phone's status bar (time, battery) and navigation bar, always
/// readable: dark icons over light pages, light icons over dark ones (dark
/// mode, or a coloured header). The bars themselves stay transparent so the
/// page's own colour shows behind them.
abstract final class SystemBars {
  /// For a light page: dark icons.
  static const onLight = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark, // Android
    statusBarBrightness: Brightness.light, // iOS: the background is light
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  /// For a dark page or a coloured header: light icons.
  static const onDark = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0xFF0A0A14),
    systemNavigationBarIconBrightness: Brightness.light,
  );

  /// What a page of this theme needs.
  static SystemUiOverlayStyle forTheme(Brightness brightness) => brightness == Brightness.dark ? onDark : onLight;

  /// The app-wide default under every page (pages with their own top bar,
  /// or a dark header, set their own on top of this).
  static Widget wrap(BuildContext context, Widget child) =>
      AnnotatedRegion<SystemUiOverlayStyle>(value: forTheme(Theme.of(context).brightness), child: child);
}
