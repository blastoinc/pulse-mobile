import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'blasto_accounts.dart';
import 'blasto_url.dart';
import 'car_voice.dart';
import 'core_sso.dart';
import 'qr_login.dart';
import 'qr_scan.dart';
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
import 'theme.dart';
import 'workspace.dart';

export 'theme.dart' show pulseTheme;

typedef OpenServer = PulseClient Function(String url, {String? language});

/// Customer release builds hide Demo Mode. Store review can keep it with
/// `--dart-define=STORE_REVIEW=true`. Debug and tests still offer it.
bool get offerDemoMode =>
    !kReleaseMode || const bool.fromEnvironment('STORE_REVIEW');

class PulseApp extends StatefulWidget {
  final ServerStore store;
  final OpenServer open;
  final Future<bool> Function(Uri) browse;
  final BlastoAccountStore accounts;
  final ScanQr scanQr;
  PulseApp(
      {super.key,
      required this.store,
      this.open = PulseClient.new,
      this.browse = openBrowser,
      this.scanQr = scanQrCode,
      BlastoAccountStore? accounts})
      : accounts = accounts ?? MemoryBlastoAccountStore();
  @override
  State<PulseApp> createState() => _PulseAppState();
}

String _keptName(BlastoAccount built, BlastoAccount? prior) {
  if (prior == null) return built.displayName;
  if (built.displayName.isEmpty) return prior.displayName;
  if (built.displayName == built.email &&
      prior.displayName.isNotEmpty &&
      prior.displayName != prior.email) {
    return prior.displayName;
  }
  return built.displayName;
}

class _PulseAppState extends State<PulseApp> with WidgetsBindingObserver {
  final callbacks = StreamController<Uri>.broadcast();

  /// Explains on the sign-in screen why the last session ended.
  String? farewell;

  BlastoAccountBook book = const BlastoAccountBook();
  bool restoring = true;
  bool adding = false;

  @override
  void initState() {
    super.initState();
    // Registered before the navigator, which would treat a callback as a route.
    WidgetsBinding.instance.addObserver(this);
    coreAuthChannel.setMethodCallHandler((call) async {
      if (call.method == 'callback' && call.arguments is String) {
        callbacks.add(Uri.parse(call.arguments as String));
      }
    });
    unawaited(restoreAccounts());
  }

  Future<void> restoreAccounts() async {
    book = await widget.accounts.load();
    final active = book.active;
    if (active != null && workspace == null && !adding) {
      try {
        await resumeAccount(active);
      } on Exception {
        // Keep the saved account and show sign-in if it cannot be restored.
      }
    }
    if (mounted) setState(() => restoring = false);
  }

  Future<void> persistAccount(PulseClient api, String blastoUrl,
      {String email = '', String? id}) async {
    final built = accountFromClient(api, blastoUrl, email: email);
    final current = book.accounts.where((account) =>
        account.id == (id ?? built.id));
    final prior = current.isEmpty ? null : current.first;
    final saved = BlastoAccount(
      id: id ?? built.id,
      blastoUrl: built.blastoUrl,
      email: built.email.isNotEmpty ? built.email : (prior?.email ?? ''),
      displayName: _keptName(built, prior),
      accessToken: built.accessToken,
      refreshToken: built.refreshToken,
      idToken: built.idToken,
      expiresAt: built.expiresAt,
      addedAt: current.isEmpty ? built.addedAt : current.first.addedAt,
    );
    book = book.upsert(saved);
    await widget.accounts.save(book);
    api.core?.onRenewed = () {
      unawaited(persistAccount(api, blastoUrl, email: email, id: saved.id));
    };
  }

  Future<void> resumeAccount(BlastoAccount account) async {
    final language = widget.store.language;
    final probe = widget.open(account.blastoUrl, language: language);
    late final BlastoEndpoints endpoints;
    try {
      endpoints = await resolveBlastoUrl(account.blastoUrl, probe.transport);
    } finally {
      probe.close();
    }
    final api = widget.open(endpoints.pulse, language: language);
    try {
      if (account.usesCore) {
        final expires = DateTime.tryParse(account.expiresAt) ?? DateTime.now();
        await api.restoreCore(
          accessToken: account.accessToken,
          idToken: account.idToken,
          refreshToken: account.refreshToken,
          expires: expires,
        );
      } else {
        api.token = account.accessToken;
      }
      final w = Workspace(api);
      try {
        await w.load();
      } on DisplayError {
        if (!api.switcher.suspended) rethrow;
      }
      await widget.store.saveUrl(api.baseUrl);
      await widget.store.saveBlastoUrl(account.blastoUrl);
      await persistAccount(api, account.blastoUrl,
          email: account.email, id: account.id);
      if (!mounted) {
        w.dispose();
        return;
      }
      enter(w);
    } catch (_) {
      api.close();
      rethrow;
    }
  }

