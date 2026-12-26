import 'dart:convert';

import 'package:http/http.dart' as http;

import 'blasto_url.dart';
import 'domain.dart';

const qrLoginScheme = 'blasto';
const qrLoginHost = 'qr-login';
const qrRedeemPath = '/api/auth/qr/redeem';
const qrApprovePath = '/api/auth/qr/approve';

/// One Blasto Core QR login URI (`v=1`).
class QrLogin {
  const QrLogin({
    required this.core,
    required this.mode,
    this.code = '',
    this.challenge = '',
  });
  final String core, mode, code, challenge;
  bool get linksDevice => mode == 'link';
  bool get approvesDevice => mode == 'approve';
  String get host => Uri.parse(core).host;
}

/// Parses `blasto://qr-login?v=1&core=...`. The Core URL comes from the code.
QrLogin parseQrLogin(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      uri.scheme != qrLoginScheme ||
      uri.host != qrLoginHost ||
      uri.queryParameters['v'] != '1') {
    throw const FormatException('qr');
  }
  final core = normalizeBlastoUrl(uri.queryParameters['core'] ?? '');
  final mode = uri.queryParameters['mode'] ?? '';
  if (mode == 'link') {
    final code = (uri.queryParameters['code'] ?? '').trim();
    if (code.isEmpty) throw const FormatException('qr');
    return QrLogin(core: core, mode: mode, code: code);
  }
  if (mode == 'approve') {
    final challenge = (uri.queryParameters['challenge'] ?? '').trim();
    if (challenge.isEmpty) throw const FormatException('qr');
    return QrLogin(core: core, mode: mode, challenge: challenge);
  }
  throw const FormatException('qr');
}

String _text(Json data, List<String> keys) {
  for (final key in keys) {
    final value = data[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return '';
}

Json _payload(List<int> bytes) {
  try {
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map) return const {};
    final root = object(data);
    final nested = root['account'] ?? root['tokens'] ?? root['session'];
    return nested is Map ? {...root, ...object(nested)} : root;
  } on FormatException {
    return const {};
  }
}

/// Tokens and profile returned by Core after a device redeems a link code.
class QrRedeemed {
  const QrRedeemed({
    required this.accessToken,
    this.refreshToken = '',
    this.idToken = '',
    this.email = '',
    this.displayName = '',
    this.expiresAt = '',
    this.expiresIn = 0,
  });
  final String accessToken, refreshToken, idToken, email, displayName, expiresAt;
  final int expiresIn;
  bool get usesCore => idToken.isNotEmpty;
}

Future<Json> _post(
  http.Client client,
  Uri url,
  Json body, {
  String token = '',
}) async {
  final request = http.Request('POST', url)
    ..followRedirects = false
    ..headers['Accept'] = 'application/json'
    ..headers['Content-Type'] = 'application/json'
    ..bodyBytes = utf8.encode(jsonEncode(body));
  if (token.isNotEmpty) {
    request.headers['Authorization'] = 'Bearer $token';
  }
  final response = await client
      .send(request)
      .then(http.Response.fromStream)
      .timeout(const Duration(seconds: 15));
  final data = _payload(response.bodyBytes);
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw const FormatException('qr');
  }
  return data;
}

/// Redeems a signed-out device code at the Core URL from the QR payload.
Future<QrRedeemed> redeemQrLogin(
  String core,
  String code,
  http.Client client,
) async {
  final data = await _post(
    client,
    Uri.parse('$core$qrRedeemPath'),
    {'code': code},
  );
  final access = _text(data, const ['access_token', 'accessToken', 'token']);
  if (access.isEmpty) throw const FormatException('qr');
  final seconds = data['expires_in'] ?? data['expiresIn'];
  return QrRedeemed(
    accessToken: access,
    refreshToken: _text(data, const ['refresh_token', 'refreshToken']),
    idToken: _text(data, const ['id_token', 'idToken']),
    email: _text(data, const ['email']),
    displayName: _text(data, const ['displayName', 'display_name', 'name']),
    expiresAt: _text(data, const ['expiresAt', 'expires_at']),
    expiresIn: seconds is num && seconds > 0 ? seconds.toInt() : 0,
  );
}

/// Approves another device with the active account token.
Future<void> approveQrLogin(
  String core,
  String challenge,
  String token,
  http.Client client,
) async {
  if (token.isEmpty) throw const FormatException('qr');
  await _post(
    client,
    Uri.parse('$core$qrApprovePath'),
    {'challenge': challenge},
    token: token,
  );
}
