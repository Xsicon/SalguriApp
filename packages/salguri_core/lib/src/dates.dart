import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/date_symbols.dart';
import 'package:intl/date_time_patterns.dart';
import 'package:intl/intl.dart';
import 'package:intl/number_symbols_data.dart';

/// Dates and times in the person's language. The intl package has no
/// Somali, so its month and day names are defined here (on English's
/// patterns); [Intl.defaultLocale] then follows the app's language, so
/// every DateFormat and NumberFormat without an explicit locale speaks it.
abstract final class SalguriDates {
  static Future<void> initialize() async {
    await initializeDateFormatting('en');
    final en = dateTimeSymbolMap()['en'] as DateSymbols;
    initializeDateFormattingCustom(locale: 'so', symbols: _somali(en), patterns: dateTimePatternMap()['en']!);
    // Numbers are written as in English; without this every NumberFormat
    // made while the app is in Somali fails with "Invalid locale".
    numberFormatSymbols['so'] = numberFormatSymbols['en']!;
  }

  /// "en" or "so".
  static void useLanguage(String code) => Intl.defaultLocale = code == 'so' ? 'so' : 'en';

  static const _months = [
    'Janaayo', 'Febraayo', 'Maarso', 'Abriil', 'May', 'Juun',
    'Luulyo', 'Ogost', 'Sebtembar', 'Oktoobar', 'Nofembar', 'Desembar',
  ];
  static const _shortMonths = ['Jan', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Lul', 'Ogs', 'Seb', 'Okt', 'Nof', 'Dis'];
  static const _narrowMonths = ['J', 'F', 'M', 'A', 'M', 'J', 'L', 'O', 'S', 'O', 'N', 'D'];
  // Sunday first, as intl orders them.
  static const _weekdays = ['Axad', 'Isniin', 'Talaado', 'Arbaco', 'Khamiis', 'Jimco', 'Sabti'];
  static const _shortWeekdays = ['Axd', 'Isn', 'Tal', 'Arb', 'Kha', 'Jim', 'Sab'];
  static const _narrowWeekdays = ['A', 'I', 'T', 'A', 'Kh', 'J', 'S'];

  static DateSymbols _somali(DateSymbols en) => DateSymbols(
        NAME: 'so',
        ERAS: const ['CK', 'CD'],
        ERANAMES: const ['Ciise Hortii', 'Ciise Dabadii'],
        NARROWMONTHS: _narrowMonths,
        STANDALONENARROWMONTHS: _narrowMonths,
        MONTHS: _months,
        STANDALONEMONTHS: _months,
        SHORTMONTHS: _shortMonths,
        STANDALONESHORTMONTHS: _shortMonths,
        WEEKDAYS: _weekdays,
        STANDALONEWEEKDAYS: _weekdays,
        SHORTWEEKDAYS: _shortWeekdays,
        STANDALONESHORTWEEKDAYS: _shortWeekdays,
        NARROWWEEKDAYS: _narrowWeekdays,
        STANDALONENARROWWEEKDAYS: _narrowWeekdays,
        SHORTQUARTERS: const ['R1', 'R2', 'R3', 'R4'],
        QUARTERS: const ['Rubaca 1aad', 'Rubaca 2aad', 'Rubaca 3aad', 'Rubaca 4aad'],
        AMPMS: const ['GH', 'GD'],
        DATEFORMATS: en.DATEFORMATS,
        TIMEFORMATS: en.TIMEFORMATS,
        AVAILABLEFORMATS: en.AVAILABLEFORMATS,
        FIRSTDAYOFWEEK: 5, // Saturday, as in Somalia
        WEEKENDRANGE: const [3, 4], // Thursday and Friday
        FIRSTWEEKCUTOFFDAY: en.FIRSTWEEKCUTOFFDAY,
        DATETIMEFORMATS: en.DATETIMEFORMATS,
      );
}
