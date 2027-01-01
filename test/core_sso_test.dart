import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pulse_mobile/app.dart';
import 'package:pulse_mobile/blasto_accounts.dart';
import 'package:pulse_mobile/core_sso.dart';
import 'package:pulse_mobile/date_format.dart';
import 'package:pulse_mobile/qr_login.dart';
import 'package:pulse_mobile/domain.dart';
import 'package:pulse_mobile/server.dart';

const pulse = 'https://pulse.blasto.dev';
const core = 'https://core.blasto.dev';

Map<String, dynamic> configuration() => {
      'issuer': core,
      'authorization_endpoint': '$core/authorize',
      'token_endpoint': '$core/token',
      'end_session_endpoint': '$core/logout',
      'userinfo_endpoint': '$core/userinfo',
      'jwks_uri': '$core/.well-known/jwks.json',
      'code_challenge_methods_supported': ['S256'],
      'future_field': true,
    };

String idToken([Map<String, dynamic> changes = const {}]) {
  String part(Object value) =>
      base64UrlEncode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return [
    part({'alg': 'RS256'}),
    part({
      'iss': core,
      'aud': coreClientId,
      'sub': 'user',
      'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
      ...changes,
    }),
    'signature',
  ].join('.');
}

/// A Pulse server and its Core.
class Fake {
  bool sso = true;
  bool meHasFields = false;
  Map<String, dynamic> config = configuration();
  String location = '$core/authorize?client_id=pulse';
  Map<String, dynamic> claims = {};
  int expiresIn = 300, issued = 0, workspaceStatus = 200, logoutStatus = 200;
  String? tokenError;

  /// Signup flags and the answer to setup and registration.
  Json signup = {};
  String? signupError;
  final requests = <http.Request>[];

  Iterable<http.Request> to(String path) =>
      requests.where((r) => r.url.path == path);

  late final client = MockClient((r) async {
    requests.add(r);
    http.Response json(Json data, [int status = 200]) =>
        http.Response(jsonEncode({'api_version': '1', ...data}), status);
    if (r.url.origin == core) {
      return switch (r.url.path) {
        '/.well-known/openid-configuration' => json(config),
        '/token' when tokenError != null => json({'error': tokenError}, 400),
        '/token' => json({
            'access_token': 'access-${++issued}',
            'id_token': idToken(claims),
            'refresh_token': 'refresh-$issued',
            'token_type': 'Bearer',
            'expires_in': expiresIn,
          }),
        '/api/auth/qr/redeem' => json({
            'access_token': 'access-qr',
            'id_token': idToken({'email': 'qr@example.org', 'name': 'Quinn'}),
            'refresh_token': 'refresh-qr',
            'token_type': 'Bearer',
            'expires_in': expiresIn,
            'email': 'qr@example.org',
            'displayName': 'Quinn',
          }),
        '/api/auth/qr/approve' => json({'ok': true}),
        _ => http.Response('{}', 404),
      };
    }
    final fields = {
      'sso_enabled': sso,
      if (sso) 'sso_login_url': coreLoginPath,
    };
    return switch (r.url.path) {
      '/api/auth/me' => json({
          'error': 'Sign in required',
          if (meHasFields) ...fields,
        }, 401),
      '/api/auth/session' => json(fields),
      coreLoginPath => http.Response('', 302, headers: {'location': location}),
      '/api/auth/setup' || '/api/auth/register' when signupError != null =>
        json({'error': signupError}, 403),
      '/api/auth/login' ||
      '/api/auth/setup' ||
      '/api/auth/register' =>
        json({'token': 'legacy'}),
      '/api/auth/logout' => json({'ok': true}, logoutStatus),
      '/api/capabilities' => json({
          'capabilities': {
            'models': ['auto'],
            'lenses': demoLenses,
            'prompts': demoPrompts,
            ...signup,
          }
        }),
      _ => json({'ok': true}, workspaceStatus),
    };
  });

  PulseClient open(String url, {String? language}) =>
      PulseClient(url, client: client, language: language);

  Future<CoreSession> signIn() async {
    final attempt = CoreSignIn(await CoreProvider.find(pulse, client));
    claims = {'nonce': attempt.nonce};
    return attempt.exchange('code', client);
  }
}

final refused = throwsA(isA<CoreSsoException>());