  Future<void> switchAccount(String id) async {
    final next = book.accounts.where((account) => account.id == id);
    if (next.isEmpty) return;
    book = book.activate(id);
    await widget.accounts.save(book);
    exit();
    try {
      await resumeAccount(next.first);
    } on Exception {
      if (mounted) setState(() {});
    }
  }

  Future<void> addAccount() async {
    adding = true;
    exit();
  }

  Future<void> approveDevice(BuildContext host) async {
    final raw = await widget.scanQr(host);
    if (raw == null || raw.isEmpty || !host.mounted) return;
    final l = lookupAppLocalizations(languages.locale);
    try {
      final qr = parseQrLogin(raw);
      if (!qr.approvesDevice) throw const FormatException('qr');
      if (!await confirmQrApprove(host, qr.host) || !host.mounted) return;
      final api = workspace?.client;
      final token = api?.core?.accessToken ?? api?.token ?? '';
      final probe = widget.open(qr.core, language: languages.locale.languageCode);
      try {
        await approveQrLogin(qr.core, qr.challenge, token, probe.transport);
      } finally {
        probe.close();
      }
      if (host.mounted) notice(host, l.qrApproved);
    } on Exception {
      if (host.mounted) showFailure(host, DisplayError(l.qrApproveFailed));
    }
  }

  Future<void> forgetActiveAccount() async {
    final active = book.active;
    if (active == null) return;
    book = book.remove(active.id);
    await widget.accounts.save(book);
  }

