import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'core_sso.dart';
import 'domain.dart';
import 'server.dart';

const blastoAccountsKey = 'blasto_accounts_v1';
const blastoAccountsChannel = 'dev.blasto.pulse_mobile/accounts';
const blastoSharedKeychainGroup = '4A65AJT797.dev.blasto.shared';
const blastoSharedKeychainService = 'dev.blasto.shared.accounts';
const blastoSharedPermission = 'dev.blasto.permission.SHARED_ACCOUNTS';

const blastoAndroidPackages = [
  'dev.blasto.pulse_mobile',
  'dev.blasto.vibe_app',
  'dev.blasto.bots_app',
  'dev.blasto.command.center',
];

String accountId(String blastoUrl, String identity) =>
    '$blastoUrl|${identity.trim()}';

String _iso(DateTime value) {
  final utc = value.toUtc();
  String pad(int n, [int width = 2]) => n.toString().padLeft(width, '0');
  return '${utc.year}-${pad(utc.month)}-${pad(utc.day)}T'
      '${pad(utc.hour)}:${pad(utc.minute)}:${pad(utc.second)}.'
      '${pad(utc.millisecond, 3)}Z';
}

/// Builds the shared account record for a signed-in Pulse session.
BlastoAccount accountFromClient(
  PulseClient api,
  String blastoUrl, {
  String email = '',
  String? addedAt,
}) {
  final core = api.core;
  final claims = core == null ? const <String, dynamic>{} : idTokenClaims(core.idToken);
  final mail = claims['email'] is String && (claims['email'] as String).isNotEmpty
      ? claims['email'] as String
      : email;
  final name = claims['name'] is String && (claims['name'] as String).isNotEmpty
      ? claims['name'] as String
      : mail;
  final identity = core?.subject ?? mail;
  return BlastoAccount(
    id: accountId(blastoUrl, identity.isEmpty ? api.baseUrl : identity),
    blastoUrl: blastoUrl,
    email: mail,
    displayName: name,
    accessToken: core?.accessToken ?? api.token,
    refreshToken: core?.refreshToken ?? '',
    idToken: core?.idToken ?? '',
    expiresAt: _iso(core?.expires ?? DateTime.now().toUtc()),
    addedAt: addedAt ?? _iso(DateTime.now()),
  );
}

/// One signed-in Blasto account shared by the four mobile apps.
class BlastoAccount {
  const BlastoAccount({
    required this.id,
    required this.blastoUrl,
    required this.email,
    required this.displayName,
    required this.accessToken,
    required this.refreshToken,
    required this.idToken,
    required this.expiresAt,
    required this.addedAt,
  });

  final String id, blastoUrl, email, displayName;
  final String accessToken, refreshToken, idToken, expiresAt, addedAt;

  bool get usesCore => idToken.isNotEmpty;

  String get label =>
      displayName.trim().isNotEmpty ? displayName.trim() : email.trim();

  Json toJson() => {
        'id': id,
        'blastoUrl': blastoUrl,
        'email': email,
        'displayName': displayName,
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'idToken': idToken,
        'expiresAt': expiresAt,
        'addedAt': addedAt,
      };

  static BlastoAccount? fromJson(Object? value) {
    if (value is! Map) return null;
    String text(String key) => value[key] is String ? value[key] as String : '';
    final id = text('id').trim();
    final url = text('blastoUrl').trim();
    if (id.isEmpty || url.isEmpty) return null;
    return BlastoAccount(
      id: id,
      blastoUrl: url,
      email: text('email'),
      displayName: text('displayName'),
      accessToken: text('accessToken'),
      refreshToken: text('refreshToken'),
      idToken: text('idToken'),
      expiresAt: text('expiresAt'),
      addedAt: text('addedAt'),
    );
  }

  BlastoAccount copyWith({
    String? email,
    String? displayName,
    String? accessToken,
    String? refreshToken,
    String? idToken,
    String? expiresAt,
  }) =>
      BlastoAccount(
        id: id,
        blastoUrl: blastoUrl,
        email: email ?? this.email,
        displayName: displayName ?? this.displayName,
        accessToken: accessToken ?? this.accessToken,
        refreshToken: refreshToken ?? this.refreshToken,
        idToken: idToken ?? this.idToken,
        expiresAt: expiresAt ?? this.expiresAt,
        addedAt: addedAt,
      );
}

/// Shared `blasto_accounts_v1` document.
class BlastoAccountBook {
  const BlastoAccountBook({this.activeAccountId = '', this.accounts = const []});

  final String activeAccountId;
  final List<BlastoAccount> accounts;

