import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_mobile/date_format.dart';
import 'package:pulse_mobile/help.dart';
import 'package:pulse_mobile/help_docs.dart';
import 'package:pulse_mobile/l10n/app_localizations.dart';
import 'package:pulse_mobile/server.dart';

void main() {
  setUpAll(initializeDates);
  final en = lookupAppLocalizations(const Locale('en'));
  final es = lookupAppLocalizations(const Locale('es'));

  PulseClient client(MockClient transport) {
    final api = PulseClient('https://pulse.blasto.dev',
        language: 'es', client: transport);
    addTearDown(api.close);
    return api;
  }

  test('Both snapshots have the same stable citation targets', () {
    final english = frozenDocs(en);
    final spanish = frozenDocs(es);
    for (final docs in [english, spanish]) {
      expect(docs.map((doc) => doc.id),
          ['start', 'core', 'signals', 'worksheets', 'apps', 'support']);
    }
    for (var i = 0; i < english.length; i++) {
      expect(english[i].title, isNot(spanish[i].title));
      expect(english[i].body, isNot(spanish[i].body));
      expect(english[i].mobile, isNot(spanish[i].mobile));
    }
    expect(localHelp(es, 'puntuacion').citations.first.id, 'signals');
    expect(localHelp(en, 'password reset').citations.first.id, 'support');
  });

  test('Docs accept only a complete matching Pulse release', () async {
    var version = helpVersion;
    final api = client(MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/help/docs');
      expect(request.url.queryParameters, {'lang': 'es'});
      expect(request.headers['accept-language'], 'es');
      return http.Response.bytes(utf8.encode(jsonEncode({
        'api_version': '1',
        'language': 'es',
        'app_version': version,
        'articles': [
          for (final article in frozenDocs(es))
            {
              'id': article.id,
              'title': article.title,
              'category': article.category,
              'body': article.body,
              'summary': 'Resumen',
              'keywords': ['guía']
            }
        ]
      })), 200);
    }));
    expect((await api.helpDocs()).first.summary, 'Resumen');
    version = 'old';
    expect((await api.helpDocs()).first.summary, es.helpStartSummary);
  });

  test('Ask sends bounded mobile history and parses Core metadata', () async {
    final api = client(MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/help/ask');
      expect(jsonDecode(utf8.decode(request.bodyBytes)), {
        'language': 'es',
        'platform': 'mobile',
        'page': 'help/assistant',
        'messages': [
          for (var i = 1; i <= 22; i++) {'role': 'user', 'content': '$i'},
          {'role': 'assistant', 'content': 'Hola'},
          {'role': 'user', 'content': 'a' * 4000}
        ]
      });
      return http.Response(jsonEncode({
        'api_version': '1',
        'answer': 'Usa Markdown',
        'citations': [
          {'id': 'worksheets', 'title': 'Fichas', 'category': 'Planes'}
        ],
        'ai_configured': true,
        'provider': 'example',
        'model': 'sample'
      }), 200);
    }));
    final result = await api.askHelp([
      for (var i = 0; i <= 22; i++) HelpMessage('$i'),
      const HelpMessage('Hola', HelpAnswer('Hola', [])),
      HelpMessage('a' * 4001)
    ]);
    expect(result.answer, 'Usa Markdown');
    expect(result.aiConfigured, isTrue);
    expect(result.provider, 'example');
    expect(result.model, 'sample');
    expect(result.citations.single,
        (id: 'worksheets', title: 'Fichas', category: 'Planes'));
  });

  test('Old or unreachable servers return cited local excerpts', () async {
    for (final offline in [true, false]) {
      final api = client(MockClient((request) async {
        if (offline) throw http.ClientException('offline');
        return http.Response('', 404);
      }));
      expect((await api.helpDocs()).length, 6);
      final reply = await api.askHelp([const HelpMessage('Markdown')]);
      expect(reply.aiConfigured, isFalse);
      expect(reply.answer, contains(es.helpWorksheetsMobile));
      expect(reply.citations.first.id, 'worksheets');
    }
  });

  for (final l in [en, es]) {
    testWidgets('Search and open a local citation in ${l.localeName}',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          locale: Locale(l.localeName),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: HelpEntry(null))));
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap(l.helpTitle);
      await tap(l.helpWorksheetsCategory);
      expect(find.text(l.helpStartTitle), findsNothing);
      await tester.enterText(find.byType(TextField), 'Markdown');
      await tester.pumpAndSettle();
      await tap(l.helpWorksheetsTitle);
      expect(find.text(l.helpWorksheetsMobile), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tap(l.helpAssistant);
      await tester.enterText(find.byType(TextField).last, 'Markdown');
      await tester.tap(find.byTooltip(l.helpSend));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, l.helpWorksheetsTitle));
      await tester.pumpAndSettle();
      expect(find.byType(HelpArticleScreen), findsOneWidget);
      expect(find.text(l.helpWorksheetsBody), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }
      await tap(l.helpTitle);
      await tap(l.helpAssistant);
      expect(find.text(l.helpLocal), findsOneWidget);
      expect(find.byType(ActionChip), findsNothing);
    });
  }
}
