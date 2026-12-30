import 'dart:convert';
import 'dart:ui' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_mobile/app_switcher.dart' show PulseHttpError;
import 'package:pulse_mobile/domain.dart';
import 'package:pulse_mobile/l10n/app_localizations.dart';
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
  test('Setup sends its code under the current and the older name', () async {
    final api = mock('POST', 'auth/setup', {'token': 'issued'},
        token: '',
        body: {
          'email': 'a@example.org',
          'password': 'sample-password',
          'setup_code': 'TEST',
          'invite_code': 'TEST'
        });
    await api.login('a@example.org', 'sample-password',
        setup: true, code: ' TEST ');
    expect(api.token, 'issued');
  });

  test('Register sends a trimmed invite code', () async {
    final api = mock('POST', 'auth/register', {'token': 'issued'},
        token: '',
        body: {
          'email': 'a@example.org',
          'password': 'sample-password',
          'invite_code': 'TEST'
        });
    await api.login('a@example.org', 'sample-password',
        register: true, code: ' TEST ');
    expect(api.token, 'issued');
  });

  for (final action in ['setup', 'register']) {
    test('$action leaves out an empty code', () async {
      final api = mock('POST', 'auth/$action', {'token': 'issued'},
          token: '',
          body: {'email': 'a@example.org', 'password': 'sample-password'});
      await api.login('a@example.org', 'sample-password',
          setup: action == 'setup', register: action == 'register', code: ' ');
      expect(api.token, 'issued');
    });
  }

  test('Capabilities tell current, older and open servers apart', () {
    PulseCapabilities read(Json flags) =>
        PulseCapabilities.fromJson({'api_version': '1', 'capabilities': flags});
    final closed = read({
      'invite_only_signup': false,
      'invite_codes': false,
      'setup_code_required': true
    });
    expect(closed.setupCode, isTrue);
    expect(closed.registrationClosed, isTrue);
    final invited = read({
      'invite_only_signup': false,
      'invite_codes': true,
      'setup_code_required': false
    });
    expect(invited.setupCode, isFalse);
    expect(invited.registrationClosed, isFalse);
    final older = read({'invite_only_signup': true, 'invite_codes': true});
    expect(older.setupCode, isTrue);
    expect(older.registrationClosed, isFalse);
    final unknown = read({});
    expect(unknown.setupCode, isFalse);
    expect(unknown.registrationClosed, isFalse);
  });

  for (final language in ['en', 'es']) {
    test('Signup error codes are localized in $language', () async {
      final l = lookupAppLocalizations(Locale(language));
      Future<PulseHttpError> refuse(int status, Json body,
          {bool setup = false}) async {
        final api = PulseClient('https://pulse.blasto.dev',
            language: language,
            client: MockClient((request) async => http.Response(
                jsonEncode({'ok': false, 'api_version': '1', ...body}),
                status)));
        addTearDown(api.close);
        try {
          await api.login('a@example.org', 'sample-password',
              setup: setup, register: !setup, code: 'TEST');
        } on PulseHttpError catch (error) {
          return error;
        }
        fail('The server refused this request.');
      }

      for (final (status, code, setup, message) in [
        (403, 'SETUP_CODE_INVALID', true, l.setupCodeInvalid),
        (503, 'SETUP_CODE_NOT_CONFIGURED', true, l.setupCodeMissing),
        (403, 'REGISTRATION_CLOSED', false, l.registrationClosed),
        (410, 'WAITLIST_CLOSED', false, l.waitlistClosed),
        (400, 'INVITE_REQUIRED', false, l.inviteRequired),
        (410, 'INVITE_EXPIRED', false, l.inviteUnavailable),
        (400, 'INVITE_REQUIRED', true, l.setupCodeInvalid),
        (410, 'INVITE_EXPIRED', true, l.setupCodeInvalid),
      ]) {
        for (final body in [
          {'error': code},
          {'code': code, 'error': 'Server text'}
        ]) {
          final error = await refuse(status, body, setup: setup);
          expect(error.code, code);
          expect(error.message, message);
        }
      }
      final other = await refuse(429, {'error': 'Server text'});
      expect(other.message, 'Server text');
    });
  }

  test('HTTP 402 from an older server is an ordinary error', () async {
    final api = PulseClient('https://pulse.blasto.dev', token: 'session',
        client: MockClient((request) async =>
            http.Response('{"api_version":"1","error":"Server text"}', 402)));
    addTearDown(api.close);
    await expectLater(
        api.settings(),
        throwsA(isA<PulseHttpError>()
            .having((e) => e.status, 'status', 402)
            .having((e) => e.message, 'message', 'Server text')));
    expect(api.token, 'session');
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
