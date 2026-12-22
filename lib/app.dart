import 'package:flutter/material.dart';
import 'car_voice.dart';
import 'labels.dart';
import 'help.dart';
import 'locale_controller.dart';
import 'l10n/app_localizations.dart';
import 'discover.dart';
import 'domain.dart' show DisplayError;
import 'opportunities.dart';
import 'server.dart';
import 'settings.dart';
import 'worksheets.dart';
import 'workspace.dart';

ThemeData pulseTheme(bool dark) {
  final bg = dark ? const Color(0xff1f1e1d) : const Color(0xfff7f6f2);
  final card = dark ? const Color(0xff282725) : const Color(0xfffffefa);
  final accent = dark ? const Color(0xfff29a75) : const Color(0xffad4828);
  final scheme = ColorScheme.fromSeed(
          seedColor: accent,
          brightness: dark ? Brightness.dark : Brightness.light)
      .copyWith(primary: accent, surface: card);
  return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarThemeData(
          backgroundColor: bg, foregroundColor: accent, centerTitle: false),
      cardTheme: CardThemeData(
          color: card,
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 6),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: scheme.outlineVariant))),
      inputDecorationTheme:
          const InputDecorationThemeData(border: OutlineInputBorder()),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: card,
          indicatorColor: accent.withValues(alpha: 0.18)));
}

class PulseApp extends StatefulWidget {
  final ServerStore store;
  const PulseApp({super.key, required this.store});
  @override
  State<PulseApp> createState() => _PulseAppState();
}

class _PulseAppState extends State<PulseApp> {
  late ThemeMode mode =
      ThemeMode.values.where((m) => m.name == widget.store.theme).firstOrNull ??
          ThemeMode.system;
  late final languages = LocaleController(widget.store)..addListener(rebuild);
  void rebuild() {
    workspace?.localize(lookupAppLocalizations(languages.locale));
    setState(() {});
  }

  Workspace? workspace;
  CarVoiceController? voice;
  int index = 0;
  void enter(Workspace w) {
    workspace = w;
    voice = CarVoiceController(w, widget.store.prefs);
    index = 0;
    languages.attach(w.client);
  }

  void exit() {
    voice?.dispose();
    voice = null;
    final old = workspace;
    workspace = null;
    languages.attach(null);
    old?.dispose();
  }

  @override
  void dispose() {
    voice?.dispose();
    languages.dispose();
    workspace?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = workspace;
    return MaterialApp(
        // Drop any open routes when the workspace session changes.
        key: ObjectKey(w),
        locale: languages.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        debugShowCheckedModeBanner: false,
        onGenerateTitle: (context) => context.l10n.appTitle,
        theme: pulseTheme(false),
        darkTheme: pulseTheme(true),
        themeMode: mode,
        home: w == null
            ? _Access(widget.store, enter)
            : ListenableBuilder(
                listenable: w,
                builder: (context, child) => Scaffold(
                    appBar: AppBar(
                        title: Text(context.l10n.appTitle),
                        leading: const Icon(Icons.monitor_heart_outlined),
                        actions: [
                          if (w.demo)
                            Padding(
                                padding: const EdgeInsets.only(right: 16),
                                child: Text(context.l10n.demoMode))
                          else
                            IconButton(
                                tooltip: context.l10n.refresh,
                                onPressed: () async {
                                  try {
                                    await w.refresh();
                                  } catch (e) {
                                    if (context.mounted) {
                                      showFailure(context, e);
                                    }
                                  }
                                },
                                icon: const Icon(Icons.refresh))
                        ]),
                    body: SafeArea(
                        child: IndexedStack(index: index, children: [
                      Discover(w),
                      Opportunities(w),
                      Worksheets(w),
                      Settings(w, voice!, languages, mode, (value) {
                        setState(() => mode = value);
                        widget.store.saveTheme(value.name);
                      }, exit)
                    ])),
                    bottomNavigationBar: NavigationBar(
                        selectedIndex: index,
                        onDestinationSelected: (i) {
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => index = i);
                        },
                        destinations: [
                          NavigationDestination(
                              icon: const Icon(Icons.explore_outlined),
                              label: context.l10n.discover),
                          NavigationDestination(
                              icon: const Icon(Icons.insights),
                              label: context.l10n.opportunities),
                          NavigationDestination(
                              icon: const Icon(Icons.assignment_outlined),
                              label: context.l10n.worksheets),
                          NavigationDestination(
                              icon: const Icon(Icons.tune),
                              label: context.l10n.settings)
                        ]))));
  }
}

class _Access extends StatefulWidget {
  final ServerStore store;
  final ValueChanged<Workspace> enter;
  const _Access(this.store, this.enter);
  @override
  State<_Access> createState() => _AccessState();
}

