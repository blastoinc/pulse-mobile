import 'dart:convert';
import 'dart:ui' show Locale;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_switcher.dart';
import 'core_sso.dart';
import 'domain.dart';
import 'help_docs.dart';
import 'language.dart';
import 'l10n/app_localizations.dart';

class ServerStore {
  final SharedPreferences prefs;
  const ServerStore(this.prefs);
  String? get language {
    final value = prefs.getString('language');
    return value == 'system' ? value : normalizeLanguage(value);
  }

  Future<bool> saveLanguage(String value) => prefs.setString('language', value);
  String get url => prefs.getString('url') ?? '';
  String get blastoUrl => prefs.getString('blasto_url') ?? url;
  String get theme {
    final value =
        prefs.getString('theme_preference') ?? prefs.getString('theme') ?? '';
    return value == 'light' || value == 'dark' || value == 'system'
        ? value
        : 'system';
  }

  Future<bool> saveTheme(String name) => prefs.setString(
      'theme_preference',
      name == 'light' || name == 'dark' || name == 'system' ? name : 'system');
  Future<bool> saveUrl(String value) => prefs.setString('url', value);
  Future<bool> saveBlastoUrl(String value) =>
      prefs.setString('blasto_url', value);
}

class PulseClient {
  final String baseUrl;
  final http.Client _http;
  String language;
  String? accountLanguage;
  AppLocalizations get messages => lookupAppLocalizations(Locale(language));
  String _token;
  String get token => _token;
  set token(String value) {
    if (value != _token) {
      _resetGrants();
      _token = value;
    }
  }

  /// Set after Blasto Core sign-in. It supplies and renews the bearer token.
  CoreSession? _core;
  CoreSession? get core => _core;
  set core(CoreSession? value) {
    if (value != _core) {
      _resetGrants();
      _core = value;
    }
  }

