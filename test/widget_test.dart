import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_mobile/app.dart';
import 'package:pulse_mobile/date_format.dart';
import 'package:pulse_mobile/markdown_view.dart';
import 'package:pulse_mobile/server.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tapLabel(WidgetTester tester, String label) async {
  final target = find.text(label).first;
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> openAccountSettings(WidgetTester tester,
    {String account = 'Account', String settings = 'Settings'}) async {
  await tester.tap(find.byTooltip(account));
  await tester.pumpAndSettle();
  await tapLabel(tester, settings);
}

Future<void> openSampleWorksheet(WidgetTester tester) async {
  final target = find.byKey(const ValueKey('worksheet-sample'));
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> closeSettings(WidgetTester tester) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  if (navigator.canPop()) {
    navigator.pop();
    await tester.pumpAndSettle();
  }
}

Future<void> start(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(PulseApp(store: ServerStore(prefs)));
  await tester.pumpAndSettle();
  expect(find.text('Blasto URL'), findsOneWidget);
  expect(find.text('Sign in with Blasto Core'), findsOneWidget);
  expect(find.text('One sign-in works across all Blasto apps.'), findsOneWidget);
  expect(find.text('Initial Setup'), findsNothing);
  expect(find.text('Forgot Password'), findsNothing);
  expect(find.text('Email'), findsNothing);
  await tapLabel(tester, 'Demo Mode');
  expect(find.text('New research run'), findsOneWidget);
}

void main() {
  setUpAll(initializeDates);
  test('Debug builds still offer Demo Mode', () {
    expect(offerDemoMode, isTrue);
  });

  testWidgets('Only signup requires an invite and offers the waitlist',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(PulseApp(store: ServerStore(prefs)));
    await tester.pumpAndSettle();
    final invite = find.text('Invite Code');
    const link = 'Need an invite? Request waitlist access';
    expect(invite, findsNothing);
    expect(find.text(link), findsNothing);
    await tapLabel(tester, 'More options');
    await tapLabel(tester, 'Initial Setup');
    expect(invite, findsOneWidget);
    final submit = find.widgetWithText(FilledButton, 'Initial Setup');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Enter your invite code.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Register');
    expect(invite, findsOneWidget);
    await tapLabel(tester, link);
    expect(find.text('Full name'), findsOneWidget);
    expect(invite, findsNothing);
    await tapLabel(tester, 'Cancel');
    await tapLabel(tester, 'Sign in');
    expect(invite, findsNothing);
    expect(find.text(link), findsNothing);
  });

  testWidgets('Change language offline and persist it across app restarts',
      (tester) async {
    await start(tester);
    await openAccountSettings(tester);
    await tapLabel(tester, 'System Default');
    await tester.tap(find.text('Español').last);
    await tester.pumpAndSettle();
    expect(find.text('Idioma'), findsOneWidget);
    await closeSettings(tester);
    await tapLabel(tester, 'Explorar');
    expect(find.text('Nueva investigación'), findsOneWidget);
    await tapLabel(tester, 'Oportunidades');
    expect(find.text('Cola de recuperación'), findsWidgets);
    expect(find.text('Fichas de planificación'), findsOneWidget);
    await openSampleWorksheet(tester);
    expect(find.text('25% completado · decisiones guardadas'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('language'), 'es');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(PulseApp(store: ServerStore(prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Modo de demostración'), findsOneWidget);
  });

  testWidgets('Demo spans Discover and Opportunities and launches a research run',
      (tester) async {
    await start(tester);
    expect(find.text('Worksheets'), findsNothing);
    expect(find.text('Settings'), findsNothing);
    await tapLabel(tester, 'Run research');
    expect(find.text('Patient intake'), findsWidgets);
    expect(find.textContaining('Healthcare · 5 opportunities'), findsOneWidget);
    await tapLabel(tester, 'Opportunities');
    expect(find.text('Ranked opportunities'), findsOneWidget);
    expect(find.text('Planning Worksheets'), findsOneWidget);
    await openAccountSettings(tester);
    expect(find.text('Setup walkthrough'), findsOneWidget);
    expect(find.text('Blasto Core'), findsNothing);
    await tapLabel(tester, 'Setup walkthrough');
    expect(find.text('Blasto Core'), findsWidgets);
    await tapLabel(tester, 'Setup walkthrough');
    await tapLabel(tester, 'Dark');
    expect(Theme.of(tester.element(find.text('Dark'))).brightness,
        Brightness.dark);
    expect(
        Theme.of(tester.element(find.text('Dark'))).scaffoldBackgroundColor,
        const Color(0xFF141318));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_preference'), 'dark');
    await closeSettings(tester);
    await tapLabel(tester, 'Discover');
    expect(find.text('Recent research runs'), findsOneWidget);
  });
  testWidgets('Review a score, challenge assumptions and preview the handoff',
      (tester) async {
    await start(tester);
    await tapLabel(tester, 'Opportunities');
    await tapLabel(tester, 'Recovery queue');
    expect(find.text("Devil's Advocate"), findsOneWidget);
    expect(find.text('Failure modes'), findsOneWidget);
    await tapLabel(tester, 'Run stress test');
    await tapLabel(tester, 'Send to Blasto Vibe');
    expect(find.text('Demo brief · nothing sent'), findsOneWidget);
    expect(find.byType(PulseMarkdown), findsOneWidget);
    expect(find.text('Recovery queue'), findsWidgets);
    expect(find.text('# Recovery queue'), findsNothing);
    expect(find.textContaining('Missing documents trigger repeat calls'),
        findsWidgets);
  });
  testWidgets('Confirm worksheet recommendations and preview Markdown',
      (tester) async {
    await start(tester);
    await tapLabel(tester, 'Opportunities');
    await openSampleWorksheet(tester);
    expect(find.text('25% complete · saved decisions'), findsOneWidget);
    await tapLabel(tester, '2  What evidence can you collect?');
    await tapLabel(tester, 'Time logs');
    await tapLabel(tester, 'Apply Decisions');
    expect(find.text('100% complete · saved decisions'), findsOneWidget);
    await tapLabel(tester, 'Export Markdown');
    expect(find.text('Markdown preview'), findsOneWidget);
    expect(find.byType(PulseMarkdown), findsOneWidget);
    expect(find.textContaining('Interviews, Time logs'), findsOneWidget);
    expect(find.text('# Recovery queue'), findsNothing);
    expect(find.text('Recovery queue'), findsWidgets);
  });
}
