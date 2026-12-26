import 'dart:convert';

import 'package:http/http.dart' as http;

import 'core_sso.dart';
import 'domain.dart';

/// Pulse origin and optional Core issuer resolved from a customer Blasto URL.
class BlastoEndpoints {
  const BlastoEndpoints({
    required this.entered,
    required this.pulse,
    this.core,
  });
  final String entered, pulse;
  final String? core;
}

bool _loopback(String host) => host == 'localhost' || host == '127.0.0.1';

/// Adds https when omitted, strips trailing slashes and keeps a trusted origin.
String normalizeBlastoUrl(String raw) {
  var value = raw.trim().replaceFirst(RegExp(r'/+$'), '');
  if (value.isEmpty) {
    throw const FormatException('empty');
  }
  if (!value.contains('://')) {
    value = 'https://$value';
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      !const ['https', 'http'].contains(uri.scheme)) {
    throw const FormatException('bad');
  }
  final scheme =
      uri.scheme == 'http' && !_loopback(uri.host) ? 'https' : uri.scheme;
  final defaultPort = scheme == 'https' ? 443 : 80;
  final port = uri.hasPort && uri.port != defaultPort ? ':${uri.port}' : '';
  return '$scheme://${uri.host}$port';
}

String _origin(Uri uri, String host) {
  final defaultPort = uri.scheme == 'https' ? 443 : 80;
  final port = uri.hasPort && uri.port != defaultPort ? ':${uri.port}' : '';
  return '${uri.scheme}://$host$port';
}

List<String> _pulseCandidates(Uri entered) {
  final host = entered.host;
  final found = <String>{_origin(entered, host)};
  if (host.startsWith('core.')) {
    found.add(_origin(entered, 'pulse.${host.substring(5)}'));
  } else if (host.startsWith('blasto.')) {
    found.add(_origin(entered, 'pulse.${host.substring(7)}'));
  } else if (!host.startsWith('pulse.')) {
    found.add(_origin(entered, 'pulse.$host'));
  }
  return found.toList();
}

Future<Json> _json(http.Client client, Uri url) async {
  try {
    final response = await client
        .get(url, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 10));
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    return data is Map ? object(data) : const {};
  } on Exception {
    return const {};
  }
}

Future<bool> _isPulse(String origin, http.Client client) async {
  for (final path in const ['/api/auth/session', '/api/auth/me']) {
    final data = await _json(client, Uri.parse('$origin$path'));
    if (data['api_version']?.toString() == '1') return true;
  }
  return false;
}

Future<String?> _coreFromPulse(String pulse, http.Client client) async {
  try {
    if (!await usesCore(pulse, client)) return null;
    return (await CoreProvider.find(pulse, client)).issuer;
  } on Exception {
    return null;
  }
}

Future<String?> _coreIssuer(String origin, http.Client client) async {
  try {
    return (await CoreProvider.discover(origin, client)).issuer;
  } on Exception {
    return null;
  }
}

/// Finds Pulse and Core from the customer's Blasto URL or a sibling host.
Future<BlastoEndpoints> resolveBlastoUrl(
  String raw,
  http.Client client,
) async {
  final entered = normalizeBlastoUrl(raw);
  final uri = Uri.parse(entered);

  for (final pulse in _pulseCandidates(uri)) {
    if (!await _isPulse(pulse, client)) continue;
    return BlastoEndpoints(
      entered: entered,
      pulse: pulse,
      core: await _coreFromPulse(pulse, client),
    );
  }

  var core = await _coreIssuer(entered, client);
  if (core == null && uri.host.startsWith('blasto.')) {
    core = await _coreIssuer(
        _origin(uri, 'core.${uri.host.substring(7)}'), client);
  }
  if (core != null) {
    for (final pulse in _pulseCandidates(uri)) {
      if (pulse == entered || !await _isPulse(pulse, client)) continue;
      return BlastoEndpoints(entered: entered, pulse: pulse, core: core);
    }
  }

  throw const FormatException('missing');
}
