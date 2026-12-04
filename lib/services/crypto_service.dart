import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:pointycastle/export.dart';

class CryptoService {
  static const int currentVersion = 3;
  static const int defaultIterations = 600000;
  static const int argon2MemoryKiB = 65536; // 64 MiB
  static const int argon2Iterations = 3;
  static const int argon2Lanes = 4;

  /// Legacy v1 key derivation (SHA-256, unsalted) kept only for migrating old v1 vaults.
  static encrypt.Key deriveLegacyKey(String password) {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return encrypt.Key(Uint8List.fromList(digest.bytes));
  }

  /// Kept as alias for callers; prefers `deriveKeyV2` with salt for v2 vaults.
  static encrypt.Key deriveKey(String password) => deriveLegacyKey(password);

  /// Generates a cryptographically secure random 16-byte salt.
  static Uint8List generateSalt([int length = 16]) {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
  }

  /// Derives a 256-bit (32-byte) key using Argon2id (memory-hard) in a background isolate.
  static Future<encrypt.Key> deriveKeyArgon2id(
    String password,
    Uint8List salt, {
    int memoryKiB = argon2MemoryKiB,
    int iterations = argon2Iterations,
    int lanes = argon2Lanes,
  }) async {
    final passwordBytes = Uint8List.fromList(utf8.encode(password));
    final keyBytes = await Isolate.run(() {
      final argon2 = Argon2BytesGenerator()
        ..init(Argon2Parameters(
          Argon2Parameters.ARGON2_id,
          salt,
          desiredKeyLength: 32,
          iterations: iterations,
          memory: memoryKiB,
          lanes: lanes,
        ));
      return argon2.process(passwordBytes);
    });
    return encrypt.Key(keyBytes);
  }

  /// Derives a 256-bit (32-byte) key using PBKDF2-HMAC-SHA256 in a background isolate.
  static Future<encrypt.Key> deriveKeyPbkdf2(
    String password,
    Uint8List salt, {
    int iterations = defaultIterations,
  }) async {
    final keyBytes = await Isolate.run(() => _pbkdf2HmacSha256(
          utf8.encode(password),
          salt,
          iterations,
          32,
        ));
    return encrypt.Key(keyBytes);
  }

