import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

void main() {
  test('dates follow the language, Somali included', () async {
    await SalguriDates.initialize();
    final day = DateTime(2026, 10, 26);

    SalguriDates.useLanguage('so');
    expect(DateFormat.yMMMMd().format(day), 'Oktoobar 26, 2026');
    expect(DateFormat.EEEE().format(day), 'Isniin');

    SalguriDates.useLanguage('en');
    expect(DateFormat.yMMMMd().format(day), 'October 26, 2026');
  });

  test('numbers and money format while the app is in Somali', () async {
    await SalguriDates.initialize();
    SalguriDates.useLanguage('so');
    addTearDown(() => SalguriDates.useLanguage('en'));

    expect(NumberFormat.decimalPattern().format(1250), '1,250');
    expect(NumberFormat('#,##0.##').format(1250.5), '1,250.5');
    expect(NumberFormat.simpleCurrency(name: 'USD', decimalDigits: 0).format(1250), '\$1,250');
  });
}