  Future<void> signOutAccount([String? message]) async {
    final api = workspace?.client;
    try {
      await api?.logout();
    } catch (_) {}
    await forgetActiveAccount();
    final next = book.active;
    exit(next == null ? message : null);
    if (next != null) {
      try {
        await resumeAccount(next);
      } on Exception {
        if (mounted) setState(() {});
      }
    } else if (mounted) {
      setState(() {});
    }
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

  late final languages = LocaleController(widget.store)..addListener(rebuild);
  late final themes = ThemeController(widget.store)..addListener(rebuild);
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
    adding = false;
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
        unawaited(
            signOutAccount(lookupAppLocalizations(languages.locale).coreEnded));
      }
    };
    languages.attach(w.client);
    unawaited(themes.attach(w.client));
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
    unawaited(themes.attach(null));
    old?.dispose();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    coreAuthChannel.setMethodCallHandler(null);
    callbacks.close();
    voice?.dispose();
    languages.dispose();
    themes.dispose();
    workspace?.client?.switcher.removeListener(grantsChanged);
    workspace?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = workspace;
    final grants = w?.client?.switcher;
    final suspended = grants?.suspended == true;
    Widget settings(Workspace active) => Settings(
        active, voice, languages, themes, exit,
        browse: widget.browse, signedOut: forgetActiveAccount);

    void openSettings(BuildContext context, Workspace active) {
      FocusManager.instance.primaryFocus?.unfocus();
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (context) => Scaffold(
              appBar: AppBar(title: Text(context.l10n.settings)),
              body: SafeArea(
                  child: ListenableBuilder(
                      listenable: active,
                      builder: (context, child) => settings(active))))));
    }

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
        themeMode: themes.mode,
        home: restoring
            ? const Scaffold(body: SizedBox.shrink())
            : w == null
            ? _Access(widget.store, enter, widget.open, widget.browse,
                callbacks.stream, farewell, persistAccount, widget.scanQr,
                adding: adding,
                onCancelAdd: adding
                    ? () async {
                        adding = false;
                        final active = book.active;
                        if (active != null) {
                          try {
                            await resumeAccount(active);
                          } on Exception {
                            if (mounted) setState(() {});
                          }
                        } else if (mounted) {
                          setState(() {});
                        }
                      }
                    : null)
            : ListenableBuilder(
                listenable: w,
                builder: (context, child) => Scaffold(
                    appBar: AppBar(
                        toolbarHeight: 56,
                        automaticallyImplyLeading: false,
                        titleSpacing: 4,
                        backgroundColor: PulseTokens.of(context).canvas,
                        foregroundColor: PulseTokens.of(context).ink,
                        shape: Border(
                            bottom: BorderSide(
                                color: PulseTokens.of(context).line)),
                        title: SwitcherTitle(grants),
                        actions: [
                          if (w.demo)
                            Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(context.l10n.demoMode)),
                          if (!w.demo && !suspended)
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
                                icon: const Icon(Icons.refresh)),
                          if (!suspended)
                            PopupMenuButton<String>(
                                tooltip: context.l10n.account,
                                icon: const Icon(Icons.account_circle_outlined),
                                onSelected: (value) {
                                  if (value == 'settings') {
                                    openSettings(context, w);
                                  } else if (value == 'add') {
                                    unawaited(addAccount());
                                  } else if (value == 'signOut') {
                                    unawaited(signOutAccount());
                                  } else if (value == 'qrApprove') {
                                    unawaited(approveDevice(context));
                                  } else if (value.startsWith('account:')) {
                                    unawaited(switchAccount(
                                        value.substring('account:'.length)));
                                  }
                                },
                                itemBuilder: (context) {
                                  final l = context.l10n;
                                  final active = book.active;
                                  return [
                                    if (!w.demo && active != null)
                                      PopupMenuItem(
                                          enabled: false,
                                          child: Text(active.label.isEmpty
                                              ? l.account
                                              : active.label)),
                                    if (!w.demo)
                                      for (final account in book.accounts)
                                        if (account.id != active?.id)
                                          PopupMenuItem(
                                              value: 'account:${account.id}',
                                              child: Text(account.label.isEmpty
                                                  ? account.email
                                                  : account.label)),
                                    if (!w.demo)
                                      PopupMenuItem(
                                          value: 'add',
                                          child: Text(l.addAnotherAccount)),
                                    if (!w.demo)
                                      PopupMenuItem(
                                          value: 'qrApprove',
                                          child: Text(l.scanQrApprove)),
                                    PopupMenuItem(
                                        value: 'settings',
                                        child: Text(l.settings)),
                                    if (!w.demo)
                                      PopupMenuItem(
                                          value: 'signOut',
                                          child: Text(l.signOut)),
                                  ];
                                })
                        ]),
                    body: SafeArea(
                        child: suspended ? settings(w) : IndexedStack(index: index, children: [
                      Discover(w),
                      Opportunities(w)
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
                              label: context.l10n.opportunities)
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
  final Future<void> Function(PulseClient api, String blastoUrl, {String email})
      persist;
  final ScanQr scanQr;
  final bool adding;
  final Future<void> Function()? onCancelAdd;
  const _Access(this.store, this.enter, this.open, this.browse, this.callbacks,
      this.message, this.persist, this.scanQr,
      {this.adding = false, this.onCancelAdd});
  @override
  State<_Access> createState() => _AccessState();
}

class _AccessState extends State<_Access> {
  late String url = widget.store.blastoUrl;
  String email = '', password = '', token = '', mode = 'Sign in';
  String invite = '', name = '', company = '', useCase = '';
  bool waiting = false;
  bool get signup => mode == 'Initial Setup' || mode == 'Register';

  bool finishing = false;
  bool starting = false;
  PulseClient? coreApi;
  CoreSignIn? coreAttempt;
  late final StreamSubscription<Uri> links;

  @override
  void initState() {
    super.initState();
    links = widget.callbacks.listen(finishCore);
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
    coreApi?.close();
    super.dispose();
  }

  void dropCore() {
    coreApi?.close();
    coreApi = null;
    coreAttempt = null;
  }

  Future<BlastoEndpoints> locate() async {
    final l = context.l10n;
    if (url.trim().isEmpty) {
      throw DisplayError(l.needBlastoUrl);
    }
    late final String entered;
    try {
      entered = normalizeBlastoUrl(url);
    } on FormatException {
      throw DisplayError(l.badUrl);
    }
    final probe = widget.open(entered, language: l.localeName);
    try {
      return await resolveBlastoUrl(entered, probe.transport);
    } on FormatException {
      throw DisplayError(l.pulseMissing);
    } finally {
      probe.close();
    }
  }

  Future<void> startCore() async {
    final l = context.l10n;
    final endpoints = await locate();
    if (endpoints.core == null) {
      throw DisplayError(l.coreUnavailable);
    }
    setState(dropCore);
    final api = widget.open(endpoints.pulse, language: l.localeName);
    try {
      final attempt = await api.startCore();
      if (!mounted) {
        api.close();
        return;
      }
      setState(() {
        coreApi = api;
        coreAttempt = attempt;
      });
      await widget.store.saveBlastoUrl(endpoints.entered);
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

  Future<void> redeemQr() async {
    final raw = await widget.scanQr(context);
    if (raw == null || raw.isEmpty || !mounted) return;
    final l = context.l10n;
    late final QrLogin qr;
    try {
      qr = parseQrLogin(raw);
      if (!qr.linksDevice) throw const FormatException('qr');
    } on FormatException {
      throw DisplayError(l.qrInvalid);
    }
    final language = l.localeName;
    final probe = widget.open(qr.core, language: language);
    late final QrRedeemed redeemed;
    late final BlastoEndpoints endpoints;
    try {
      redeemed = await redeemQrLogin(qr.core, qr.code, probe.transport);
      endpoints = await resolveBlastoUrl(qr.core, probe.transport);
    } on Exception {
      probe.close();
      throw DisplayError(l.qrFailed);
    }
    probe.close();
    final api = widget.open(endpoints.pulse, language: language);
    try {
      if (redeemed.usesCore) {
        final expires = DateTime.tryParse(redeemed.expiresAt) ??
            DateTime.now().toUtc().add(Duration(
                seconds: redeemed.expiresIn > 0 ? redeemed.expiresIn : 300));
        await api.restoreCore(
          accessToken: redeemed.accessToken,
          idToken: redeemed.idToken,
          refreshToken: redeemed.refreshToken,
          expires: expires,
        );
      } else {
        api.token = redeemed.accessToken;
      }
      email = redeemed.email;
      await openWorkspace(api, blastoUrl: qr.core);
    } catch (_) {
      api.close();
      throw DisplayError(l.qrFailed);
    }
  }

  Future<void> openWorkspace(PulseClient api, {String? blastoUrl}) async {
    final w = Workspace(api);
    try {
      await w.load();
    } on DisplayError {
      if (!api.switcher.suspended) {
        rethrow;
      }
    }
    await widget.store.saveUrl(api.baseUrl);
    final saved = blastoUrl ??
        (url.trim().isEmpty ? api.baseUrl : normalizeBlastoUrl(url));
    await widget.store.saveBlastoUrl(saved);
    await widget.persist(api, saved, email: email.trim());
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
    final endpoints = await locate();
    final api = widget.open(endpoints.pulse, language: l.localeName);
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
    final language = context.l10n.localeName;
    if (signup && invite.trim().isEmpty) {
      throw DisplayError(context.l10n.inviteRequired);
    }
    final endpoints = await locate();
    final api = widget.open(endpoints.pulse, language: language);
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
      if (mode == 'Sign in') {
        TextInput.finishAutofillContext(shouldSave: true);
      }
      await openWorkspace(api);
    } catch (_) {
      api.close();
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PulseTokens.of(context);
    final l = context.l10n;
    return Scaffold(
        body: SafeArea(
            child: PageBody([
      const SizedBox(height: 28),
      Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                            height: 4,
                            decoration: BoxDecoration(
                                gradient: LinearGradient(
                                    colors: tokens.brandGradient))),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                      child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          child: Image.asset(
                                              'assets/repo-icons/pulse-512.png',
                                              width: 72,
                                              height: 72,
                                              excludeFromSemantics: true))),
                                  const SizedBox(height: 16),
                                  Text(l.appTitle,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium),
                                  const SizedBox(height: 20),
                                  TextFormField(
                                      key: const ValueKey('blastoUrl'),
                                      initialValue: url,
                                      keyboardType: TextInputType.url,
                                      autocorrect: false,
                                      onChanged: (value) => url = value,
                                      decoration: InputDecoration(
                                          labelText: l.blastoUrl,
                                          hintText: l.blastoUrlHint)),
                                  const SizedBox(height: 16),
                                  FilledButton(
                                      key: const ValueKey('coreSignIn'),
                                      onPressed: finishing || starting
                                          ? null
                                          : () async {
                                              setState(() => starting = true);
                                              try {
                                                await startCore();
                                              } catch (e) {
                                                if (context.mounted) {
                                                  showFailure(context, e);
                                                }
                                              } finally {
                                                if (mounted) {
                                                  setState(
                                                      () => starting = false);
                                                }
                                              }
                                            },
                                      child: Text(l.coreSignIn)),
                                  const SizedBox(height: 8),
                                  OutlinedButton(
                                      key: const ValueKey('scanQr'),
                                      onPressed: finishing || starting
                                          ? null
                                          : () async {
                                              try {
                                                await redeemQr();
                                              } catch (e) {
                                                if (context.mounted) {
                                                  showFailure(context, e);
                                                }
                                              }
                                            },
                                      child: Text(l.scanQrCode)),
                                  const SizedBox(height: 12),
                                  Text(l.oneSignIn,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: tokens.muted)),
                                  if (widget.adding &&
                                      widget.onCancelAdd != null)
                                    TextButton(
                                        onPressed: () =>
                                            unawaited(widget.onCancelAdd!()),
                                        child: Text(l.cancel)),
                                  if (finishing || coreAttempt != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                        finishing
                                            ? l.working
                                            : l.coreContinue,
                                        textAlign: TextAlign.center)
                                  ],
                                  const SizedBox(height: 8),
                                  ExpansionTile(
                                      key: const ValueKey('moreOptions'),
                                      tilePadding: EdgeInsets.zero,
                                      childrenPadding: EdgeInsets.zero,
                                      title: Text(l.moreOptions),
                                      children: [
                                        if (waiting) ...[
                                          input(l.waitlistName, (v) => name = v,
                                              initial: name,
                                              key: const ValueKey(
                                                  'waitlistName')),
                                          input(l.email, (v) => email = v,
                                              initial: email,
                                              key: const ValueKey(
                                                  'waitlistEmail')),
                                          input(l.waitlistCompany,
                                              (v) => company = v,
                                              initial: company,
                                              key: const ValueKey('company')),
                                          input(l.waitlistUse,
                                              (v) => useCase = v,
                                              initial: useCase,
                                              lines: 2,
                                              key: const ValueKey('useCase')),
                                          ActionButton(
                                              l.waitlistSend, requestAccess,
                                              key: const ValueKey(
                                                  'sendWaitlist')),
                                          TextButton(
                                              onPressed: () => setState(
                                                  () => waiting = false),
                                              child: Text(l.cancel)),
                                        ] else ...[
                                          Wrap(spacing: 6, children: [
                                            for (final m in [
                                              'Sign in',
                                              'Initial Setup',
                                              'Register'
                                            ])
                                              ChoiceChip(
                                                  label: Text(l.option(m)),
                                                  selected: mode == m,
                                                  onSelected: (_) =>
                                                      setState(() => mode = m))
                                          ]),
                                          AutofillGroup(
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.stretch,
                                                  children: [
                                                input(l.email, (v) => email = v,
                                                    initial: email,
                                                    key: const ValueKey(
                                                        'signInEmail'),
                                                    autofillHints: mode ==
                                                            'Sign in'
                                                        ? const [
                                                            AutofillHints
                                                                .username,
                                                            AutofillHints.email
                                                          ]
                                                        : null,
                                                    keyboardType: TextInputType
                                                        .emailAddress,
                                                    textInputAction:
                                                        TextInputAction.next),
                                                if (mode == 'Reset password')
                                                  input(l.resetToken,
                                                      (v) => token = v,
                                                      key: const ValueKey(
                                                          'token')),
                                                if (mode != 'Forgot Password')
                                                  input(l.password,
                                                      (v) => password = v,
                                                      secret: true,
                                                      initial: password,
                                                      key: const ValueKey(
                                                          'password'),
                                                      autofillHints: mode ==
                                                              'Sign in'
                                                          ? const [
                                                              AutofillHints
                                                                  .password
                                                            ]
                                                          : null,
                                                      textInputAction:
                                                          TextInputAction.done),
                                              ])),
                                          if (signup) ...[
                                            input(l.inviteCode, (v) => invite = v,
                                                initial: invite,
                                                key: const ValueKey('invite')),
                                            TextButton(
                                                onPressed: () => setState(
                                                    () => waiting = true),
                                                child: Text(l.waitlistLink)),
                                          ],
                                          ActionButton(
                                              mode == 'Forgot Password'
                                                  ? l.requestReset
                                                  : l.option(mode),
                                              connect),
                                          TextButton(
                                              onPressed: () => setState(() =>
                                                  mode = 'Forgot Password'),
                                              child: Text(l.forgot)),
                                          if (mode == 'Forgot Password')
                                            TextButton(
                                                onPressed: () => setState(() =>
                                                    mode = 'Reset password'),
                                                child: Text(l.haveToken)),
                                        ]
                                      ])
                                ]))
                      ])))),
      if (offerDemoMode)
        OutlinedButton.icon(
            icon: const Icon(Icons.offline_bolt_outlined),
            label: Text(l.demoMode),
            onPressed: () async {
              final w = Workspace(null);
              await w.load();
              if (!mounted) return;
              widget.enter(w);
            }),
      const HelpEntry(null)
    ])));
  }
}
