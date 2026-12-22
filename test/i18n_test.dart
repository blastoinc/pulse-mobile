import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_mobile/date_format.dart';
import 'package:pulse_mobile/l10n/app_localizations.dart';
import 'package:pulse_mobile/language.dart';

Map<String, dynamic> catalog(String lang) {
  final file = File('lib/l10n/app_$lang.arb');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  expect(data['@@locale'], lang);
  return data;
}

List<String> placeholders(String message) => RegExp(r'\{\{?\s*(\w+)\s*\}\}?')
    .allMatches(message)
    .map((m) => m[1]!)
    .toList()
  ..sort();

Iterable<File> get sources => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.contains('/l10n/'));

void main() {
  setUpAll(initializeDates);

  test('English and Spanish catalogs have complete key and argument parity',
      () {
    final en = catalog('en');
    final es = catalog('es');
    expect(en.keys.toSet(), es.keys.toSet());
    expect(
        AppLocalizations.supportedLocales, const [Locale('en'), Locale('es')]);
    for (final key in en.keys.where((k) => !k.startsWith('@'))) {
      for (final data in [en, es]) {
        final message = data[key] as String;
        expect(message.trim(), isNotEmpty, reason: key);
        final arguments = placeholders(message);
        expect(arguments, placeholders(en[key] as String), reason: key);
        final metadata = data['@$key']?['placeholders'] as Map?;
        expect(arguments.toSet(), metadata?.keys.toSet() ?? <String>{},
            reason: key);
      }
    }
    expect(placeholders('{{a}} {b} {a}'), ['a', 'a', 'b']);
  });

  test('Widget references resolve in both catalogs', () {
    final catalogs = SUPPORTED_LANGUAGES.map(catalog).toList();
    final references = RegExp(r'\bl10n\s*\.\s*(\w+)');
    for (final file in sources) {
      for (final match in references.allMatches(file.readAsStringSync())) {
        final key = match[1]!;
        if (key == 'localeName' || key == 'option') continue;
        for (final data in catalogs) {
          expect(data, contains(key), reason: file.path);
        }
      }
    }
  });

  test('Prefer explicit language, then weighted header or device, then en', () {
    expect(SUPPORTED_LANGUAGES, ['en', 'es']);
    expect(intlLocales, {'en': 'en-US', 'es': 'es-ES'});
    for (final tag in ['ES', 'es-419', ' es-MX ']) {
      expect(normalizeLanguage(tag), 'es');
    }
    expect(normalizeLanguage('en-GB'), 'en');
    expect(normalizeLanguage('fr'), isNull);
    expect(languageFromAcceptLanguage('fr, en;q=0.2, ES-mx;Q=0.9'), 'es');
    expect(languageFromAcceptLanguage('es;q=0.7,en;q=0.7'), 'es');
    expect(languageFromAcceptLanguage('en;q=0,es;q=bogus,*'), isNull);
    expect(resolveLanguage(['es'], preference: 'en-US'), 'en');
    expect(resolveLanguage(['en'], acceptLanguage: 'es'), 'es');
    expect(resolveLanguage(['fr', 'es-419', 'en']), 'es');
    expect(resolveLanguage(['de']), 'en');
  });

  test('Localized dates, clock conventions and fixed calendar values', () {
    final value = DateTime.utc(2026, 3, 14, 17, 8);
    expect(formatDate(value, 'en-US', numeric: true), '3/14/2026');
    expect(formatDate(value, 'es-ES', numeric: true), '14/3/2026');
    expect(formatTime(value, 'en'), matches(RegExp(r'^5:08[\s\u202f]+PM$')));
    expect(formatTime(value, 'es'), '17:08');
    for (final lang in SUPPORTED_LANGUAGES) {
      final date = formatDate(value, lang);
      final time = formatTime(value, lang);
      expect(
          formatDateTime(value, lang), allOf(contains(date), contains(time)));
      expect(formatDateOnly('2026-03-14', lang), date);
      expect(formatWallTime('17:08', lang), time);
    }
    expect(formatDate(value, 'es-MX'), '14 mar 2026');
    expect(formatDate(value, 'fr'), 'Mar 14, 2026');
  });

  test('UI uses shared formatters without English or raw ISO dates', () {
    final forbidden = RegExp(
        r'''\bDateFormat\b|toLocale(?:Date|Time)?String\s*\(\s*['"]en|'''
        r'''['"](?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|AM|PM)['"]|'''
        r'toIso8601String\(|toLocal\(\)\.toString\(');
    for (final file in sources) {
      if (file.path.endsWith('/date_format.dart')) continue;
      expect(file.readAsStringSync(), isNot(matches(forbidden)),
          reason: file.path);
    }
  });
}
