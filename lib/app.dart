import 'dart:async';
import 'package:flutter/material.dart';
import 'car_voice.dart';
import 'core_sso.dart';
import 'labels.dart';
import 'help.dart';
import 'locale_controller.dart';
import 'l10n/app_localizations.dart';
import 'discover.dart';
import 'domain.dart' show DisplayError;
import 'opportunities.dart';
import 'server.dart';
import 'settings.dart';
import 'switcher_ui.dart';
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

typedef OpenServer = PulseClient Function(String url, {String? language});

class PulseApp extends StatefulWidget {
  final ServerStore store;
  final OpenServer open;
  final Future<bool> Function(Uri) browse;
  const PulseApp(
      {super.key,
      required this.store,
      this.open = PulseClient.new,
      this.browse = openBrowser});
  @override
  State<PulseApp> createState() => _PulseAppState();
}

class _PulseAppState extends State<PulseApp> with WidgetsBindingObserver {
  final callbacks = StreamController<Uri>.broadcast();

  /// Explains on the sign-in screen why the last session ended.
  String? farewell;

  @override
  void initState() {
    super.initState();
    // Registered before the navigator, which would treat a callback as a route.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  Future<bool> didPushRouteInformation(
      RouteInformation routeInformation) async {
    final uri = routeInformation.uri;
    if (uri.isScheme('blasto-pulse') && uri.host == 'open') {
      // A sibling can foreground Pulse but cannot supply session state.
      return true;
    }
    if (!isCoreCallback(uri)) {
      return false;
    }
    callbacks.add(uri);
    return true;
  }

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
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(workspace?.client?.switcher.refresh(resumed: true));
    }
  }

  void grantsChanged() {
    if (workspace?.client?.switcher.suspended == true && voice != null) {
      voice?.dispose();
      voice = null;
      setState(() {});
    }
  }

  void enter(Workspace w) {
    workspace = w;
    final grants = w.client?.switcher;
    grants?.addListener(grantsChanged);
    if (grants?.suspended != true) {
      voice = CarVoiceController(w, widget.store.prefs);
    }
    index = 0;
    farewell = null;
    w.client?.core?.onEnded = () {
      if (mounted && workspace == w) {
        exit(lookupAppLocalizations(languages.locale).coreEnded);
      }
    };
    languages.attach(w.client);
    unawaited(grants?.refresh());
  }

  void exit([String? message]) {
    farewell = message;
    voice?.dispose();
    voice = null;
    final old = workspace;
    old?.client?.switcher.removeListener(grantsChanged);
    workspace = null;
    languages.attach(null);
    old?.dispose();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    callbacks.close();
    voice?.dispose();
    languages.dispose();
    workspace?.client?.switcher.removeListener(grantsChanged);
    workspace?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = workspace;
    final grants = w?.client?.switcher;
    final suspended = grants?.suspended == true;
    Widget settings(Workspace active) =>
        Settings(active, voice, languages, mode, (value) {
          setState(() => mode = value);
          widget.store.saveTheme(value.name);
        }, exit, browse: widget.browse);

    return MaterialApp(
        // Drop any open routes when the workspace session changes.
        key: ValueKey((w, suspended)),
        locale: languages.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        debugShowCheckedModeBanner: false,
        onGenerateTitle: (context) => context.l10n.appTitle,
        theme: pulseTheme(false),
        darkTheme: pulseTheme(true),
        themeMode: mode,
        home: w == null
            ? _Access(widget.store, enter, widget.open, widget.browse,
                callbacks.stream, farewell)
            : ListenableBuilder(
                listenable: w,
                builder: (context, child) => Scaffold(
                    appBar: AppBar(
                        toolbarHeight: 56,
                        automaticallyImplyLeading: false,
                        titleSpacing: 4,
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        shape: Border(bottom: BorderSide(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xff3a3936)
                                : const Color(0xffd9d9cf))),
                        title: SwitcherTitle(grants),
                        actions: [
                          if (w.demo)
                            Padding(
                                padding: const EdgeInsets.only(right: 16),
                                child: Text(context.l10n.demoMode))
                          else if (!suspended)
                            IconButton(
                                tooltip: context.l10n.refresh,
                                onPressed: () async {
                                  try {
                                    await w.refresh();
                                  } catch (e) {
                                    if (context.mounted && grants?.suspended != true) {
                                      showFailure(context, e);
                                    }
                                  }
                                },
                                icon: const Icon(Icons.refresh))
                        ]),
                    body: SafeArea(
                        child: suspended ? settings(w) : IndexedStack(index: index, children: [
                      Discover(w),
                      Opportunities(w),
                      Worksheets(w),
                      settings(w)
                    ])),
                    bottomNavigationBar: suspended ? null : NavigationBar(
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
  final OpenServer open;
  final Future<bool> Function(Uri) browse;
  final Stream<Uri> callbacks;
  final String? message;
  const _Access(this.store, this.enter, this.open, this.browse, this.callbacks,
      this.message);
  @override
  State<_Access> createState() => _AccessState();
}

class _AccessState extends State<_Access> {
  late String url = widget.store.url;
  String email = '', password = '', token = '', mode = 'Sign in';
  String invite = '', name = '', company = '', useCase = '';
  bool waiting = false;
  bool get signup => mode == 'Initial Setup' || mode == 'Register';

  bool coreOffered = false, finishing = false;
  PulseClient? coreApi;
  CoreSignIn? coreAttempt;
  Timer? typing;
  late final StreamSubscription<Uri> links;

  @override
  void initState() {
    super.initState();
    links = widget.callbacks.listen(finishCore);
    findCore();
    final message = widget.message;
    if (message != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) notice(context, message);
      });
    }
  }

  @override
  void dispose() {
    links.cancel();
    typing?.cancel();
    coreApi?.close();
    super.dispose();
  }

  void changeServer(String value) {
    url = value;
    typing?.cancel();
    typing = Timer(const Duration(milliseconds: 600), findCore);
    if (coreOffered || coreAttempt != null) {
      setState(() {
        coreOffered = false;
        dropCore();
      });
    }
  }

  void dropCore() {
    coreApi?.close();
    coreApi = null;
    coreAttempt = null;
  }

  Future<void> findCore() async {
    final target = url;
    var found = false;
    PulseClient? api;
    try {
      api = widget.open(target);
      found = await api.offersCore();
    } catch (_) {
      // Password sign-in stays available.
    } finally {
      api?.close();
    }
    if (mounted && url == target) setState(() => coreOffered = found);
  }

  Future<void> startCore() async {
    final l = context.l10n;
    final target = url;
    setState(dropCore);
    final api = widget.open(target, language: l.localeName);
    try {
      final attempt = await api.startCore();
      if (!mounted || url != target) {
        api.close();
        return;
      }
      setState(() {
        coreApi = api;
        coreAttempt = attempt;
      });
      if (!await widget.browse(attempt.url)) {
        throw const CoreSsoException('Browser unavailable');
      }
    } catch (_) {
      if (coreApi == api && mounted) {
        setState(dropCore);
      } else {
        api.close();
      }
      throw DisplayError(l.coreSignInFailed);
    }
  }

  Future<void> finishCore(Uri callback) async {
    final api = coreApi, attempt = coreAttempt;
    // The browser also returns here after a sign-out, without a query.
    if (api == null || attempt == null || callback.query.isEmpty) return;
    final l = context.l10n;
    final String code;
    try {
      code = attempt.code(callback);
    } on CoreSsoException {
      // A callback for another attempt leaves this one open.
      notice(context, l.coreSignInFailed);
      return;
    }
    setState(() {
      coreApi = null;
      coreAttempt = null;
      finishing = true;
    });
    try {
      await api.finishCore(attempt, code);
      await openWorkspace(api);
    } catch (e) {
      api.close();
      if (mounted) {
        showFailure(context,
            e is CoreSsoException ? DisplayError(l.coreSignInFailed) : e);
      }
    } finally {
      if (mounted) setState(() => finishing = false);
    }
  }

  Future<void> openWorkspace(PulseClient api) async {
    final w = Workspace(api);
    try {
      await w.load();
    } on DisplayError {
      if (!api.switcher.suspended) {
        rethrow;
      }
    }
    await widget.store.saveUrl(api.baseUrl);
    if (!mounted) {
      w.dispose();
      return;
    }
    widget.enter(w);
  }

  Future<void> requestAccess() async {
    final l = context.l10n;
    if (name.trim().isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim())) {
      throw DisplayError(l.waitlistInvalid);
    }
    final api = widget.open(url, language: l.localeName);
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
    final api = widget.open(url, language: context.l10n.localeName);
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
      await openWorkspace(api);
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
          input(context.l10n.serverUrl, changeServer, initial: url),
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
            if (mode == 'Sign in' && coreOffered) ...[
              ActionButton(context.l10n.coreSignIn, startCore,
                  key: const ValueKey('coreSignIn')),
              if (finishing || coreAttempt != null)
                Text(
                    finishing
                        ? context.l10n.working
                        : context.l10n.coreContinue,
                    textAlign: TextAlign.center),
              const Divider(height: 24),
            ],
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
