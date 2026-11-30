import 'package:flutter_test/flutter_test.dart';
import 'package:salguri/core/l10n/translations_en.dart';
import 'package:salguri/core/l10n/translations_so.dart';

void main() {
  test('every text exists in English and Somali', () {
    expect(translationsSo.keys.toSet(), translationsEn.keys.toSet());
  });

  test('no text is left empty', () {
    expect(translationsEn.entries.where((e) => e.value.trim().isEmpty), isEmpty);
    expect(translationsSo.entries.where((e) => e.value.trim().isEmpty), isEmpty);
  });
}
