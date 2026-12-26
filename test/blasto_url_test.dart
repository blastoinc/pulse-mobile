import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_mobile/blasto_url.dart';
import 'package:pulse_mobile/core_sso.dart';
import 'package:pulse_mobile/server.dart';
import 'package:shared_preferences/shared_preferences.dart';

const pulse = 'https://pulse.customer.example';
const core = 'https://core.customer.example';

void main() {
  test('Never defaults a customer install to a hosted Blasto domain', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ServerStore(await SharedPreferences.getInstance());
    expect(store.url, isEmpty);
    expect(store.blastoUrl, isEmpty);
    expect(store.url, isNot(contains('blasto.dev')));
  });

  test('Adds https, strips slashes and keeps a saved customer host', () {
    expect(normalizeBlastoUrl('blasto.yourdomain.com'),
        'https://blasto.yourdomain.com');
    expect(normalizeBlastoUrl(' https://pulse.customer.example/ '),
        'https://pulse.customer.example');
    expect(normalizeBlastoUrl('http://localhost:8787/'), 'http://localhost:8787');
    expect(() => normalizeBlastoUrl(''), throwsFormatException);
  });

  test('Resolves Pulse and Core from a Pulse, Core or base host', () async {
    final client = MockClient((request) async {
      http.Response json(Map<String, Object?> data, [int status = 200]) =>
          http.Response(jsonEncode(data), status,
              headers: {'content-type': 'application/json'});
      if (request.url.origin == core) {
        if (request.url.path == '/.well-known/openid-configuration') {
          return json({
            'issuer': core,
            'authorization_endpoint': '$core/authorize',
            'token_endpoint': '$core/token',
            'code_challenge_methods_supported': ['S256'],
          });
        }
        return json({}, 404);
      }
      if (request.url.origin == pulse) {
        return switch (request.url.path) {
          '/api/auth/session' => json({
              'api_version': '1',
              'sso_enabled': true,
              'sso_login_url': coreLoginPath,
            }),
          '/api/auth/me' => json({
              'api_version': '1',
              'sso_enabled': true,
              'sso_login_url': coreLoginPath,
            }, 401),
          coreLoginPath => http.Response('', 302,
              headers: {'location': '$core/authorize?client_id=pulse'}),
          _ => json({'api_version': '1'}),
        };
      }
      return json({}, 404);
    });

    final fromPulse = await resolveBlastoUrl(pulse, client);
    expect(fromPulse.pulse, pulse);
    expect(fromPulse.core, core);

    final fromCore = await resolveBlastoUrl('core.customer.example', client);
    expect(fromCore.pulse, pulse);
    expect(fromCore.core, core);

    final fromBase = await resolveBlastoUrl('customer.example', client);
    expect(fromBase.pulse, pulse);
    expect(fromBase.core, core);

    final fromBlasto = await resolveBlastoUrl('blasto.customer.example', client);
    expect(fromBlasto.pulse, pulse);
    expect(fromBlasto.core, core);
  });

  test('Finds Pulse when the optional session endpoint is absent', () async {
    final client = MockClient((request) async {
      http.Response json(Map<String, Object?> data, [int status = 200]) =>
          http.Response(jsonEncode(data), status,
              headers: {'content-type': 'application/json'});
      if (request.url.origin == pulse && request.url.path == '/api/auth/me') {
        return json({'api_version': '1'}, 401);
      }
      return json({}, 404);
    });
    final found = await resolveBlastoUrl(pulse, client);
    expect(found.pulse, pulse);
  });
}
