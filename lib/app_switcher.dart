import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'domain.dart';

const _names = {
  'command-center': 'Command Center',
  'core': 'Blasto Core',
  'vibe': 'Blasto Vibe',
  'pulse': 'Blasto Pulse',
  'bots': 'Blasto Bots',
  'admin': 'Blasto Admin',
};

final _origin = RegExp(
    r'^(?:https://(?:[A-Za-z0-9.-]+|\[[0-9A-Fa-f:.]+\])|http://(?:localhost|127\.0\.0\.1))(?::[0-9]{1,5})?/?$');
final _placeholder = RegExp(
    r'(^|\.)(example\.(com|org|net)|invalid|example|placeholder|changeme|undefined|null)(\.|$)');

Uri? switcherOrigin(String raw,
    {bool localMode = const bool.fromEnvironment('BLASTO_LOCAL_MODE')}) {
  if (!_origin.hasMatch(raw)) {
    return null;
  }
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      (!localMode && uri.scheme != 'https') ||
      uri.port < 1 ||
      uri.port > 65535 ||
      _placeholder.hasMatch(uri.host)) {
    return null;
  }
  if (!uri.host.contains(':')) {
    final labels = uri.host.split('.');
    if (uri.host.length > 253 ||
        labels.any((label) =>
            label.isEmpty ||
            label.length > 63 ||
            label.startsWith('-') ||
            label.endsWith('-'))) {
      return null;
    }
    if (RegExp(r'^\d+$').hasMatch(labels.last) &&
        (labels.length != 4 ||
            labels.any((s) =>
                int.tryParse(s) == null ||
                int.parse(s) > 255 ||
                (s.length > 1 && s.startsWith('0'))))) {
      return null;
    }
  }
  return uri;
}

class EntitledApp {
  final String id;
  final Uri webUrl;
  final Uri? native;
  final bool ssoHandoff;
  String get name => _names[id]!;
  bool get current => id == 'pulse';

  const EntitledApp._(this.id, this.webUrl, this.native, this.ssoHandoff);

  static EntitledApp? parse(Json row) {
    final id = str(row['id']);
    final scheme = id == 'core' || id == 'admin' ? null : 'blasto-$id://';
    final url = switcherOrigin(str(row['web_url']));
    final handoff = row['sso_handoff'];
    if (row.length != 6 ||
        !_names.containsKey(id) ||
        row['name'] != _names[id] ||
        row['icon_key'] != id ||
        !row.containsKey('uri_scheme') ||
        row['uri_scheme'] != scheme ||
        handoff is! bool ||
        url == null) {
      return null;
    }
    return EntitledApp._(
        id, url, scheme == null ? null : Uri.parse('${scheme}open'), handoff);
  }
}

class SwitcherPayload {
  final int revision;
  final List<EntitledApp> apps;
  const SwitcherPayload._(this.revision, this.apps);

  factory SwitcherPayload.parse(Json json) {
    final data = object(json['switcher']);
    final revision = data['revision'];
    final items = data['entitled_apps'];
    if (json['api_version'] != '1' ||
        data.length != 3 ||
        data['current_app'] != 'pulse' ||
        revision is! int ||
        revision < 0 ||
        items is! List ||
        items.length > 6) {
      throw const FormatException();
    }
    final seen = <String>{};
    final apps = rows(items)
        .map(EntitledApp.parse)
        .whereType<EntitledApp>()
        .where((app) => seen.add(app.id));
    return SwitcherPayload._(revision, List.unmodifiable(apps));
  }
}

class PulseHttpError extends DisplayError {
  final int status;
  const PulseHttpError(this.status, super.message);
}

typedef AppLaunch = Future<bool> Function(Uri uri, LaunchMode mode);

Future<bool> _launch(Uri uri, LaunchMode mode) => launchUrl(uri, mode: mode);

/// Owned by one authenticated PulseClient. Never persisted or shared.
class AppSwitcher extends ChangeNotifier {
  AppSwitcher(this._fetch);
  final Future<Json> Function() _fetch;
  SwitcherPayload? _payload;
  DateTime? _lastAttempt;
  int _generation = 0;
  int _minimumRevision = -1;
  bool _ended = false;
  bool _suspended = false;
  Uri? _renewal;
  bool get suspended => _suspended;
  Uri? get renewal => _renewal;
  List<EntitledApp> get apps => _payload?.apps ?? const [];

  void endSession() {
    if (_ended) {
      return;
    }
    _ended = true;
    _generation++;
    _payload = null;
    _renewal = null;
    notifyListeners();
  }

  void suspend(Uri? renewal) {
    if (_ended) {
      return;
    }
    _generation++;
    _payload = null;
    _suspended = true;
    _renewal = renewal;
    notifyListeners();
  }

  void observeRevision(Object? value) {
    if (value is int && value > _minimumRevision && !_ended && !_suspended) {
      _minimumRevision = value;
      _payload = null;
      notifyListeners();
      unawaited(refresh());
    }
  }

  Future<void> refresh({bool resumed = false}) async {
    final now = DateTime.now();
    if (_ended ||
        _suspended ||
        (resumed &&
            _lastAttempt != null &&
            now.difference(_lastAttempt!) < const Duration(minutes: 1))) {
      return;
    }
    _lastAttempt = now;
    final request = ++_generation;
    SwitcherPayload? result;
    try {
      result = SwitcherPayload.parse(await _fetch());
    } on PulseHttpError catch (error) {
      if (error.status >= 500) {
        return;
      }
      if (error.status == 402) {
        if (!_suspended) {
          suspend(null);
        }
        return;
      }
    } on FormatException {
      // Malformed grants cannot authorize navigation.
    } on Exception {
      // Keep the last grants for this session on transport failures.
      return;
    }
    if (request != _generation) {
      return;
    }
    if (result != null) {
      if (result.revision < _minimumRevision) {
        return;
      }
      _minimumRevision = result.revision;
    }
    _payload = result;
    notifyListeners();
  }

  Future<bool> open(EntitledApp app,
      {Future<bool> Function(Uri) probe = canLaunchUrl,
      AppLaunch launch = _launch}) async {
    bool allowed() => apps.length > 1 && apps.contains(app) && !app.current;
    if (!allowed()) {
      return false;
    }
    final native = app.native;
    if (native != null) {
      try {
        if (await probe(native) &&
            allowed() &&
            await launch(native, LaunchMode.externalApplication)) {
          return true;
        }
      } on Exception {
        // A missing handler or platform failure can still use web SSO.
      }
    }
    try {
      return allowed() && await launch(app.webUrl, LaunchMode.inAppBrowserView);
    } on Exception {
      return false;
    }
  }
}
