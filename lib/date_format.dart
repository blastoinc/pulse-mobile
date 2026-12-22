import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'language.dart';

Future<void> initializeDates() => initializeDateFormatting();

String _locale(String language) =>
    intlLocales[normalizeLanguage(language) ?? DEFAULT_LANGUAGE]!
        .replaceAll('-', '_');

String formatDate(DateTime value, String language, {bool numeric = false}) {
  final locale = _locale(language);
  return (numeric ? DateFormat.yMd(locale) : DateFormat.yMMMd(locale))
      .format(value);
}

String formatTime(DateTime value, String language) =>
    DateFormat.jm(_locale(language)).format(value);

String formatDateTime(DateTime value, String language,
    {String Function(String, String)? join}) {
  if (join != null) {
    return join(formatDate(value, language), formatTime(value, language));
  }
  return DateFormat.yMMMd(_locale(language)).add_jm().format(value);
}

String formatDateOnly(String date, String language) =>
    formatDate(DateTime.parse('${date}T12:00:00Z'), language);

String formatWallTime(String time, String language) =>
    formatTime(DateTime.parse('2000-01-01T${time}Z'), language);
