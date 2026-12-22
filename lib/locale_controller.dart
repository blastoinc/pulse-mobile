import 'package:flutter/widgets.dart';
import 'language.dart';
import 'server.dart';

class LocaleController extends ChangeNotifier with WidgetsBindingObserver {
  final ServerStore store;
  PulseClient? _client;
  String? _account;
  String? _choice;
  LocaleController(this.store) : _choice = store.language {
    WidgetsBinding.instance.addObserver(this);
  }

  // An explicit system choice overrides an account default on this device.
  String? get preference => _choice ?? _account;
  Locale get locale => Locale(resolveLanguage(
      WidgetsBinding.instance.platformDispatcher.locales
          .map((l) => l.languageCode),
      preference: preference));

  void attach(PulseClient? client) {
    _client = client;
    _account = client?.accountLanguage;
    _update();
  }

  void _update() {
    _client?.language = locale.languageCode;
    notifyListeners();
  }

  Future<void> select(String choice) async {
    _choice = normalizeLanguage(choice) ?? 'system';
    _update();
    final client = _client;
    final language = locale.languageCode;
    await store.saveLanguage(_choice!);
    if (client != null && client == _client) {
      await client.saveLanguage(language);
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _update();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
