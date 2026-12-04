import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:encry_password_manager/main.dart';
import 'package:encry_password_manager/models/vault.dart';
import 'package:encry_password_manager/models/vault_item.dart';
import 'package:encry_password_manager/providers/vault_provider.dart';
import 'package:encry_password_manager/services/crypto_service.dart';
import 'package:encry_password_manager/services/password_generator_service.dart';
import 'package:encry_password_manager/services/secure_assets.dart';
import 'package:encry_password_manager/services/secure_memory.dart';
import 'package:encry_password_manager/widgets/error_screen.dart';

void main() {
  testWidgets('EncryApp builds cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: EncryApp()));
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('EncryErrorScreen renders friendly crash UI', (WidgetTester tester) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: EncryErrorScreen(
          onRetry: () => retried = true,
        ),
      ),
    );

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);

    await tester.tap(find.text('Try Again'));
    expect(retried, isTrue);
  });

  test('friendlyErrorMessage hides raw exception details', () {
    final msg = friendlyErrorMessage(
      Exception('Failed to decrypt vault. Incorrect master password or corrupted file.'),
    );
    expect(msg, 'Incorrect master password or corrupted vault file.');
    expect(msg.contains('Exception:'), isFalse);
  });

  test('Favorites and A-Z / Z-A sorting work via filteredVaultItemsProvider', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final items = [
      VaultItem(serviceName: 'Zoho', domain: 'zoho.com', username: 'a', password: 'pw1', isFavorite: false),
      VaultItem(serviceName: 'Apple', domain: 'apple.com', username: 'b', password: 'pw2', isFavorite: true),
      VaultItem(serviceName: 'Microsoft', domain: 'microsoft.com', username: 'c', password: 'pw3', isFavorite: false),
    ];

    container.read(vaultProvider.notifier).state = VaultState(
      vault: Vault(name: 'Test', items: items),
    );

    // Default A-Z
    var filtered = container.read(filteredVaultItemsProvider);
    expect(filtered.map((e) => e.serviceName).toList(), ['Apple', 'Microsoft', 'Zoho']);

    // Z-A
    container.read(vaultSortOrderProvider.notifier).state = VaultSortOrder.zToA;
    filtered = container.read(filteredVaultItemsProvider);
    expect(filtered.map((e) => e.serviceName).toList(), ['Zoho', 'Microsoft', 'Apple']);

    // Favorites only
    container.read(vaultFavoritesOnlyProvider.notifier).state = true;
    filtered = container.read(filteredVaultItemsProvider);
    expect(filtered.map((e) => e.serviceName).toList(), ['Apple']);
  });

  test('PasswordGeneratorService generates unique, strong passwords with all character classes', () {
    final generated = <String>{};
    for (int i = 0; i < 20; i++) {
      final pw = PasswordGeneratorService.generate(length: 24);
      expect(pw.length, 24);
      expect(RegExp(r'[A-Z]').hasMatch(pw), isTrue);
      expect(RegExp(r'[a-z]').hasMatch(pw), isTrue);
      expect(RegExp(r'[0-9]').hasMatch(pw), isTrue);
      expect(RegExp(r'[^A-Za-z0-9]').hasMatch(pw), isTrue);
      generated.add(pw);
    }
    expect(generated.length, 20);
    expect(PasswordGeneratorService.calculateEntropyBits(length: 24), greaterThan(140));
  });

  test('CryptoService v2 PBKDF2 + AES-GCM round-trip, tamper detection, and v1 migration', () async {
    const password = 'Master!Password#2026';
    const payload = '{"name":"SecTest","items":[]}';

    // Use 1000 iterations in unit test for speed while testing exact v2 code path
    final encrypted = await CryptoService.encryptVaultV2(payload, password, iterations: 1000);
    final decoded = jsonDecode(encrypted) as Map<String, dynamic>;
    expect(decoded['v'], 2);
    expect(decoded['kdf'], 'pbkdf2-hmac-sha256');

    final decrypted = await CryptoService.decryptVaultAuto(encrypted, password);
    expect(decrypted.plaintext, payload);
    expect(decrypted.wasLegacy, isTrue);

    // Wrong password must fail
    await expectLater(
      CryptoService.decryptVaultAuto(encrypted, 'WrongPassword'),
      throwsException,
    );

    // Tampered ciphertext must fail GCM authentication
    final tamperedMap = Map<String, dynamic>.from(decoded);
    final ct = tamperedMap['ct'] as String;
    tamperedMap['ct'] = (ct.startsWith('A') ? 'B' : 'A') + ct.substring(1);
    await expectLater(
      CryptoService.decryptVaultAuto(jsonEncode(tamperedMap), password),
      throwsException,
    );

    // Legacy v1 vault still decrypts and flags wasLegacy = true for upgrade
    final v1Encrypted = CryptoService.encryptVault(payload, CryptoService.deriveLegacyKey(password));
    final v1Decrypted = await CryptoService.decryptVaultAuto(v1Encrypted, password);
    expect(v1Decrypted.plaintext, payload);
    expect(v1Decrypted.wasLegacy, isTrue);
  });

  test('30-day Trash backup filters deleted items from active vault and exposes them in trashItemsProvider', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final activeItem = VaultItem(serviceName: 'Active', domain: 'a.com', username: 'u', password: 'p1');
    final deletedItem = VaultItem(
      serviceName: 'Deleted',
      domain: 'd.com',
      username: 'u2',
      password: 'p2',
      deletedAt: DateTime.now().subtract(const Duration(days: 5)),
    );

    container.read(vaultProvider.notifier).state = VaultState(
      vault: Vault(name: 'Test', items: [activeItem, deletedItem]),
    );

    expect(container.read(filteredVaultItemsProvider).map((e) => e.serviceName).toList(), ['Active']);
    final trash = container.read(trashItemsProvider);
    expect(trash.map((e) => e.serviceName).toList(), ['Deleted']);
    expect(trash.first.daysUntilPermanentDelete, 25);
  });

  test('SecureAssets decrypts embedded logo and alarm bytes cleanly', () {
    expect(SecureAssets.logoBytes.length, greaterThan(1000));
    expect(SecureAssets.alarmBytes.length, greaterThan(1000));
  });

  test('CryptoService v3 Argon2id + AES-GCM round-trip, tamper detection, and v2 migration', () async {
    const sampleJson = '{"name":"ArgonVault","items":[]}';
    const password = 'MyArgon2idPassword!';

    final v3Payload = await CryptoService.encryptVaultV3(
      sampleJson,
      password,
      memoryKiB: 4096,
      iterations: 2,
      lanes: 2,
    );
    final decoded = jsonDecode(v3Payload) as Map<String, dynamic>;
    expect(decoded['v'], 3);
    expect(decoded['kdf'], 'argon2id');

    final opened = await CryptoService.decryptVaultAuto(v3Payload, password);
    expect(opened.plaintext, sampleJson);
    expect(opened.wasLegacy, false);

    // Wrong password must throw
    expect(
      () => CryptoService.decryptVaultAuto(v3Payload, 'WrongPassword'),
      throwsException,
    );

    // Tampered ciphertext must fail GCM authentication
    decoded['ct'] = 'AAAA${decoded['ct']}';
    expect(
      () => CryptoService.decryptVaultAuto(jsonEncode(decoded), password),
      throwsException,
    );

    // v2 PBKDF2 payload should decrypt and flag wasLegacy=true for auto-upgrade to v3
    final v2Payload = await CryptoService.encryptVaultV2(sampleJson, password, iterations: 1000);
    final migrated = await CryptoService.decryptVaultAuto(v2Payload, password);
    expect(migrated.plaintext, sampleJson);
    expect(migrated.wasLegacy, true);
  });

  test('SecureMemoryBuffer and WindowsDpapi protect and wipe secrets cleanly', () {
    final secret = Uint8List.fromList(utf8.encode('super-secret-32-byte-master-key!'));
    final buf = SecureMemoryBuffer.fromBytes(secret);
    expect(buf.toBytes(), secret);
    buf.dispose();
    expect(buf.isDisposed, true);
    expect(buf.toBytes(), isEmpty);

    const token = 'AbCdEfGh12345678IjKlMnOp';
    final protectedToken = WindowsDpapi.protectString(token);
    if (Platform.isWindows) {
      expect(protectedToken.startsWith('dpapi:'), true);
      expect(protectedToken.contains(token), false);
    } else {
      expect(protectedToken, token);
    }
    expect(WindowsDpapi.unprotectString(protectedToken), token);
  });
}
