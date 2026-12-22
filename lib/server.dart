import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'domain.dart';

class ServerStore {
  final SharedPreferences prefs;
  const ServerStore(this.prefs);
  String get url => prefs.getString('url') ?? 'https://pulse.blasto.dev';
  String get theme => prefs.getString('theme') ?? 'system';
  Future<bool> saveTheme(String name) => prefs.setString('theme', name);
  Future<bool> saveUrl(String value) => prefs.setString('url', value);
}

class PulseClient {
  final String baseUrl;
  final http.Client _http;
  String token;
  String apiVersion = '';
  PulseClient(String url, {http.Client? client, this.token = ''})
      : baseUrl = url.trim().replaceFirst(RegExp(r'/+$'), ''),
        _http = client ?? http.Client() {
    final uri = Uri.parse(baseUrl);
    if (!['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('Enter a server URL including https://');
    }
  }
  void close() => _http.close();
  Future<String> _send(String path, String method, Json? data) async {
    final req = http.Request(method, Uri.parse('$baseUrl/api/$path'))
      ..followRedirects = false;
    if (token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    if (data != null) {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(data));
    }
    final res = await _http
        .send(req)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 90));
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String message = 'Server returned HTTP ${res.statusCode}';
      try {
        message = str(object(jsonDecode(body))['error'], message);
      } on FormatException {/* Non-JSON proxy error. */}
      throw Exception(message);
    }
    return body;
  }

  Future<Json> _call(String path, [String method = 'GET', Json? data]) async {
    final j = object(jsonDecode(await _send(path, method, data)));
    apiVersion = j['api_version'].toString();
    if (apiVersion != '1') {
      throw const FormatException('Expected Blasto Pulse API v1');
    }
    return j;
  }

  Future<Json> health() => _call('health');
  Future<PulseCapabilities> capabilities() async =>
      PulseCapabilities.fromJson(await _call('capabilities'));
  Future<String> login(String email, String password,
      {bool setup = false, bool register = false}) async {
    final action = setup
        ? 'setup'
        : register
            ? 'register'
            : 'login';
    final j = await _call(
        'auth/$action', 'POST', {'email': email, 'password': password});
    token = str(j['token']);
    if (token.isEmpty) {
      throw const FormatException('Missing session token');
    }
    return token;
  }

  Future<Json> forgotPassword(String email) =>
      _call('auth/forgot-password', 'POST', {'email': email});
  Future<Json> resetPassword(String token, String password) => _call(
      'auth/reset-password', 'POST', {'token': token, 'password': password});
  Future<Json> me() => _call('auth/me');
  Future<void> logout() async {
    try {
      await _call('auth/logout', 'POST');
    } finally {
      token = '';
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
  Future<Json> settings([Json? changes]) async => object((await _call(
      'settings', changes == null ? 'GET' : 'PATCH', changes))['settings']);
  Future<List<Json>> shares(String id, [Json? change]) async =>
      rows((await _call('projects/$id/shares', change == null ? 'GET' : 'POST',
          change))['shares']);
}