  String apiVersion = '';
  http.Client get transport => _http;
  PulseClient(String url,
      {http.Client? client, String token = '', String? language})
      : _token = token,
        language = normalizeLanguage(language) ?? DEFAULT_LANGUAGE,
        baseUrl = url.trim().replaceFirst(RegExp(r'/+$'), ''),
        _http = client ?? http.Client() {
    final uri = Uri.parse(baseUrl);
    if (!['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw DisplayFormatError(messages.badUrl);
    }
  }

  void _resetGrants() {
    _switcher.endSession();
    _switcher = AppSwitcher(_fetchSwitcher);
  }

  late AppSwitcher _switcher = AppSwitcher(_fetchSwitcher);
  AppSwitcher get switcher => _switcher;

  Future<Json> _fetchSwitcher() async {
    if (core == null && token.isEmpty) {
      throw const PulseHttpError(401, '');
    }
    final session = _switcher;
    try {
      final data = object(jsonDecode(await _send('app-switcher', 'GET', null)));
      if (data.containsKey('switcher')) {
        return data;
      }
    } on PulseHttpError catch (error) {
      if (error.status != 404 && error.status != 405) {
        rethrow;
      }
    }
    if (session != _switcher || session.suspended ||
        (core == null && token.isEmpty)) {
      throw const PulseHttpError(401, '');
    }
    return object(jsonDecode(await _send('entitlements', 'GET', null)));
  }

  void close() {
    _switcher.endSession();
    core?.close();
    _http.close();
  }

  /// Whether this server offers Blasto Core sign-in.
  Future<bool> offersCore() => usesCore(baseUrl, _http);

  Future<CoreSignIn> startCore() async =>
      CoreSignIn(await CoreProvider.find(baseUrl, _http));

  Future<void> finishCore(CoreSignIn attempt, String code) async {
    core = await attempt.exchange(code, _http);
  }

  /// Restores a shared Core session from another Blasto app or a previous launch.
  Future<void> restoreCore({
    required String accessToken,
    required String idToken,
    String? refreshToken,
    required DateTime expires,
  }) async {
    core = CoreSession.restore(
      await CoreProvider.find(baseUrl, _http),
      _http,
      accessToken: accessToken,
      idToken: idToken,
      refreshToken: refreshToken,
      expires: expires,
    );
    await core!.ensureFresh();
  }

  Future<String> _send(String path, String method, Json? data) async {
    final grants = _switcher;
    final session = path == 'v1/waitlist' ? null : core;
    await session?.ensureFresh();
    final bearer = session?.accessToken ?? token;
    final req = http.Request(method, Uri.parse('$baseUrl/api/$path'))
      ..followRedirects = false
      ..headers['Accept-Language'] = language;
    if (bearer.isNotEmpty && path != 'v1/waitlist') {
      req.headers['Authorization'] = 'Bearer $bearer';
    }
    if (data != null) {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(data));
    }
    final res = await _http
        .send(req)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 90));
    final body = utf8.decode(res.bodyBytes, allowMalformed: res.statusCode >= 400);
    if (res.statusCode == 402 && bearer.isNotEmpty && path != 'v1/waitlist') {
      Uri? renewal;
      try {
        final data = object(jsonDecode(body));
        final url = Uri.tryParse(str(data['renewUrl']));
        if (data['code'] == 'LICENSE_SUSPENDED' && url != null &&
            url.scheme == 'https' && url.host.isNotEmpty &&
            url.userInfo.isEmpty) {
          renewal = url;
        }
      } on FormatException {
        // Fail closed even if a proxy replaced the response body.
      }
      grants.suspend(renewal);
    }
    if (res.statusCode == 401 && session != null) {
      try {
        // Core tells whether the person signed out in another Blasto app.
        await session.refresh();
      } on Exception {
        // The request still fails with its own message.
      }
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String message = messages.httpError(res.statusCode.toString());
      try {
        message = str(object(jsonDecode(body))['error'], message);
      } on FormatException {/* Non-JSON proxy error. */}
      if (path == 'auth/setup' || path == 'auth/register') {
        message = switch (message) {
          'INVITE_REQUIRED' => messages.inviteRequired,
          'INVITE_INVALID' || 'INVITE_REVOKED' || 'INVITE_EXPIRED' ||
          'INVITE_EXHAUSTED' => messages.inviteUnavailable,
          _ => message,
        };
      }
      throw PulseHttpError(res.statusCode, message);
    }
    return body;
  }

  Future<Json> _call(String path, [String method = 'GET', Json? data]) async {
    final grants = _switcher;
    final j = object(jsonDecode(await _send(path, method, data)));
    apiVersion = j['api_version'].toString();
    if (apiVersion != '1') {
      throw DisplayFormatError(messages.badVersion);
    }
    if (token.isNotEmpty || core != null) {
      grants.observeRevision(j['entitlements_revision'] ?? j['entitlement_revision'] ??
          object(j['switcher'])['revision'] ?? object(j['entitlements'])['revision']);
    }
    return j;
  }

  Future<List<HelpArticle>> helpDocs() async {
    final frozen = frozenDocs(messages);
    final lang = language;
    try {
      final data = await _call('help/docs?lang=$lang')
          .timeout(const Duration(seconds: 8));
      if (data['language'] == lang) return readDocs(data, frozen);
    } on Exception {
      // Offline, older server or incompatible response.
    }
    return frozen;
  }

  Future<HelpAnswer> askHelp(List<HelpMessage> history,
      {String page = 'help/assistant'}) async {
    final recent = history.skip(history.length > helpHistoryLimit
        ? history.length - helpHistoryLimit
        : 0).toList();
    if (recent.isEmpty || recent.last.reply != null ||
        recent.any((m) => m.content.trim().isEmpty)) {
      throw ArgumentError('Invalid help history');
    }
    final l = messages;
    final lang = language;
    try {
      final data = await _call('help/ask', 'POST', {
        'messages': [for (final message in recent) message.toJson()],
        'language': lang,
        'platform': 'mobile',
        'page': limitHelpText(page.trim())
      }).timeout(const Duration(seconds: 30));
      final result = HelpAnswer.fromJson(data);
      final ids = frozenDocs(l).map((doc) => doc.id).toSet();
      if ((data['language'] ?? lang) == lang &&
          result.citations.isNotEmpty &&
          result.citations.every((c) => ids.contains(c.id) &&
              c.title.trim().isNotEmpty && c.category.trim().isNotEmpty)) {
        return result;
      }
    } on Exception {
      // Keep network and server errors out of the conversation.
    }
    return localHelp(l, recent.last.content);
  }

  Future<Json> health() => _call('health');
  Future<PulseCapabilities> capabilities() async =>
      PulseCapabilities.fromJson(await _call('capabilities'));
  Future<String> login(String email, String password,
      {bool setup = false, bool register = false, String? inviteCode}) async {
    final action = setup
        ? 'setup'
        : register
            ? 'register'
            : 'login';
    final j = await _call('auth/$action', 'POST', {
      'email': email,
      'password': password,
      if (setup || register) 'invite_code': (inviteCode ?? '').trim(),
    });
    accountLanguage = _preference(object(j['user'])) ?? _preference(j);
    token = str(j['token']);
    if (token.isEmpty) {
      throw DisplayFormatError(messages.missingToken);
    }
    return token;
  }

  Future<void> submitWaitlist({
    required String name,
    required String email,
    String? company,
    String? useCase,
    String? language,
  }) async {
    final result = await _call('v1/waitlist', 'POST', {
      'name': name.trim(),
      'email': email.trim(),
      if (company != null && company.trim().isNotEmpty) 'company': company.trim(),
      if (useCase != null && useCase.trim().isNotEmpty) 'use_case': useCase.trim(),
      if (language != null && language.trim().isNotEmpty) 'language': language.trim(),
      'source': 'pulse-mobile',
    });
    final request = object(object(result['data'])['request']);
    if (result['ok'] != true || request['status'] != 'pending') {
      throw DisplayError(messages.waitlistFailed);
    }
  }

  Future<Json> forgotPassword(String email) =>
      _call('auth/forgot-password', 'POST', {'email': email});
  Future<Json> resetPassword(String token, String password) => _call(
      'auth/reset-password', 'POST', {'token': token, 'password': password});
  String? _preference(Json data) =>
      normalizeLanguage(data['preferred_language']) ??
      normalizeLanguage(data['locale']);

  Future<Json> me() async {
    final result = await _call('auth/me');
    accountLanguage =
        _preference(object(result['user'])) ?? _preference(result);
    return result;
  }

  Future<void> saveLanguage(String value) async {
    final normalized = normalizeLanguage(value);
    if (normalized == null) return;
    language = normalized;
    await settings({'preferred_language': language, 'locale': language});
  }

  /// Pulse also ends the Core session of a Core access token.
  Future<void> logout() async {
    _switcher.endSession();
    final session = core;
    session?.onEnded = null;
    try {
      final request = _call('auth/logout', 'POST');
      // The browser can still end the Core session if Pulse is slow.
      await (session == null
          ? request
          : request.timeout(const Duration(seconds: 10)));
    } finally {
      _token = '';
      _core = null;
      session?.close();
    }
  }

  Future<List<ResearchRun>> runs() async =>
      rows((await _call('research/runs'))['runs'])
          .map(ResearchRun.fromJson)
          .toList();
  Future<ResearchRun> createRun(Json input) async => ResearchRun.fromJson(
      object((await _call('research/runs', 'POST', input))['run']));
  Future<Json> run(String id, {bool stress = false}) => _call(
      'research/runs/$id${stress ? "/stress-test" : ""}',
      stress ? 'POST' : 'GET');
  Future<List<Opportunity>> opportunities() async =>
      rows((await _call('opportunities'))['opportunities'])
          .map(Opportunity.fromJson)
          .toList();
  Future<Opportunity> _item(String path, String method, [Json? data]) async =>
      Opportunity.fromJson(object(
          (await _call('opportunities$path', method, data))['opportunity']));
  Future<Opportunity> opportunity(String id) => _item('/$id', 'GET');
  Future<Opportunity> createOpportunity(Json data) => _item('', 'POST', data);
  Future<Opportunity> updateOpportunity(String id, Json data) =>
      _item('/$id', 'PATCH', data);
  Future<Json> deleteOpportunity(String id) =>
      _call('opportunities/$id', 'DELETE');
  Future<Opportunity> stressTest(String id) =>
      _item('/$id/stress-test', 'POST');
  Future<VibeHandoffResult> sendToVibe(String id) async =>
      VibeHandoffResult.fromJson(
          await _call('opportunities/$id/send-to-vibe', 'POST'));
  Future<List<PlanningWorksheet>> worksheets() async =>
      rows((await _call('worksheets'))['worksheets'])
          .map(PlanningWorksheet.fromJson)
          .toList();
  Future<PlanningWorksheet> _sheet(String path, String method,
          [Json? data]) async =>
      PlanningWorksheet.fromJson(
          object((await _call('worksheets$path', method, data))['worksheet']));
  Future<PlanningWorksheet> worksheet(String id) => _sheet('/$id', 'GET');
  Future<PlanningWorksheet> createWorksheet(String id) =>
      _sheet('', 'POST', {'opportunity_id': id});
  Future<PlanningWorksheet> updateWorksheet(String id, Json decisions) =>
      _sheet('/$id', 'PATCH', decisions);
  Future<String> exportWorksheet(String id) =>
      _send('worksheets/$id/export', 'GET', null);
  Future<Json> walkthrough() => _call('setup/walkthrough');
  Future<LicenseStatus> license() async => LicenseStatus.fromJson(
      object((await _call('license/status'))['license']));
  Future<Json> settings([Json? changes]) async {
    final response =
        await _call('settings', changes == null ? 'GET' : 'PATCH', changes);
    final data = object(response['settings']);
    // Pulse can echo Accept-Language as locale without a saved preference.
    final preferred = normalizeLanguage(data['preferred_language']) ??
        normalizeLanguage(response['preferred_language']);
    final effective = normalizeLanguage(data['locale'] ?? response['locale']);
    accountLanguage = preferred ??
        accountLanguage ??
        (effective == language ? null : effective);
    return data;
  }

  Future<List<Json>> shares(String id, [Json? change]) async =>
      rows((await _call('projects/$id/shares', change == null ? 'GET' : 'POST',
          change))['shares']);

  /// Reads Core `theme_preference` through Pulse. Null when the route is absent.
  Future<({String preference, bool synced})?> readThemePreference() =>
      _themePreference();

  Future<({String preference, bool synced})?> saveThemePreference(
          String preference) =>
      _themePreference(preference);

  Future<({String preference, bool synced})?> _themePreference(
      [String? save]) async {
    try {
      final data = await _call('profile/theme', save == null ? 'GET' : 'PUT',
          save == null ? null : {'theme_preference': save});
      final value = data['theme_preference'];
      if (value != 'system' && value != 'light' && value != 'dark') {
        return null;
      }
      return (preference: value as String, synced: data['synced'] == true);
    } on PulseHttpError catch (error) {
      if (error.status == 404 || error.status == 405) return null;
      rethrow;
    }
  }
}