void main() {
  late Fake fake;
  setUp(() => fake = Fake());

  group('discovery', () {
    test('finds Core through either session path', () async {
      expect(await usesCore(pulse, fake.client), isTrue);
      expect(fake.requests.map((r) => r.url.path),
          ['/api/auth/me', '/api/auth/session']);
      fake.requests.clear();
      fake.meHasFields = true;
      expect(await usesCore(pulse, fake.client), isTrue);
      expect(fake.requests, hasLength(1));
      fake.sso = false;
      expect(await usesCore(pulse, fake.client), isFalse);
      final older = MockClient((_) async => http.Response('Not found', 404));
      expect(await usesCore(pulse, older), isFalse);
    });

    test('never sends Core tokens to an HTTP server', () async {
      const local = 'http://localhost:8787';
      expect(await usesCore(local, fake.client), isFalse);
      await expectLater(CoreProvider.find(local, fake.client), refused);
      expect(fake.requests, isEmpty);
    });

    test('reads the verified endpoints', () async {
      final provider = await CoreProvider.find(pulse, fake.client);
      expect(provider.issuer, core);
      expect('${provider.authorization}', '$core/authorize');
      expect('${provider.token}', '$core/token');
      expect('${provider.endSession}', '$core/logout');
      expect(fake.requests.every((r) => !r.followRedirects), isTrue);
    });

    test('requires HTTPS, the exact issuer and S256', () async {
      for (final issuer in ['http://core.blasto.dev', '$core/', 'core']) {
        await expectLater(CoreProvider.discover(issuer, fake.client), refused);
      }
      expect(fake.requests, isEmpty);
      for (final change in <String, Object?>{
        'issuer': 'https://other.blasto.dev',
        'authorization_endpoint': 'http://core.blasto.dev/authorize',
        'token_endpoint': 'https://other.blasto.dev/token',
        'code_challenge_methods_supported': ['plain'],
      }.entries) {
        fake.config = {...configuration(), change.key: change.value};
        await expectLater(
          CoreProvider.discover(core, fake.client),
          refused,
          reason: change.key,
        );
      }
    });

    test('rejects an unsafe sign-in redirect', () async {
      for (final location in [
        '',
        'http://core.blasto.dev/authorize',
        'https://user@core.blasto.dev/authorize',
        '$core/other',
      ]) {
        fake.location = location;
        await expectLater(
          CoreProvider.find(pulse, fake.client),
          refused,
          reason: location,
        );
      }
    });
  });

  group('PKCE', () {
    String hex(List<int> bytes) =>
        bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    test('SHA-256 matches known digests across block sizes', () {
      expect(
        hex(sha256([])),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        hex(sha256(ascii.encode('abc'))),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        hex(
          sha256(
            ascii.encode(
              'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
            ),
          ),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('S256 challenge matches RFC 7636 and values are random', () {
      expect(
        pkceChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
      final values = List.generate(50, (_) => randomToken());
      expect(values.toSet(), hasLength(50));
      expect(values, everyElement(matches(RegExp(r'^[\w-]{43}$'))));
    });
  });

  test('authorization URL carries the whole request', () async {
    final attempt = CoreSignIn(await CoreProvider.find(pulse, fake.client));
    expect(attempt.url.origin, core);
    expect(attempt.url.path, '/authorize');
    expect(attempt.url.queryParameters, {
      'response_type': 'code',
      'client_id': 'pulse-mobile',
      'redirect_uri': 'blasto-pulse://auth/callback',
      'scope': 'openid profile email',
      'state': attempt.state,
      'nonce': attempt.nonce,
      'code_challenge': pkceChallenge(attempt.verifier),
      'code_challenge_method': 'S256',
    });
    expect({attempt.state, attempt.nonce, attempt.verifier}, hasLength(3));
  });

  test('callback needs this state and a single code', () async {
    final attempt = CoreSignIn(await CoreProvider.find(pulse, fake.client));
    final state = attempt.state;
    expect(
      attempt.code(Uri.parse('$coreRedirectUri?code=abc&state=$state')),
      'abc',
    );
    for (final callback in [
      '$coreRedirectUri?code=abc&state=other',
      '$coreRedirectUri?code=abc',
      '$coreRedirectUri?state=$state',
      '$coreRedirectUri?code=&state=$state',
      '$coreRedirectUri?code=a&code=b&state=$state',
      '$coreRedirectUri?error=access_denied&state=$state',
      '$coreRedirectUri?code=abc&error=access_denied&state=$state',
      'blasto-pulse://other/callback?code=abc&state=$state',
      'blasto-pulse://auth/callback/more?code=abc&state=$state',
      'https://auth/callback?code=abc&state=$state',
    ]) {
      expect(
        () => attempt.code(Uri.parse(callback)),
        refused,
        reason: callback,
      );
    }
  });

  group('tokens', () {
    test('exchanges the code with its verifier', () async {
      final attempt = CoreSignIn(await CoreProvider.find(pulse, fake.client));
      fake.claims = {'nonce': attempt.nonce};
      final session = await attempt.exchange('code', fake.client);
      expect(session.accessToken, 'access-1');
      final request = fake.to('/token').single;
      expect(request.method, 'POST');
      expect(request.bodyFields, {
        'client_id': coreClientId,
        'grant_type': 'authorization_code',
        'code': 'code',
        'redirect_uri': coreRedirectUri,
        'code_verifier': attempt.verifier,
      });
    });

    test('rejects a refused exchange and foreign ID tokens', () async {
      final attempt = CoreSignIn(await CoreProvider.find(pulse, fake.client));
      for (final change in <String, Object?>{
        'nonce': 'other',
        'iss': 'https://other.blasto.dev',
        'aud': 'other',
        'azp': 'other',
        'sub': '',
        'exp': 1,
      }.entries) {
        fake.claims = {'nonce': attempt.nonce, change.key: change.value};
        await expectLater(
          attempt.exchange('code', fake.client),
          refused,
          reason: change.key,
        );
      }
      fake.tokenError = 'invalid_grant';
      await expectLater(attempt.exchange('code', fake.client), refused);
    });

    test('concurrent requests share one renewal', () async {
      fake.expiresIn = 1;
      final session = await fake.signIn();
      fake
        ..expiresIn = 300
        ..claims = {};
      final api = fake.open(pulse)..core = session;
      await Future.wait([api.runs(), api.worksheets()]);
      expect(fake.to('/token'), hasLength(2));
      expect(fake.to('/token').last.bodyFields, {
        'client_id': coreClientId,
        'grant_type': 'refresh_token',
        'refresh_token': 'refresh-1',
      });
      for (final path in ['/api/research/runs', '/api/worksheets']) {
        expect(
          fake.to(path).single.headers['Authorization'],
          'Bearer access-2',
        );
      }
    });

    test('a renewal for another person is refused', () async {
      final session = await fake.signIn();
      fake.claims = {'sub': 'someone'};
      await expectLater(session.refresh(), refused);
      expect(session.accessToken, 'access-1');
    });

    test('an outage keeps a token that still works', () async {
      fake.expiresIn = 20;
      final session = await fake.signIn();
      var ended = 0;
      session.onEnded = () => ended++;
      fake.tokenError = 'server_error';
      await session.ensureFresh();
      expect(session.accessToken, 'access-1');
      expect(ended, 0);
    });

    test('sign-out in another app ends this session once', () async {
      final session = await fake.signIn();
      var ended = 0;
      session.onEnded = () => ended++;
      final api = fake.open(pulse)..core = session;
      fake
        ..workspaceStatus = 401
        ..tokenError = 'invalid_grant';
      for (var i = 0; i < 2; i++) {
        await expectLater(api.runs(), throwsA(isA<Exception>()));
      }
      expect(ended, 1);
      expect(fake.to('/token'), hasLength(2));
    });
  });

  test('sign-out URL ends the Core session with the ID token', () async {
    final session = await fake.signIn();
    final url = session.logoutUrl!;
    expect(url.origin + url.path, '$core/logout');
    expect(url.queryParameters['client_id'], coreClientId);
    expect(url.queryParameters['post_logout_redirect_uri'], coreRedirectUri);
    expect(url.queryParameters['id_token_hint']!.split('.'), hasLength(3));
    expect(
      session.provider.logoutUrl()!.queryParameters.keys,
      isNot(contains('id_token_hint')),
    );

    fake.config = configuration()..remove('end_session_endpoint');
    final provider = await CoreProvider.discover(core, fake.client);
    expect(provider.logoutUrl(), isNull);
  });

  test('sign-out sends the Core token once and drops it', () async {
    final session = await fake.signIn();
    var ended = 0;
    session.onEnded = () => ended++;
    final api = fake.open(pulse)..core = session;
    fake.logoutStatus = 503;
    await expectLater(api.logout(), throwsA(isA<DisplayError>()));
    expect(fake.to('/api/auth/logout').single.headers['Authorization'],
        'Bearer access-1');
    expect(api.core, isNull);
    await expectLater(session.refresh(), refused);
    expect(fake.to('/token'), hasLength(1));
    expect(ended, 0);
    await api.capabilities();
    expect(fake.requests.last.headers, isNot(contains('Authorization')));
  });

  test('iOS and Android declare the callback', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('<string>blasto-pulse</string>'));
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:scheme="blasto-pulse" android:host="open"'));
    expect(
      manifest,
      contains(
        'android:scheme="blasto-pulse" android:host="auth" '
        'android:pathPrefix="/callback"',
      ),
    );
    expect(manifest, contains('dev.blasto.permission.SHARED_ACCOUNTS'));
    expect(manifest, contains('android:protectionLevel="signature"'));
    expect(manifest, contains(r'${applicationId}.blasto_accounts'));
    expect(manifest, contains('dev.blasto.vibe_app'));
    expect(manifest, contains('dev.blasto.bots_app'));
    expect(manifest, contains('dev.blasto.command.center'));
    final entitlements =
        File('ios/Runner/Runner.entitlements').readAsStringSync();
    expect(entitlements, contains('keychain-access-groups'));
    expect(entitlements, contains(r'$(AppIdentifierPrefix)dev.blasto.shared'));
    final project =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    expect(project, contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements'));
    expect(plist, contains('NSCameraUsageDescription'));
    expect(manifest, contains('android.permission.CAMERA'));
  });

  test('QR login URIs carry the customer Core URL and mode', () {
    final link = parseQrLogin(
        'blasto://qr-login?v=1&core=${Uri.encodeComponent(core)}&mode=link&code=link-1');
    expect(link.core, core);
    expect(link.code, 'link-1');
    expect(link.linksDevice, isTrue);
    final approve = parseQrLogin(
        'blasto://qr-login?v=1&core=${Uri.encodeComponent('https://blasto.customer.example')}&mode=approve&challenge=chal-9');
    expect(approve.core, 'https://blasto.customer.example');
    expect(approve.challenge, 'chal-9');
    expect(approve.host, 'blasto.customer.example');
    expect(() => parseQrLogin('blasto://qr-login?v=2&core=$core&mode=link&code=x'),
        throwsFormatException);
  });

  group('app', () {
    late ServerStore store;
    final opened = <Uri>[];
    var canOpen = true;
    setUpAll(initializeDates);
    setUp(() async {
      SharedPreferences.setMockInitialValues(
          {'language': 'en', 'url': pulse, 'blasto_url': pulse});
      store = ServerStore(await SharedPreferences.getInstance());
      opened.clear();
      canOpen = true;
    });

    Future<void> launch(WidgetTester t) async {
      await t.pumpWidget(PulseApp(
          store: store,
          open: fake.open,
          browse: (url) async {
            opened.add(url);
            return canOpen;
          }));
      await t.pumpAndSettle();
    }

    Future<void> tap(WidgetTester t, Finder target) async {
      await Scrollable.ensureVisible(t.element(target), alignment: 0.5);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pumpAndSettle();
    }

    Future<void> openSettings(WidgetTester t) async {
      await t.tap(find.byTooltip('Account'));
      await t.pumpAndSettle();
      await tap(t, find.text('Settings').first);
    }

    // Delivers a link the way the platform does.
    Future<void> receive(WidgetTester t, String link) async {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(
          MethodCall('pushRouteInformation', {'location': link}),
        ),
        (_) {},
      );
      await t.pumpAndSettle();
    }

    final coreButton = find.text('Sign in with Blasto Core');

    Future<void> signIn(WidgetTester t) async {
      await launch(t);
      await tap(t, coreButton);
      final query = opened.single.queryParameters;
      fake.claims = {'nonce': query['nonce']};
      await receive(t, '$coreRedirectUri?code=abc&state=${query['state']}');
      expect(find.text('New research run'), findsOneWidget);
    }

    testWidgets('Core sign-in and sign-out everywhere', (t) async {
      await launch(t);
      await tap(t, coreButton);
      expect(find.textContaining('in your browser'), findsOneWidget);
      final query = opened.single.queryParameters;
      fake.claims = {'nonce': query['nonce']};

      await receive(t, '$coreRedirectUri?code=abc&state=wrong');
      expect(find.textContaining('did not finish'), findsOneWidget);
      expect(fake.to('/token'), isEmpty);

      await receive(t, '$coreRedirectUri?code=abc&state=${query['state']}');
      expect(find.text('New research run'), findsOneWidget);
      expect(fake.to('/api/app-switcher').single.headers['Authorization'],
          'Bearer access-1');
      expect(fake.to('/api/settings').first.headers['Authorization'],
          'Bearer access-1');
      await receive(t, 'blasto-pulse://open');
      expect(find.text('New research run'), findsOneWidget);
      expect(store.prefs.getKeys(), {'language', 'url', 'blasto_url'});
      expect(store.prefs.getKeys().any((key) => key.contains('token')), isFalse);

      await openSettings(t);
      await tap(t, find.text('Sign out of all Blasto apps'));
      expect(fake.to('/api/auth/logout').single.headers['Authorization'],
          'Bearer access-1');
      expect(opened.last.path, '/logout');
      expect(opened.last.queryParameters, contains('id_token_hint'));
      expect(coreButton, findsOneWidget);
      expect(find.textContaining('could not be confirmed'), findsNothing);

      await receive(t, coreRedirectUri);
      expect(coreButton, findsOneWidget);
      expect(find.textContaining('did not finish'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('402 from an older server keeps the workspace open', (t) async {
      await signIn(t);
      fake.workspaceStatus = 402;
      await t.tap(find.byIcon(Icons.refresh));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byTooltip('Account'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    Future<void> openSignup(WidgetTester t, String mode) async {
      await launch(t);
      await tap(t, find.text('More options'));
      await tap(t, find.widgetWithText(ChoiceChip, mode));
    }

    Future<void> submit(WidgetTester t, String mode, {String? label}) async {
      await t.enterText(
          find.widgetWithText(TextFormField, 'Email'), 'user@example.org');
      await t.enterText(
          find.widgetWithText(TextFormField, 'Password'), 'sample-password');
      if (label != null) {
        await t.enterText(find.widgetWithText(TextFormField, label), ' TEST ');
      }
      await tap(t, find.widgetWithText(FilledButton, mode));
    }

    for (final (name, flags) in [
      ('a current server', {'setup_code_required': true}),
      ('an older server', {'invite_only_signup': true, 'invite_codes': true}),
    ]) {
      testWidgets('setup asks for the setup code of $name', (t) async {
        fake.signup = flags;
        await openSignup(t, 'Initial Setup');
        await submit(t, 'Initial Setup', label: 'Setup code');
        expect(jsonDecode(fake.to('/api/auth/setup').single.body), {
          'email': 'user@example.org',
          'password': 'sample-password',
          'setup_code': 'TEST',
          'invite_code': 'TEST',
        });
        expect(find.text('New research run'), findsOneWidget);
      });
    }

    testWidgets('setup asks for a code only after the server wants one',
        (t) async {
      fake.signupError = 'SETUP_CODE_INVALID';
      await openSignup(t, 'Initial Setup');
      expect(find.text('Setup code'), findsNothing);
      await submit(t, 'Initial Setup');
      expect(find.textContaining('setup code is missing'), findsOneWidget);
      expect(find.text('Setup code'), findsOneWidget);
      fake.signupError = null;
      await submit(t, 'Initial Setup', label: 'Setup code');
      expect(
          fake.to('/api/auth/setup').map((r) => jsonDecode(r.body)['setup_code']),
          [null, 'TEST']);
      expect(find.text('New research run'), findsOneWidget);
    });

    testWidgets('registration follows the server', (t) async {
      final button = find.widgetWithText(FilledButton, 'Register');
      fake.signup = {'invite_codes': false, 'invite_only_signup': false};
      await openSignup(t, 'Register');
      expect(find.textContaining('Registration is closed'), findsOneWidget);
      expect(find.text('Invite code'), findsNothing);
      expect(button, findsNothing);

      fake.signup = {'invite_codes': true, 'invite_only_signup': false};
      await tap(t, find.widgetWithText(ChoiceChip, 'Register'));
      expect(find.textContaining('Registration is closed'), findsNothing);
      await submit(t, 'Register', label: 'Invite code');
      expect(jsonDecode(fake.to('/api/auth/register').single.body), {
        'email': 'user@example.org',
        'password': 'sample-password',
        'invite_code': 'TEST',
      });
      expect(find.text('New research run'), findsOneWidget);
    });

    testWidgets('a refused registration closes the form', (t) async {
      fake.signupError = 'REGISTRATION_CLOSED';
      await openSignup(t, 'Register');
      await submit(t, 'Register');
      expect(find.widgetWithText(FilledButton, 'Register'), findsNothing);
      expect(find.textContaining('Registration is closed'), findsWidgets);
    });

    testWidgets('sign-out warns when the browser cannot open', (t) async {
      await signIn(t);
      canOpen = false;
      await openSettings(t);
      await tap(t, find.text('Sign out of all Blasto apps'));
      expect(coreButton, findsOneWidget);
      expect(find.textContaining('could not be confirmed'), findsOneWidget);
    });

    testWidgets('sign-out in another app returns to sign-in', (t) async {
      await signIn(t);
      fake
        ..workspaceStatus = 401
        ..tokenError = 'invalid_grant';
      await t.tap(find.byIcon(Icons.refresh));
      await t.pumpAndSettle();
      expect(coreButton, findsOneWidget);
      expect(find.textContaining('session ended'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('switching servers keeps other Blasto apps signed in',
        (t) async {
      await signIn(t);
      await openSettings(t);
      await tap(t, find.text('Switch server'));
      expect(coreButton, findsOneWidget);
      expect(fake.to('/api/auth/logout'), isEmpty);
      expect(opened, hasLength(1));
    });

    testWidgets('editing the Blasto URL resolves Pulse again', (t) async {
      await launch(t);
      expect(coreButton, findsOneWidget);
      fake.sso = false;
      await t.enterText(find.widgetWithText(TextFormField, 'Blasto URL'),
          'other.blasto.dev');
      await tap(t, coreButton);
      expect(find.textContaining('not available'), findsOneWidget);
      expect(fake.requests.any((r) => r.url.host == 'other.blasto.dev'), isTrue);
    });

    for (final sso in [true, false]) {
      testWidgets('password sign-in works with Core ${sso ? 'on' : 'off'}',
          (t) async {
        fake.sso = sso;
        await launch(t);
        expect(coreButton, findsOneWidget);
        await tap(t, find.text('More options'));
        await t.enterText(
            find.widgetWithText(TextFormField, 'Email'), 'user@example.org');
        await t.enterText(
            find.widgetWithText(TextFormField, 'Password'), 'sample-password');
        await tap(t, find.widgetWithText(FilledButton, 'Sign in'));
        expect(jsonDecode(fake.to('/api/auth/login').single.body),
            {'email': 'user@example.org', 'password': 'sample-password'});
        expect(find.text('New research run'), findsOneWidget);
        expect(fake.to('/api/app-switcher').single.headers['Authorization'],
            'Bearer legacy');
        expect(fake.to('/api/settings').first.headers['Authorization'],
            'Bearer legacy');

        await openSettings(t);
        await tap(t, find.text('Sign out'));
        expect(fake.to('/api/auth/logout'), hasLength(1));
        expect(fake.to('/token'), isEmpty);
        expect(opened, isEmpty);
        expect(find.text('Blasto URL'), findsOneWidget);
      });
    }

    testWidgets('restores the active shared account on launch', (t) async {
      final accounts = MemoryBlastoAccountStore(BlastoAccountBook(
        activeAccountId: '$pulse|user',
        accounts: [
          BlastoAccount(
            id: '$pulse|user',
            blastoUrl: pulse,
            email: 'user@example.org',
            displayName: 'Casey',
            accessToken: 'access-saved',
            refreshToken: 'refresh-saved',
            idToken: idToken(),
            expiresAt: DateTime.now()
                .toUtc()
                .add(const Duration(hours: 1))
                .toIso8601String(),
            addedAt: DateTime.now().toUtc().toIso8601String(),
          )
        ],
      ));
      await t.pumpWidget(PulseApp(
          store: store,
          open: fake.open,
          browse: (url) async {
            opened.add(url);
            return canOpen;
          },
          accounts: accounts));
      await t.pumpAndSettle();
      expect(find.text('New research run'), findsOneWidget);
      expect(find.text('Blasto URL'), findsNothing);
      expect(fake.to('/api/settings').first.headers['Authorization'],
          'Bearer access-saved');
    });

    testWidgets('account menu switches accounts and can add another', (t) async {
      final first = BlastoAccount(
        id: '$pulse|user',
        blastoUrl: pulse,
        email: 'user@example.org',
        displayName: 'Casey',
        accessToken: 'legacy',
        refreshToken: '',
        idToken: '',
        expiresAt: DateTime.now().toUtc().toIso8601String(),
        addedAt: DateTime.now().toUtc().toIso8601String(),
      );
      final second = BlastoAccount(
        id: '$pulse|other',
        blastoUrl: pulse,
        email: 'other@example.org',
        displayName: 'Riley',
        accessToken: 'legacy',
        refreshToken: '',
        idToken: '',
        expiresAt: DateTime.now().toUtc().toIso8601String(),
        addedAt: DateTime.now().toUtc().toIso8601String(),
      );
      final accounts = MemoryBlastoAccountStore(BlastoAccountBook(
        activeAccountId: first.id,
        accounts: [first, second],
      ));
      await t.pumpWidget(PulseApp(
          store: store,
          open: fake.open,
          browse: (url) async {
            opened.add(url);
            return canOpen;
          },
          accounts: accounts));
      await t.pumpAndSettle();
      expect(find.text('New research run'), findsOneWidget);
      await t.tap(find.byTooltip('Account'));
      await t.pumpAndSettle();
      expect(find.text('Casey'), findsOneWidget);
      expect(find.text('Riley'), findsOneWidget);
      expect(find.text('Add another account'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      await tap(t, find.text('Riley'));
      expect(accounts.book.activeAccountId, second.id);
      expect(find.text('New research run'), findsOneWidget);
      await t.tap(find.byTooltip('Account'));
      await t.pumpAndSettle();
      await tap(t, find.text('Add another account'));
      expect(find.text('Blasto URL'), findsOneWidget);
      expect(find.text('Sign in with Blasto Core'), findsOneWidget);
    });

    testWidgets('QR link signs in and approve asks before posting', (t) async {
      final accounts = MemoryBlastoAccountStore();
      await t.pumpWidget(PulseApp(
          store: store,
          open: fake.open,
          browse: (url) async {
            opened.add(url);
            return canOpen;
          },
          accounts: accounts));
      await t.pumpAndSettle();
      expect(find.text('Scan QR code'), findsOneWidget);
      await tap(t, find.text('More options'));
      expect(find.byType(AutofillGroup), findsOneWidget);
      final email = t.widget<TextField>(find.descendant(
          of: find.byKey(const ValueKey('signInEmail')),
          matching: find.byType(TextField)));
      expect(email.autofillHints,
          containsAll([AutofillHints.username, AutofillHints.email]));
      expect(email.keyboardType, TextInputType.emailAddress);
      final password = t.widget<TextField>(find.descendant(
          of: find.byKey(const ValueKey('password')),
          matching: find.byType(TextField)));
      expect(password.autofillHints, [AutofillHints.password]);
      await tap(t, find.text('Scan QR code'));
      await t.enterText(find.byKey(const ValueKey('qrUri')),
          'blasto://qr-login?v=1&core=${Uri.encodeComponent(core)}&mode=link&code=link-1');
      await tap(t, find.byKey(const ValueKey('qrPasteSubmit')));
      expect(jsonDecode(fake.to('/api/auth/qr/redeem').single.body),
          {'code': 'link-1'});
      expect(find.text('New research run'), findsOneWidget);
      expect(accounts.book.activeAccountId, isNotEmpty);
      expect(accounts.book.active?.email, 'qr@example.org');
      expect(accounts.book.active?.accessToken, 'access-qr');

      await t.tap(find.byTooltip('Account'));
      await t.pumpAndSettle();
      expect(find.text('Scan QR to sign in another device'), findsOneWidget);
      await tap(t, find.text('Scan QR to sign in another device'));
      await t.enterText(find.byKey(const ValueKey('qrUri')),
          'blasto://qr-login?v=1&core=${Uri.encodeComponent(core)}&mode=approve&challenge=chal-9');
      await tap(t, find.byKey(const ValueKey('qrPasteSubmit')));
      expect(find.text('Sign in another device?'), findsOneWidget);
      expect(find.textContaining('core.blasto.dev'), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('qrApprove')));
      final approve = fake.to('/api/auth/qr/approve').single;
      expect(jsonDecode(approve.body), {'challenge': 'chal-9'});
      expect(approve.headers['Authorization'], 'Bearer access-qr');
    });
  });
}
