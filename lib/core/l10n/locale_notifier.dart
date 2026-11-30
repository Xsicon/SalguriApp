import 'package:flutter/widgets.dart';
import 'package:salguri_core/salguri_core.dart';

/// The app's language, for MaterialApp. It follows the language kept by
/// salguri_core, which the account shares (notifications and emails come in it).
final ValueNotifier<Locale> localeNotifier = ValueNotifier(const Locale('en'));

/// Called once at start-up, after Salguri.start.
void bindLocaleToAccount() {
  final language = Salguri.instance.language;
  void apply() => localeNotifier.value = Locale(language.value);
  apply();
  language.addListener(apply);
}

/// Changes the language here and on the account. [code] is "en" or "so".
Future<void> setAppLanguage(String code) => Salguri.instance.setLanguage(code);

/// "English" or "Somali", as the language pickers name them.
String get appLanguageName => Salguri.instance.language.value == 'so' ? 'Somali' : 'English';
