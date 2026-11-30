// Renders the first screens at phone and tablet sizes, with normal and the
// largest allowed text, in light and dark, in English and Somali, using the
// app's own sizing rules, and fails on any layout overflow.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:salguri/core/l10n/app_localizations.dart';
import 'package:salguri/core/l10n/material_localizations_fallback.dart';
import 'package:salguri/core/theme/app_theme.dart';
import 'package:salguri/features/auth/forgot_password_screen.dart';
import 'package:salguri/features/auth/login_screen.dart';
import 'package:salguri/features/auth/reset_password_screen.dart';
import 'package:salguri/features/auth/verify_reset_code_screen.dart';
import 'package:salguri/features/auth/sign_up_screen.dart';
import 'package:salguri/features/onboarding/onboarding_screen.dart';

const devices = {
  'iPhone SE 1st (320x568)': Size(320, 568),
  'iPhone SE 2/3 (375x667)': Size(375, 667),
  'small Android (360x640)': Size(360, 640),
  'Pixel 7 (412x915)': Size(412, 915),
  'tablet (800x1280)': Size(800, 1280),
  'tablet landscape (1280x800)': Size(1280, 800),
};

void main() {
  final screens = <String, Widget Function()>{
    'guide': () => const OnboardingScreen(),
    'login': () => const LoginScreen(),
    'sign up': () => const SignUpScreen(),
    'forgot password': () => const ForgotPasswordScreen(),
    'verification': () => const VerifyResetCodeScreen(email: 'someone.with.a.long.name@example.com'),
    'reset password': () => const ResetPasswordScreen(email: 'someone@example.com', resetToken: 't'),
  };

  for (final screen in screens.entries) {
    for (final device in devices.entries) {
      for (final textScale in [1.0, 2.0]) {
        for (final dark in [false, true]) {
          for (final lang in ['en', 'so']) {
            testWidgets('${screen.key} | ${device.key} | text x$textScale | ${dark ? 'dark' : 'light'} | $lang', (tester) async {
              tester.view.physicalSize = device.value * 3;
              tester.view.devicePixelRatio = 3;
              tester.platformDispatcher.textScaleFactorTestValue = textScale;
              addTearDown(() {
                tester.view.reset();
                tester.platformDispatcher.clearTextScaleFactorTestValue();
              });
              final overflows = <String>[];
              final previous = FlutterError.onError;
              FlutterError.onError = (details) {
                final text = details.exceptionAsString();
                if (text.contains('overflowed')) {
                  final where = RegExp(r'(\w+\.dart):(\d+)').allMatches(details.toString())
                      .map((m) => '${m.group(1)}:${m.group(2)}').where((w) => !w.startsWith('layout_test')).toSet().join(', ');
                  overflows.add('${text.split(String.fromCharCode(10)).first} at $where');
                }
              };
              await tester.pumpWidget(ScreenUtilInit(
                designSize: AppShell.boundedDesignSize(device.value),
                minTextAdapt: true,
                builder: (context, _) => MaterialApp(
                  theme: AppTheme.lightTheme,
                  darkTheme: AppTheme.darkTheme,
                  themeMode: dark ? ThemeMode.dark : ThemeMode.light,
                  locale: Locale(lang),
                  supportedLocales: AppLocalizations.supportedLocales,
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    MaterialLocalizationsFallback(),
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    CupertinoLocalizationsFallback(),
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  builder: (context, child) => AppShell.clampTextScale(context, child!),
                  home: screen.value(),
                ),
              ));
              await tester.pump(const Duration(milliseconds: 600));
              FlutterError.onError = previous;
              expect(overflows, isEmpty);
            });
          }
        }
      }
    }
  }

  testWidgets('guide: Skip sits at the right edge', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ScreenUtilInit(
      designSize: AppShell.boundedDesignSize(const Size(390, 844)),
      builder: (context, _) => MaterialApp(
        theme: AppTheme.lightTheme,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const OnboardingScreen(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    final skip = find.byType(TextButton).first;
    expect(tester.getTopRight(skip).dx, greaterThan(390 - 40));
  });
}
