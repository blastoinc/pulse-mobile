import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_mobile/app.dart';
import 'package:pulse_mobile/app_switcher.dart';
import 'package:pulse_mobile/domain.dart';
import 'package:pulse_mobile/l10n/app_localizations.dart';
import 'package:pulse_mobile/server.dart';
import 'package:pulse_mobile/switcher_ui.dart';
import 'package:url_launcher/url_launcher.dart';

Json row(String id) => {
      'id': id,
      'icon_key': id,
      'name': {
        'command-center': 'Command Center',
        'core': 'Blasto Core',
        'vibe': 'Blasto Vibe',
        'pulse': 'Blasto Pulse',
        'bots': 'Blasto Bots',
        'admin': 'Blasto Admin',
      }[id],
      'web_url': 'https://$id.tenant.test',
      'uri_scheme': id == 'core' || id == 'admin' ? null : 'blasto-$id://',
      'sso_handoff': true,
    };

Json payload({int revision = 2, List<Json>? apps}) => {
      'api_version': '1',
      'switcher': {
        'current_app': 'pulse',
        'revision': revision,
        'entitled_apps': apps ?? [row('core'), row('vibe'), row('pulse')]
      }
    };

void main() {
  test('v1 envelope, canonical order and approved branding tuples', () {
    const ids = ['command-center', 'core', 'vibe', 'pulse', 'bots', 'admin'];
    final data = SwitcherPayload.parse(payload(apps: ids.map(row).toList()));
    expect(data.apps.map((a) => a.id), ids);
    expect(data.revision, 2);
    expect(data.apps.last.native, isNull);
    expect(data.apps.first.ssoHandoff, isTrue);
    for (final bad in [
      {...payload(), 'api_version': 1},
      payload(revision: -1),
      {
        'api_version': '1',
        'switcher': {'current_app': 'core'}
      },
    ]) {
      expect(() => SwitcherPayload.parse(bad), throwsFormatException);
    }
    final filtered = SwitcherPayload.parse(payload(apps: [
      row('vibe'),
      row('vibe'),
      row('core')..remove('web_url'),
      row('bots')..['uri_scheme'] = 'other://',
      row('admin')..['web_url'] = 'https://admin.tenant.test/?secret=value',
      row('pulse'),
    ]));
    expect(filtered.apps.map((a) => a.id), ['vibe', 'pulse']);
  });

  test('origins reject placeholders, unsafe authorities, paths and secrets',
      () {
    for (final raw in [
      '',
      'https://',
      'http://remote.test',
      'https://a.test/path',
      'https://a.test?x=1',
      'https://a.test#fragment',
      'https://user@a.test',
      'https://a.test:65536',
      'https://a.test:0',
      'https://bad host',
      'https://example.com',
      'https://unconfigured.invalid',
      'https://a..test',
      'https://-bad.test',
      'https://a.test\\other',
      'http://localhost.evil.test',
      'http://127.0.0.2'
    ]) {
      expect(switcherOrigin(raw, localMode: true), isNull, reason: raw);
    }
    for (final raw in ['http://localhost:8080', 'http://127.0.0.1/']) {
      expect(switcherOrigin(raw, localMode: false), isNull);
      expect(switcherOrigin(raw, localMode: true), Uri.parse(raw));
    }
    expect(switcherOrigin('https://inside.test:8443/'), isNotNull);
    expect(switcherOrigin('https://[::1]'), isNotNull);
  });

  test('authenticated fallback, throttling, transient cache and logout',
      () async {
    final paths = <String>[];
    var status = 200;
    final api = PulseClient('https://tenant.test', token: 'test',
        client: MockClient((r) async {
      paths.add(r.url.path);
      expect(r.headers['Authorization'], isNotEmpty);
      if (r.url.path == '/api/auth/logout') {
        return http.Response('{"api_version":"1"}', 200);
      }
      expect(r.method, 'GET');
      if (r.url.path == '/api/app-switcher') {
        return http.Response('', 404);
      }
      if (status == 0) {
        throw http.ClientException('offline');
      }
      return http.Response(jsonEncode(payload()), status);
    }));
    addTearDown(api.close);
    await api.switcher.refresh();
    await api.switcher.refresh(resumed: true);
    expect(paths, ['/api/app-switcher', '/api/entitlements']);
    final cached = api.switcher.apps;
    expect(cached, hasLength(3));
    for (final failure in [503, 0]) {
      status = failure;
      await api.switcher.refresh();
      expect(api.switcher.apps, same(cached));
    }
    final other = PulseClient(api.baseUrl);
    addTearDown(other.close);
    expect(other.switcher.apps, isEmpty);
    final leaving = api.logout();
    expect(api.switcher.apps, isEmpty);
    await leaving;
    expect(await api.switcher.open(cached.first), isFalse);
  });

  test('switcher 402 is terminal and never tries another route', () async {
    var calls = 0;
    final api = PulseClient('https://tenant.test', token: 'test',
        client: MockClient((r) async {
      expect(r.url.path, '/api/app-switcher');
      calls++;
      if (calls == 1) {
        return http.Response(jsonEncode(payload()), 200);
      }
      return http.Response('{"code":"LICENSE_SUSPENDED"}', 402);
    }));
    addTearDown(api.close);
    await api.switcher.refresh();
    final old = api.switcher;
    expect(old.apps, hasLength(3));
    await old.refresh();
    await old.refresh();
    expect(calls, 2);
    expect(old.suspended, isTrue);
    expect(old.apps, isEmpty);
    api.token = 'another';
    expect(api.switcher, isNot(same(old)));
    expect(api.switcher.apps, isEmpty);
  });

  test('both catalogs provide the full mobile contract', () {
    for (final language in ['en', 'es']) {
      final copy = lookupAppLocalizations(Locale(language));
      expect(
          copy.switcher_aria_label,
          language == 'en'
              ? 'Switch Blasto app'
              : 'Cambiar de aplicación de Blasto');
      expect(copy.switcher_menu_label,
          language == 'en' ? 'Your Blasto apps' : 'Sus aplicaciones de Blasto');
      expect([
        copy.switcher_sheet_title,
        copy.switcher_current_badge,
        copy.switcher_search_placeholder,
        copy.switcher_no_results,
        copy.switcher_shortcut_hint,
        copy.switcher_loading,
        copy.switcher_error,
        copy.switcher_retry,
        copy.switcher_opening_web,
        copy.switcher_close
      ], everyElement(isNotEmpty));
    }
  });

  test('new revision invalidates grants and late responses cannot restore them',
      () async {
    final pending = Completer<Json>();
    var calls = 0;
    final grants = AppSwitcher(() async {
      calls++;
      if (calls == 1) {
        return payload();
      }
      if (calls == 2) {
        return pending.future;
      }
      return payload(revision: 3, apps: [row('pulse')]);
    });
    await grants.refresh();
    final lateResult = grants.refresh();
    grants.observeRevision(3);
    expect(grants.apps, isEmpty);
    pending.complete(payload());
    await lateResult;
    await Future<void>.delayed(Duration.zero);
    expect(grants.apps.single.current, isTrue);
    grants.observeRevision(3);
    expect(calls, 3);
  });

  test('402 on another Pulse route blocks even a pending native probe',
      () async {
    final api = PulseClient('https://tenant.test', token: 'test',
        client: MockClient((r) async {
      if (r.url.path == '/api/app-switcher') {
        return http.Response(jsonEncode(payload()), 200);
      }
      return http.Response(
          jsonEncode({
            'code': 'LICENSE_SUSPENDED',
            'renewUrl': 'https://billing.tenant.test/renew',
          }),
          402);
    }));
    addTearDown(api.close);
    final grants = api.switcher;
    await grants.refresh();
    final probe = Completer<bool>();
    final opening = grants.open(grants.apps[1],
        probe: (_) => probe.future,
        launch: (uri, mode) async => fail('suspended launch'));
    await expectLater(api.settings(), throwsA(isA<DisplayError>()));
    probe.complete(true);
    expect(await opening, isFalse);
    await grants.refresh();
    expect(grants.suspended, isTrue);
    expect(grants.renewal?.host, 'billing.tenant.test');
    expect(grants.apps, isEmpty);
  });

  test('probe and launch use bare native URI and clean browser fallback',
      () async {
    final grants = AppSwitcher(() async => payload());
    await grants.refresh();
    for (final scenario in [
      'installed',
      'missing',
      'probe error',
      'launch error',
      'false',
      'web'
    ]) {
      final calls = <String>[];
      final app = grants.apps[scenario == 'web' ? 0 : 1];
      final success = await grants.open(app, probe: (uri) async {
        calls.add('probe $uri');
        if (scenario == 'probe error') {
          throw Exception();
        }
        return scenario != 'missing';
      }, launch: (uri, mode) async {
        calls.add('${mode.name} $uri');
        if (mode == LaunchMode.externalApplication) {
          if (scenario == 'launch error') {
            throw Exception();
          }
          return scenario == 'installed';
        }
        return true;
      });
      expect(success, isTrue);
      expect(calls, [
        if (scenario != 'web') 'probe blasto-vibe://open',
        if (['installed', 'launch error', 'false'].contains(scenario))
          'externalApplication blasto-vibe://open',
        if (scenario != 'installed') 'inAppBrowserView ${app.webUrl}',
      ]);
    }
  });

  Widget host(AppSwitcher grants, {bool dark = false}) => MaterialApp(
      locale: Locale(dark ? 'es' : 'en'),
      theme: pulseTheme(dark),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(appBar: AppBar(title: SwitcherTitle(grants))));

  testWidgets('one app renders a static mark without a button', (tester) async {
    final grants = AppSwitcher(() async => payload(apps: [row('pulse')]));
    await grants.refresh();
    await tester.pumpWidget(host(grants));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    await tester.tap(find.text('Blasto Pulse'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('revocation removes an open sheet and its trigger',
      (tester) async {
    final grants = AppSwitcher(() async => payload());
    await grants.refresh();
    await tester.pumpWidget(host(grants));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blasto Pulse'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    grants.endSession();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('localized sheet, selection and icon ring in dark=$dark',
        (tester) async {
      final grants = AppSwitcher(() async => payload());
      await grants.refresh();
      await tester.pumpWidget(host(grants, dark: dark));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
      expect(tester.getSize(find.byType(TextButton)).height,
          greaterThanOrEqualTo(48));
      expect(find.byWidgetPredicate((widget) {
        if (widget is! DecoratedBox || widget.decoration is! BoxDecoration) {
          return false;
        }
        final border = (widget.decoration as BoxDecoration).border;
        return border?.top.color == const Color.fromRGBO(169, 167, 157, 0.70);
      }), dark ? findsOneWidget : findsNothing);
      await tester.tap(find.text('Blasto Pulse'));
      await tester.pumpAndSettle();
      expect(find.text(dark ? 'Cambiar de aplicación' : 'Switch app'),
          findsOneWidget);
      expect(find.text('Blasto Admin'), findsNothing);
      expect(find.text('Blasto Core'), findsOneWidget);
      expect(find.text('Blasto Vibe'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      final current = find.ancestor(
          of: find.byIcon(Icons.check),
          matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.selected == true));
      expect(current, findsOneWidget);
      expect(tester.getSize(current).height, greaterThanOrEqualTo(48));
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Blasto Pulse'), findsOneWidget);
    });
  }
}