class _AccessState extends State<_Access> {
  late String url = widget.store.url;
  String email = '', password = '', token = '', mode = 'Sign in';
  String invite = '', name = '', company = '', useCase = '';
  bool waiting = false;
  bool get signup => mode == 'Initial Setup' || mode == 'Register';

  Future<void> requestAccess() async {
    final l = context.l10n;
    if (name.trim().isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim())) {
      throw DisplayError(l.waitlistInvalid);
    }
    final api = PulseClient(url, language: l.localeName);
    try {
      await api.submitWaitlist(
          name: name, email: email, company: company, useCase: useCase,
          language: l.localeName);
    } on Exception {
      throw DisplayError(l.waitlistFailed);
    } finally {
      api.close();
    }
    if (!mounted || !waiting) return;
    setState(() {
      waiting = false;
      name = company = useCase = '';
    });
    notice(context, l.waitlistSuccess);
  }

  Future<void> connect() async {
    if (signup && invite.trim().isEmpty) {
      throw DisplayError(context.l10n.inviteRequired);
    }
    final api = PulseClient(url, language: context.l10n.localeName);
    try {
      if (mode == 'Forgot Password') {
        await api.forgotPassword(email.trim());
        api.close();
        if (!mounted) return;
        notice(context, context.l10n.checkEmail);
        setState(() => mode = 'Reset password');
        return;
      }
      if (mode == 'Reset password') {
        await api.resetPassword(token.trim(), password);
        api.close();
        if (!mounted) return;
        setState(() => mode = 'Sign in');
        notice(context, context.l10n.passwordUpdated);
        return;
      }
      await api.login(email.trim(), password,
          setup: mode == 'Initial Setup',
          register: mode == 'Register',
          inviteCode: signup ? invite : null);
      final w = Workspace(api);
      await w.load();
      await widget.store.saveUrl(api.baseUrl);
      if (!mounted) {
        w.dispose();
        return;
      }
      widget.enter(w);
    } catch (_) {
      api.close();
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
          body: SafeArea(
              child: PageBody([
        const SizedBox(height: 28),
        Icon(Icons.monitor_heart_outlined,
            size: 52, color: Theme.of(context).colorScheme.primary),
        Text(context.l10n.appTitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium),
        Text(context.l10n.tagline, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Panel([
          input(context.l10n.serverUrl, (v) => url = v, initial: url),
          if (waiting) ...[
            input(context.l10n.waitlistName, (v) => name = v,
                initial: name, key: const ValueKey('waitlistName')),
            input(context.l10n.email, (v) => email = v, initial: email,
                key: const ValueKey('waitlistEmail')),
            input(context.l10n.waitlistCompany, (v) => company = v,
                initial: company, key: const ValueKey('company')),
            input(context.l10n.waitlistUse, (v) => useCase = v,
                initial: useCase, lines: 2, key: const ValueKey('useCase')),
            ActionButton(context.l10n.waitlistSend, requestAccess,
                key: const ValueKey('sendWaitlist')),
            TextButton(
                onPressed: () => setState(() => waiting = false),
                child: Text(context.l10n.cancel)),
          ] else ...[
            Wrap(spacing: 6, children: [
              for (final m in ['Sign in', 'Initial Setup', 'Register'])
                ChoiceChip(
                    label: Text(context.l10n.option(m)),
                    selected: mode == m,
                    onSelected: (_) => setState(() => mode = m))
            ]),
            input(context.l10n.email, (v) => email = v, initial: email),
            if (mode == 'Reset password')
              input(context.l10n.resetToken, (v) => token = v,
                  key: const ValueKey('token')),
            if (mode != 'Forgot Password')
              input(context.l10n.password, (v) => password = v,
                  secret: true,
                  initial: password,
                  key: const ValueKey('password')),
            if (signup) ...[
              input(context.l10n.inviteCode, (v) => invite = v,
                  initial: invite, key: const ValueKey('invite')),
              TextButton(
                  onPressed: () => setState(() => waiting = true),
                  child: Text(context.l10n.waitlistLink)),
            ],
            ActionButton(
                mode == 'Forgot Password'
                    ? context.l10n.requestReset
                    : context.l10n.option(mode),
                connect),
            TextButton(
                onPressed: () => setState(() => mode = 'Forgot Password'),
                child: Text(context.l10n.forgot)),
            if (mode == 'Forgot Password')
              TextButton(
                  onPressed: () => setState(() => mode = 'Reset password'),
                  child: Text(context.l10n.haveToken)),
          ],
        ]),
        OutlinedButton.icon(
            icon: const Icon(Icons.offline_bolt_outlined),
            label: Text(context.l10n.demoMode),
            onPressed: () async {
              final w = Workspace(null);
              await w.load();
              if (!mounted) return;
              widget.enter(w);
            }),
        const HelpEntry(null)
      ])));
}
