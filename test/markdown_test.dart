import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_mobile/date_format.dart';
import 'package:pulse_mobile/l10n/app_localizations.dart';
import 'package:pulse_mobile/markdown_view.dart';
import 'package:pulse_mobile/theme.dart';

const sample = '''
# Plan heading

**Bold** *italic* ~~gone~~ and `inline`

1. First
2. Second

- Alpha
- Beta

> Quoted line

```
code block
```

[Pulse](https://pulse.blasto.dev)

| Name | Score |
| --- | --- |
| Recovery | 95 |
''';

Widget host(Widget child) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: pulseTheme(false),
    home: Scaffold(body: SingleChildScrollView(child: child)));

bool styled(WidgetTester tester, bool Function(TextSpan span) match) {
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    var found = false;
    rich.text.visitChildren((span) {
      if (span is TextSpan && match(span)) found = true;
      return true;
    });
    if (found) return true;
  }
  for (final text in tester.widgetList<SelectableText>(find.byType(SelectableText))) {
    final span = text.textSpan;
    if (span == null) continue;
    var found = false;
    span.visitChildren((child) {
      if (child is TextSpan && match(child)) found = true;
      return true;
    });
    if (found) return true;
  }
  return false;
}

void main() {
  setUpAll(initializeDates);

  test('Only http, https and mailto links are accepted', () {
    expect(markdownLink('https://pulse.blasto.dev')?.host, 'pulse.blasto.dev');
    expect(markdownLink('http://localhost:8787')?.scheme, 'http');
    expect(markdownLink('mailto:help@blasto.dev')?.scheme, 'mailto');
    expect(markdownLink('javascript:alert(1)'), isNull);
    expect(markdownLink('/relative'), isNull);
    expect(markdownLink(''), isNull);
    expect(markdownLink(null), isNull);
  });

  testWidgets('Renders headings, emphasis, lists, quotes, code and tables',
      (tester) async {
    await tester.pumpWidget(host(const PulseMarkdown(sample)));
    await tester.pumpAndSettle();

    expect(find.text('Plan heading'), findsOneWidget);
    expect(find.text('# Plan heading'), findsNothing);
    expect(find.textContaining('Bold'), findsWidgets);
    expect(find.textContaining('italic'), findsWidgets);
    expect(find.textContaining('gone'), findsWidgets);
    expect(find.textContaining('inline'), findsWidgets);
    expect(find.textContaining('First'), findsWidgets);
    expect(find.textContaining('Second'), findsWidgets);
    expect(find.textContaining('Alpha'), findsWidgets);
    expect(find.textContaining('Beta'), findsWidgets);
    expect(find.textContaining('Quoted line'), findsWidgets);
    expect(find.textContaining('code block'), findsWidgets);
    expect(find.text('```'), findsNothing);
    expect(find.text('Pulse'), findsOneWidget);
    expect(find.text('[Pulse](https://pulse.blasto.dev)'), findsNothing);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Score'), findsOneWidget);
    expect(find.text('Recovery'), findsOneWidget);
    expect(find.text('95'), findsOneWidget);
    expect(find.text('| Name | Score |'), findsNothing);

    expect(
        styled(
            tester,
            (span) =>
                span.text == 'Bold' && span.style?.fontWeight == FontWeight.w700),
        isTrue);
    expect(
        styled(
            tester,
            (span) =>
                span.text == 'italic' &&
                span.style?.fontStyle == FontStyle.italic),
        isTrue);
    expect(
        styled(
            tester,
            (span) =>
                (span.text ?? '').contains('gone') &&
                span.style?.decoration == TextDecoration.lineThrough),
        isTrue);
  });

  testWidgets('Opens allowed Markdown links and ignores other schemes',
      (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(host(PulseMarkdown(
        '[Pulse](https://pulse.blasto.dev)\n\n[Skip](javascript:alert(1))',
        launch: (uri) async {
          opened.add(uri);
          return true;
        })));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pulse'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://pulse.blasto.dev')]);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://pulse.blasto.dev')]);
  });

  testWidgets('Shows a localized error when a link cannot open', (tester) async {
    await tester.pumpWidget(host(PulseMarkdown(
        '[Pulse](https://pulse.blasto.dev)',
        launch: (_) async => false)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pulse'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot open link'), findsOneWidget);
  });

  testWidgets('Shows a localized error when launching a link throws',
      (tester) async {
    await tester.pumpWidget(host(PulseMarkdown(
        '[Mail](mailto:help@blasto.dev)',
        launch: (_) async => throw Exception('no mail app'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mail'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot open link'), findsOneWidget);
  });
}
