import 'package:flutter/widgets.dart';
import 'translations_en.dart';
import 'translations_so.dart';

class AppLocalizations {
  final Locale locale;
  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<Locale> supportedLocales = [
    Locale('en'),
    Locale('so'),
  ];

  late final Map<String, String> _strings =
      locale.languageCode == 'so' ? translationsSo : translationsEn;

  /// The text for [key] in the current language, with {name} placeholders
  /// filled from [args].
  String tr(String key, [Map<String, Object?> args = const {}]) {
    var text = _strings[key] ?? key;
    for (final e in args.entries) {
      text = text.replaceAll('{${e.key}}', '${e.value ?? ''}');
    }
    return text;
  }
}

extension Translate on BuildContext {
  String tr(String key, [Map<String, Object?> args = const {}]) => AppLocalizations.of(this).tr(key, args);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      ['en', 'so'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}
