import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_mobile/blasto_accounts.dart';

BlastoAccount sample(String id, {String expires = '2026-12-26T12:00:00.000Z'}) =>
    BlastoAccount(
      id: id,
      blastoUrl: 'https://blasto.customer.example',
      email: '$id@example.org',
      displayName: id,
      accessToken: 'access-$id',
      refreshToken: 'refresh-$id',
      idToken: 'id-$id',
      expiresAt: expires,
      addedAt: '2026-12-26T11:00:00.000Z',
    );

void main() {
  test('blasto_accounts_v1 keeps the shared schema fields', () {
    final book = BlastoAccountBook(
      activeAccountId: 'a',
      accounts: [sample('a')],
    );
    final json = jsonDecode(book.encode()) as Map<String, dynamic>;
    expect(json.keys, ['activeAccountId', 'accounts']);
    expect((json['accounts'] as List).single.keys, [
      'id',
      'blastoUrl',
      'email',
      'displayName',
      'accessToken',
      'refreshToken',
      'idToken',
      'expiresAt',
      'addedAt',
    ]);
    expect(BlastoAccountBook.parse(book.encode()).active?.id, 'a');
  });

  test('merge keeps both apps accounts and the later expiry', () {
    final local = BlastoAccountBook(
      activeAccountId: 'a',
      accounts: [sample('a', expires: '2026-12-26T10:00:00.000Z')],
    );
    final incoming = BlastoAccountBook(
      activeAccountId: 'b',
      accounts: [
        sample('a', expires: '2026-12-26T13:00:00.000Z'),
        sample('b'),
      ],
    );
    final merged = BlastoAccountBook.merge(local, incoming);
    expect(merged.accounts.map((account) => account.id), ['a', 'b']);
    expect(merged.accounts.first.expiresAt, '2026-12-26T13:00:00.000Z');
    expect(merged.activeAccountId, 'a');
  });

  test('removing the active account switches to the next remaining account', () {
    final book = BlastoAccountBook(
      activeAccountId: 'a',
      accounts: [sample('a'), sample('b')],
    ).remove('a');
    expect(book.activeAccountId, 'b');
    expect(book.accounts.single.id, 'b');
  });

  test('native stores declare the shared key and peer packages', () {
    final ios = File('ios/Runner/BlastoAccounts.swift').readAsStringSync();
    expect(ios, contains('4A65AJT797.dev.blasto.shared'));
    expect(ios, contains('dev.blasto.shared.accounts'));
    expect(ios, contains('blasto_accounts_v1'));
    final android =
        File('android/app/src/main/kotlin/dev/blasto/pulse_mobile/BlastoAccountsStore.kt')
            .readAsStringSync();
    expect(android, contains('blasto_accounts_v1'));
    expect(android, contains('dev.blasto.vibe_app'));
    expect(android, contains('dev.blasto.bots_app'));
    expect(android, contains('dev.blasto.command.center'));
  });
}