  BlastoAccount? get active {
    for (final account in accounts) {
      if (account.id == activeAccountId) return account;
    }
    return accounts.isEmpty ? null : accounts.first;
  }

  Json toJson() => {
        'activeAccountId': active?.id ?? '',
        'accounts': [for (final account in accounts) account.toJson()],
      };

  String encode() => jsonEncode(toJson());

  static BlastoAccountBook parse(Object? raw) {
    Object? data = raw;
    if (raw is String) {
      if (raw.trim().isEmpty) return const BlastoAccountBook();
      try {
        data = jsonDecode(raw);
      } on FormatException {
        return const BlastoAccountBook();
      }
    }
    if (data is! Map) return const BlastoAccountBook();
    final accounts = <BlastoAccount>[];
    final seen = <String>{};
    for (final row in data['accounts'] is List ? data['accounts'] as List : []) {
      final account = BlastoAccount.fromJson(row);
      if (account == null || !seen.add(account.id)) continue;
      accounts.add(account);
    }
    final active = data['activeAccountId'] is String
        ? data['activeAccountId'] as String
        : '';
    return BlastoAccountBook(activeAccountId: active, accounts: accounts);
  }

  BlastoAccountBook upsert(BlastoAccount account, {bool activate = true}) {
    final next = [
      for (final current in accounts)
        if (current.id != account.id) current,
      account,
    ];
    return BlastoAccountBook(
      activeAccountId: activate ? account.id : activeAccountId,
      accounts: next,
    );
  }

  BlastoAccountBook remove(String id) {
    final next = [
      for (final account in accounts)
        if (account.id != id) account
    ];
    final active = activeAccountId == id
        ? (next.isEmpty ? '' : next.first.id)
        : activeAccountId;
    return BlastoAccountBook(activeAccountId: active, accounts: next);
  }

  BlastoAccountBook activate(String id) => BlastoAccountBook(
        activeAccountId: id,
        accounts: accounts,
      );

  /// Unions accounts by id and keeps the later expiry for duplicates.
  static BlastoAccountBook merge(
    BlastoAccountBook local,
    BlastoAccountBook incoming,
  ) {
    final byId = <String, BlastoAccount>{
      for (final account in local.accounts) account.id: account,
    };
    for (final account in incoming.accounts) {
      final current = byId[account.id];
      if (current == null || account.expiresAt.compareTo(current.expiresAt) >= 0) {
        byId[account.id] = account;
      }
    }
    final accounts = byId.values.toList();
    final active = local.activeAccountId.isNotEmpty &&
            byId.containsKey(local.activeAccountId)
        ? local.activeAccountId
        : incoming.activeAccountId;
    return BlastoAccountBook(activeAccountId: active, accounts: accounts);
  }
}

abstract class BlastoAccountStore {
  Future<BlastoAccountBook> load();
  Future<void> save(BlastoAccountBook book);
}

/// In-memory store for tests and hosts without the native bridge.
class MemoryBlastoAccountStore implements BlastoAccountStore {
  MemoryBlastoAccountStore([BlastoAccountBook? initial])
      : book = initial ?? const BlastoAccountBook();
  BlastoAccountBook book;

  @override
  Future<BlastoAccountBook> load() async => book;

  @override
  Future<void> save(BlastoAccountBook next) async => book = next;
}

/// Reads and writes the shared native store, then falls back to memory.
class ChannelBlastoAccountStore implements BlastoAccountStore {
  ChannelBlastoAccountStore({MethodChannel? channel, BlastoAccountStore? fallback})
      : channel = channel ?? const MethodChannel(blastoAccountsChannel),
        fallback = fallback ?? MemoryBlastoAccountStore();

  final MethodChannel channel;
  final BlastoAccountStore fallback;

  @override
  Future<BlastoAccountBook> load() async {
    try {
      final raw = await channel
          .invokeMethod<String>('load')
          .timeout(const Duration(seconds: 2));
      return BlastoAccountBook.parse(raw);
    } on MissingPluginException {
      return fallback.load();
    } on PlatformException {
      return fallback.load();
    } on Exception {
      return fallback.load();
    }
  }

  @override
  Future<void> save(BlastoAccountBook book) async {
    await fallback.save(book);
    try {
      await channel
          .invokeMethod<void>('save', book.encode())
          .timeout(const Duration(seconds: 2));
    } on MissingPluginException {
      // Tests and desktop hosts keep the in-memory copy.
    } on PlatformException {
      // A locked device still has the in-memory session.
    } on Exception {
      // Keep the in-memory session if the native store is unavailable.
    }
  }
}
