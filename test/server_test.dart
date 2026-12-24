import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_mobile/domain.dart';
import 'package:pulse_mobile/server.dart';

void main() {
  PulseClient mock(String method, String path, Json result,
      {Json? body, String token = 'session'}) {
    final client = PulseClient('https://pulse.blasto.dev/', token: token,
        client: MockClient((request) async {
      expect(request.method, method);
      expect(request.url.toString(), 'https://pulse.blasto.dev/api/$path');
      expect(request.headers['authorization'],
          token.isEmpty ? isNull : 'Bearer $token');
      if (body != null) {
        expect(jsonDecode(request.body), body);
      }
      return http.Response(jsonEncode({'api_version': '1', ...result}),
          method == 'POST' ? 201 : 200);
    }));
    addTearDown(client.close);
    return client;
  }

  test('Theme preference syncs through Pulse profile theme', () async {
    final api = PulseClient('https://pulse.blasto.dev', token: 'session',
        client: MockClient((request) async {
      expect(request.url.path, '/api/profile/theme');
      if (request.method == 'PUT') {
        expect(jsonDecode(request.body), {'theme_preference': 'dark'});
        return http.Response(
            '{"api_version":"1","theme_preference":"dark","synced":true}', 200);
      }
      expect(request.method, 'GET');
      return http.Response(
          '{"api_version":"1","theme_preference":"light","synced":true}', 200);
    }));
    addTearDown(api.close);
    expect(await api.readThemePreference(),
        (preference: 'light', synced: true));
    expect(await api.saveThemePreference('dark'),
        (preference: 'dark', synced: true));
  });
  test('Older Pulse servers without profile theme keep the local choice',
      () async {
    final api = PulseClient('https://pulse.blasto.dev', token: 'session',
        client: MockClient((request) async =>
            http.Response('{"api_version":"1","error":"Not found"}', 404)));
    addTearDown(api.close);
    expect(await api.readThemePreference(), isNull);
  });
  test('Language sync uses additive Pulse settings and request headers',
      () async {
    final api = PulseClient('https://pulse.blasto.dev',
        client: MockClient((request) async {
      expect(request.url.path, '/api/settings');
      expect(request.headers['accept-language'], 'es');
      expect(request.method, 'PATCH');
      expect(jsonDecode(request.body),
          {'preferred_language': 'es', 'locale': 'es'});
      return http.Response(
          '{"api_version":"1","settings":{"preferred_language":"es-MX"}}', 200);
    }), language: 'es');
    addTearDown(api.close);
    await api.saveLanguage('es');
    expect(api.accountLanguage, 'es');
  });
  test('Account preference wins over negotiated locale', () async {
    final api = mock('GET', 'auth/me', {
      'user': {'preferred_language': 'es-419'},
      'locale': 'en'
    });
    await api.me();
    expect(api.accountLanguage, 'es');
  });
  test('Capabilities include prompts, models and version', () async {
    final api = mock(
        'GET',
        'capabilities',
        {
          'capabilities': {
            'prompts': demoPrompts,
            'models': ['fast'],
            'lenses': demoLenses
          }
        },
        token: '');
    final caps = await api.capabilities();
    expect(caps.apiVersion, '1');
    expect(caps.prompts.last.multiple, isTrue);
    expect(caps.models.single, 'fast');
  });
  test('Login stores the returned bearer token in memory', () async {
    final api = mock('POST', 'auth/login', {'token': 'issued'},
        body: {'email': 'user@example.org', 'password': 'sample-password'},
        token: '');
    await api.login('user@example.org', 'sample-password');
    expect(api.token, 'issued');
  });
  for (final action in ['setup', 'register']) {
    test('$action sends a trimmed invite code', () async {
      final api = mock('POST', 'auth/$action', {'token': 'issued'},
          token: '',
          body: {'email': 'a@example.org', 'password': 'sample-password',
            'invite_code': 'TEST'});
      await api.login('a@example.org', 'sample-password',
          setup: action == 'setup',
          register: action == 'register',
          inviteCode: ' TEST ');
      expect(api.token, 'issued');
    });
  }

  test('Expired invite errors use the localized code mapping', () async {
    final api = PulseClient('https://pulse.blasto.dev', language: 'es',
        client: MockClient((request) async => http.Response(
            '{"ok":false,"api_version":"1","error":"INVITE_EXPIRED"}', 410)));
    addTearDown(api.close);
    await expectLater(
        api.login('a@example.org', 'sample-password',
            register: true, inviteCode: 'TEST'),
        throwsA(isA<DisplayError>().having(
            (e) => e.message, 'message', api.messages.inviteUnavailable)));
  });

  test('Waitlist sends public JSON without session or blank fields', () async {
    var calls = 0;
    final api = PulseClient('https://pulse.blasto.dev', token: 'session',
        client: MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/waitlist');
      expect(request.headers['authorization'], isNull);
      final body = jsonDecode(request.body) as Json;
      expect(body, {
        'name': 'Ana',
        'email': 'ana@example.org',
        if (++calls == 1) ...{
          'company': 'Example',
          'use_case': 'Research',
          'language': 'es',
        },
        'source': 'pulse-mobile',
      });
      return http.Response(
          '{"api_version":"1","ok":true,"data":{"request":{"id":"1","status":"pending"}}}',
          200);
    }));
    addTearDown(api.close);
    await api.submitWaitlist(name: ' Ana ', email: 'ana@example.org ',
        company: ' Example ', useCase: ' Research ', language: 'es');
    await api.submitWaitlist(
        name: 'Ana', email: 'ana@example.org', company: ' ');
    expect(calls, 2);
  });

  test('Create a research run with clarifications', () async {
    final data = {
      'industry': 'Logistics',
      'persona': 'Dispatcher',
      'workflow': 'Intake',
      'model': 'auto',
      'lenses': demoLenses,
      'notes': {'buyer': 'Operations'}
    };
    final api = mock(
        'POST',
        'research/runs',
        {
          'run': {
            ...data,
            'id': 'r',
            'opportunity_ids': ['x']
          }
        },
        body: data);
    expect((await api.createRun(data)).opportunityCount, 1);
  });
  test('Stress test unwraps the updated opportunity', () async {
    final api = mock('POST', 'opportunities/x/stress-test', {
      'opportunity': {
        'id': 'x',
        'stress_test': {'verdict': 'Hold'}
      }
    });
    expect((await api.stressTest('x')).stressTest!.verdict, 'Hold');
  });
  test('Handoff returns project URL and Markdown', () async {
    final api = mock('POST', 'opportunities/x/send-to-vibe', {
      'sent': true,
      'bundle': {'markdown': '# Plan'},
      'result': {'url': 'https://vibe.blasto.dev/projects/x'}
    });
    final result = await api.sendToVibe('x');
    expect(result.sent, isTrue);
    expect(result.projectUrl, endsWith('/x'));
    expect(result.brief, '# Plan');
  });
  test('Update worksheet using v1 decision maps', () async {
    final data = {
      'selections': {
        'buyer': ['Founder']
      },
      'notes': {'buyer': 'Pilot'}
    };
    final api = mock(
        'PATCH',
        'worksheets/w',
        {
          'worksheet': {'id': 'w', 'sections': demoPrompts, ...data}
        },
        body: data);
    final plan = await api.updateWorksheet('w', data);
    expect(plan.sections.first.selected.single, 'Founder');
    expect(plan.completionPct, 50);
  });
  test('Reject incompatible API responses', () async {
    final api = mock('GET', 'capabilities', {'api_version': '2'});
    await expectLater(api.capabilities(), throwsFormatException);
  });

  test('Export preserves UTF-8 Markdown without a JSON envelope', () async {
    final api = PulseClient('https://pulse.blasto.dev', token: 'session',
        client: MockClient((request) async {
      expect(request.url.path, '/api/worksheets/w/export');
      expect(request.headers['authorization'], 'Bearer session');
      return http.Response.bytes(utf8.encode('# Café \u2014 pilot'), 200);
    }));
    addTearDown(api.close);
    expect(await api.exportWorksheet('w'), '# Café \u2014 pilot');
  });
  test('An unconfigured Blasto Vibe returns the portable bundle', () async {
    final api = mock('POST', 'opportunities/x/send-to-vibe', {
      'sent': false,
      'bundle': {
        'markdown': '# Preview',
        'project': {'id': 'x'}
      }
    });
    final result = await api.sendToVibe('x');
    expect(result.sent, isFalse);
    expect(object(result.bundle['project'])['id'], 'x');
  });
  test('Surface the server error on failed sign-in', () async {
    final api = PulseClient('https://pulse.blasto.dev',
        client: MockClient((request) async => http.Response(
            '{"api_version":"1","error":"Invalid credentials"}', 401)));
    addTearDown(api.close);
    await expectLater(
        api.login('user@example.org', 'invalid-password'),
        throwsA(predicate<Object>(
            (e) => e.toString().contains('Invalid credentials'))));
    expect(api.token, isEmpty);
  });
}
