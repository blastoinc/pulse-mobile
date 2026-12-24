import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_mobile/server.dart';
import 'package:pulse_mobile/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _legacy = [
  '1f1e1d',
  'f7f6f2',
  '282725',
  'fffefa',
  'f29a75',
  'ad4828',
  '3a3936',
  'd9d9cf',
  'a9a79d',
  '5b5c53',
  '2e2521',
  'fff1e6',
];

void main() {
  test('Locked 06 light and 03 dark tokens match branding', () {
    expect(PulseTokens.light.canvas, const Color(0xFFF8F7FC));
    expect(PulseTokens.light.sunken, const Color(0xFFF0EEF9));
    expect(PulseTokens.light.surface, const Color(0xFFFFFFFF));
    expect(PulseTokens.light.alt, const Color(0xFFF6F5FC));
    expect(PulseTokens.light.ink, const Color(0xFF161529));
    expect(PulseTokens.light.muted, const Color(0xFF5B587A));
    expect(PulseTokens.light.line, const Color(0xFFE3E0F2));
    expect(PulseTokens.light.lineStrong, const Color(0xFFCDC8E8));
    expect(PulseTokens.light.accent, const Color(0xFF7C3AED));
    expect(PulseTokens.light.accentPressed, const Color(0xFF6C23EB));
    expect(PulseTokens.light.accentSoft, const Color(0xFFF3ECFF));
    expect(PulseTokens.light.onAccent, const Color(0xFFFFFFFF));
    expect(PulseTokens.light.success, const Color(0xFF0D9488));
    expect(PulseTokens.light.successBg, const Color(0xFFE6FAF8));
    expect(PulseTokens.light.successText, const Color(0xFF0B7D72));
    expect(PulseTokens.light.warning, const Color(0xFFEA580C));
    expect(PulseTokens.light.warningBg, const Color(0xFFFFF1E8));
    expect(PulseTokens.light.warningText, const Color(0xFFBE480A));
    expect(PulseTokens.light.danger, const Color(0xFFE11D48));
    expect(PulseTokens.light.dangerBg, const Color(0xFFFFEBEF));
    expect(PulseTokens.light.dangerText, const Color(0xFFD11B43));
    expect(PulseTokens.light.info, const Color(0xFF38BDF8));
    expect(PulseTokens.light.infoBg, const Color(0xFFEBF9FF));
    expect(PulseTokens.light.infoText, const Color(0xFF0676A8));
    expect(PulseTokens.light.queued, const Color(0xFF8B5CF6));
    expect(PulseTokens.light.queuedBg, const Color(0xFFF3EDFF));
    expect(PulseTokens.light.queuedText, const Color(0xFF7A44F5));
    expect(PulseTokens.light.brandGradient, const [
      Color(0xFFF97352),
      Color(0xFF8B5CF6),
      Color(0xFF38BDF8)
    ]);
    expect(PulseTokens.dark.canvas, const Color(0xFF141318));
    expect(PulseTokens.dark.sunken, const Color(0xFF1B1A22));
    expect(PulseTokens.dark.surface, const Color(0xFF1E1D24));
    expect(PulseTokens.dark.raised, const Color(0xFF262530));
    expect(PulseTokens.dark.ink, const Color(0xFFF6F5FA));
    expect(PulseTokens.dark.muted, const Color(0xFFA4A1B5));
    expect(PulseTokens.dark.line, const Color(0xFF2E2C3A));
    expect(PulseTokens.dark.lineStrong, const Color(0xFF3F3C50));
    expect(PulseTokens.dark.accent, const Color(0xFFFF785A));
    expect(PulseTokens.dark.accentPressed, const Color(0xFFFF896E));
    expect(PulseTokens.dark.onAccent, const Color(0xFF141318));
    expect(PulseTokens.dark.success, const Color(0xFF34D399));
    expect(PulseTokens.dark.warning, const Color(0xFFFBBF24));
    expect(PulseTokens.dark.danger, const Color(0xFFFB7185));
    expect(PulseTokens.dark.info, const Color(0xFF60A5FA));
    expect(PulseTokens.dark.queued, const Color(0xFFC084FC));
    expect(pulseRadiusButton, 11);
    expect(pulseRadiusInput, 10);
    expect(pulseRadiusCard, 16);
    expect(pulseRadiusSheet, 20);
    expect(pulseRadiusPill, 999);
    expect(pulseTouchTarget, 44);
  });

  test('Theme data uses the locked palettes and control radii', () {
    final light = pulseTheme(false);
    final dark = pulseTheme(true);
    expect(light.scaffoldBackgroundColor, PulseTokens.light.canvas);
    expect(dark.scaffoldBackgroundColor, PulseTokens.dark.canvas);
    expect(light.colorScheme.primary, PulseTokens.light.accent);
    expect(dark.colorScheme.primary, PulseTokens.dark.accent);
    expect(light.cardTheme.shape, isA<RoundedRectangleBorder>());
    expect(
        (light.cardTheme.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(pulseRadiusCard));
    expect(
        (light.dialogTheme.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(pulseRadiusSheet));
  });

  test('theme_preference defaults to system and migrates the legacy key',
      () async {
    SharedPreferences.setMockInitialValues({'theme': 'dark'});
    final store = ServerStore(await SharedPreferences.getInstance());
    expect(store.theme, 'dark');
    await store.saveTheme('light');
    expect(store.theme, 'light');
    expect((await SharedPreferences.getInstance()).getString('theme_preference'),
        'light');
    await store.saveTheme('sepia');
    expect(store.theme, 'system');
    expect(normalizeThemePreference(null), 'system');
    expect(themeModeOf('system'), ThemeMode.system);
  });

  test('Rapid theme changes keep the latest remote preference', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ServerStore(await SharedPreferences.getInstance());
    final puts = <String>[];
    final firstPut = Completer<void>();
    var inFlight = 0, maxInFlight = 0;
    var server = 'system';
    final api = PulseClient('https://pulse.blasto.dev',
        token: 'session',
        client: MockClient((request) async {
          expect(request.url.path, '/api/profile/theme');
          if (request.method == 'GET') {
            return http.Response(
                '{"api_version":"1","theme_preference":"$server","synced":true}',
                200);
          }
          expect(request.method, 'PUT');
          final preference =
              (jsonDecode(request.body) as Map)['theme_preference'] as String;
          puts.add(preference);
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          if (puts.length == 1) await firstPut.future;
          server = preference;
          inFlight--;
          return http.Response(
              '{"api_version":"1","theme_preference":"$preference","synced":true}',
              200);
        }));
    addTearDown(api.close);
    final themes = ThemeController(store);
    await themes.attach(api);
    final first = themes.select('light');
    while (puts.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    final second = themes.select('dark');
    final third = themes.select('system');
    firstPut.complete();
    await Future.wait([first, second, third]);
    expect(themes.preference, 'system');
    expect(store.theme, 'system');
    expect(server, 'system');
    expect(puts.last, 'system');
    expect(maxInFlight, 1);
  });

  test('Product UI sources no longer contain the pre-redesign palette', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final source = file.readAsStringSync().toLowerCase();
      for (final hex in _legacy) {
        expect(source, isNot(contains(hex)), reason: '${file.path} $hex');
      }
    }
  });
}