  /// Synchronous PBKDF2-HMAC-SHA256 (RFC 2898) producing `dkLen` bytes.
  static Uint8List _pbkdf2HmacSha256(
    List<int> passwordBytes,
    Uint8List salt,
    int iterations,
    int dkLen,
  ) {
    final hmac = Hmac(sha256, passwordBytes);
    const hashLen = 32;
    final numBlocks = (dkLen + hashLen - 1) ~/ hashLen;
    final derived = Uint8List(numBlocks * hashLen);

    for (int block = 1; block <= numBlocks; block++) {
      final blockInput = Uint8List(salt.length + 4)
        ..setAll(0, salt)
        ..[salt.length] = (block >> 24) & 0xff
        ..[salt.length + 1] = (block >> 16) & 0xff
        ..[salt.length + 2] = (block >> 8) & 0xff
        ..[salt.length + 3] = block & 0xff;

      var u = Uint8List.fromList(hmac.convert(blockInput).bytes);
      final t = Uint8List.fromList(u);

      for (int i = 1; i < iterations; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (int j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }

      derived.setAll((block - 1) * hashLen, t);
    }

    return Uint8List.fromList(derived.sublist(0, dkLen));
  }

  /// Encrypts plaintext JSON using AES-256-GCM (authenticated encryption) with a
  /// per-vault PBKDF2-HMAC-SHA256 salt and random 96-bit IV.
  static Future<String> encryptVaultV2(
    String plaintextJson,
    String masterPassword, {
    int iterations = defaultIterations,
  }) async {
    final salt = generateSalt(16);
    final key = await deriveKeyPbkdf2(masterPassword, salt, iterations: iterations);
    return encryptVaultV2WithKey(plaintextJson, key, salt, iterations: iterations);
  }

  /// Encrypts using an already-derived v2 key + salt (avoids re-running PBKDF2 on every item save).
  static String encryptVaultV2WithKey(
    String plaintextJson,
    encrypt.Key key,
    Uint8List salt, {
    int iterations = defaultIterations,
  }) {
    final iv = encrypt.IV.fromSecureRandom(12);
    final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
    final encrypted = encrypter.encrypt(plaintextJson, iv: iv);

    final envelope = <String, dynamic>{
      'v': 2,
      'kdf': 'pbkdf2-hmac-sha256',
      'iterations': iterations,
      'salt': base64Encode(salt),
      'iv': base64Encode(iv.bytes),
      'ct': encrypted.base64,
    };

    return jsonEncode(envelope);
  }

  /// Encrypts plaintext JSON using AES-256-GCM with Argon2id (Vault v3).
  static Future<String> encryptVaultV3(
    String plaintextJson,
    String masterPassword, {
    int memoryKiB = argon2MemoryKiB,
    int iterations = argon2Iterations,
    int lanes = argon2Lanes,
  }) async {
    final salt = generateSalt(16);
    final key = await deriveKeyArgon2id(
      masterPassword,
      salt,
      memoryKiB: memoryKiB,
      iterations: iterations,
      lanes: lanes,
    );
    return encryptVaultV3WithKey(
      plaintextJson,
      key,
      salt,
      memoryKiB: memoryKiB,
      iterations: iterations,
      lanes: lanes,
    );
  }

  /// Encrypts using an already-derived v3 Argon2id key + salt.
  static String encryptVaultV3WithKey(
    String plaintextJson,
    encrypt.Key key,
    Uint8List salt, {
    int memoryKiB = argon2MemoryKiB,
    int iterations = argon2Iterations,
    int lanes = argon2Lanes,
  }) {
    final iv = encrypt.IV.fromSecureRandom(12);
    final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
    final encrypted = encrypter.encrypt(plaintextJson, iv: iv);

    final envelope = <String, dynamic>{
      'v': 3,
      'kdf': 'argon2id',
      'memoryKiB': memoryKiB,
      'iterations': iterations,
      'lanes': lanes,
      'salt': base64Encode(salt),
      'iv': base64Encode(iv.bytes),
      'ct': encrypted.base64,
    };

    return jsonEncode(envelope);
  }

  /// Result of opening a vault: plaintext JSON, derived key, salt, and whether
  /// the file was legacy v1 and should be upgraded on next save.
  static Future<({String plaintext, encrypt.Key key, Uint8List salt, bool wasLegacy})>
      decryptVaultAuto(String fileContent, String masterPassword) async {
    final trimmed = fileContent.trim();

    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed) as Map<String, dynamic>;
        final version = decoded['v'];
        if (version == 3) {
          final memoryKiB = (decoded['memoryKiB'] as int?) ?? argon2MemoryKiB;
          final iterations = (decoded['iterations'] as int?) ?? argon2Iterations;
          final lanes = (decoded['lanes'] as int?) ?? argon2Lanes;
          final salt = Uint8List.fromList(base64Decode(decoded['salt'] as String));
          final ivBytes = Uint8List.fromList(base64Decode(decoded['iv'] as String));
          final ctBase64 = decoded['ct'] as String;

          final key = await deriveKeyArgon2id(
            masterPassword,
            salt,
            memoryKiB: memoryKiB,
            iterations: iterations,
            lanes: lanes,
          );
          final iv = encrypt.IV(ivBytes);
          final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
          final plaintext = encrypter.decrypt(encrypt.Encrypted.fromBase64(ctBase64), iv: iv);
          return (plaintext: plaintext, key: key, salt: salt, wasLegacy: false);
        }
        if (version == 2) {
          final iterations = decoded['iterations'] as int;
          final salt = Uint8List.fromList(base64Decode(decoded['salt'] as String));
          final ivBytes = Uint8List.fromList(base64Decode(decoded['iv'] as String));
          final ctBase64 = decoded['ct'] as String;

          final key = await deriveKeyPbkdf2(masterPassword, salt, iterations: iterations);
          final iv = encrypt.IV(ivBytes);
          final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
          final plaintext = encrypter.decrypt(encrypt.Encrypted.fromBase64(ctBase64), iv: iv);
          final newSalt = generateSalt(16);
          final upgradedKey = await deriveKeyArgon2id(masterPassword, newSalt);
          return (plaintext: plaintext, key: upgradedKey, salt: newSalt, wasLegacy: true);
        }
      } catch (_) {
        throw Exception('Failed to decrypt vault. Incorrect master password or corrupted file.');
      }
    }

    // Legacy v1 fallback (AES-256-CBC + unsalted SHA-256)
    final legacyKey = deriveLegacyKey(masterPassword);
    final plaintext = decryptVault(trimmed, legacyKey);
    final newSalt = generateSalt(16);
    final upgradedKey = await deriveKeyArgon2id(masterPassword, newSalt);
    return (plaintext: plaintext, key: upgradedKey, salt: newSalt, wasLegacy: true);
  }

  /// Legacy v1 encryptor (kept for backward-compatibility tests).
  static String encryptVault(String plaintextJson, encrypt.Key key) {
    final iv = encrypt.IV.fromSecureRandom(16);
    final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.cbc));

    final encrypted = encrypter.encrypt(plaintextJson, iv: iv);

    final combinedBytes = Uint8List(iv.bytes.length + encrypted.bytes.length);
    combinedBytes.setAll(0, iv.bytes);
    combinedBytes.setAll(iv.bytes.length, encrypted.bytes);

    return base64Encode(combinedBytes);
  }

  /// Legacy v1 decryptor (AES-256-CBC).
  static String decryptVault(String base64Ciphertext, encrypt.Key key) {
    try {
      final combinedBytes = base64Decode(base64Ciphertext);

      if (combinedBytes.length <= 16) {
        throw Exception('Invalid file format.');
      }
      final ivBytes = combinedBytes.sublist(0, 16);
      final iv = encrypt.IV(ivBytes);

      final encryptedBytes = combinedBytes.sublist(16);
      final encrypted = encrypt.Encrypted(encryptedBytes);

      final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.cbc));

      final plaintext = encrypter.decrypt(encrypted, iv: iv);
      return plaintext;
    } catch (e) {
      throw Exception('Failed to decrypt vault. Incorrect master password or corrupted file.');
    }
  }
}
