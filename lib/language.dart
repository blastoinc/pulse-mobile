// ignore_for_file: constant_identifier_names

const SUPPORTED_LANGUAGES = ['en', 'es'];
const DEFAULT_LANGUAGE = 'en';
const intlLocales = {'en': 'en-US', 'es': 'es-ES'};

String? normalizeLanguage(Object? tag) {
  if (tag is! String) return null;
  final primary = tag.trim().toLowerCase().split(RegExp('[-_]')).first;
  return SUPPORTED_LANGUAGES.contains(primary) ? primary : null;
}

String? languageFromAcceptLanguage(String? header) {
  String? best;
  var highest = 0.0;
  for (final entry in (header ?? '').split(',')) {
    final parts = entry.split(';');
    final language = normalizeLanguage(parts.first);
    if (language == null) continue;
    var weight = 1.0;
    for (final parameter in parts.skip(1)) {
      final pair = parameter.split('=');
      if (pair.first.trim().toLowerCase() == 'q') {
        weight = double.tryParse(pair.last.trim()) ?? 0;
      }
    }
    if (weight > highest && weight <= 1) {
      highest = weight;
      best = language;
    }
  }
  return best;
}

String resolveLanguage(Iterable<String> devices,
        {String? preference, String? acceptLanguage}) =>
    normalizeLanguage(preference) ??
    languageFromAcceptLanguage(acceptLanguage) ??
    devices.map(normalizeLanguage).whereType<String>().firstOrNull ??
    DEFAULT_LANGUAGE;
