import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

class PasswordGeneratorService {
  static const String _uppercase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const String _lowercase = 'abcdefghijklmnopqrstuvwxyz';
  static const String _numbers = '0123456789';
  static const String _symbols = '!@#\$%^&*()-_=+[]{}|;:,.<>?/~';
  static const String _ambiguousChars = '0O1lI|`\'"';

  static int _generationCounter = 0;

  /// Generates a cryptographically strong, unbiased password using OS CSPRNG
  /// whitened with HMAC-SHA512 and rejection sampling (zero modulo bias).
  static String generate({
    required int length,
    bool useUppercase = true,
    bool useLowercase = true,
    bool useNumbers = true,
    bool useSymbols = true,
    bool excludeAmbiguous = false,
  }) {
    String filterPool(String pool) {
      if (!excludeAmbiguous) return pool;
      return pool.split('').where((c) => !_ambiguousChars.contains(c)).join();
    }

    final pools = <String>[
      if (useUppercase) filterPool(_uppercase),
      if (useLowercase) filterPool(_lowercase),
      if (useNumbers) filterPool(_numbers),
      if (useSymbols) filterPool(_symbols),
    ].where((p) => p.isNotEmpty).toList();

    if (pools.isEmpty) {
      pools.add(filterPool(_lowercase));
    }

    final combinedPool = pools.join();
    final safeLength = length.clamp(8, 128);
    final rng = _WhitenedCsprng();

    final chars = <String>[];

    // Guarantee at least one character from each enabled character class.
    for (final pool in pools) {
      if (chars.length < safeLength) {
        chars.add(pool[rng.nextUnbiasedInt(pool.length)]);
      }
    }

    // Fill remaining positions with unbiased draws, avoiding consecutive duplicates.
    while (chars.length < safeLength) {
      var candidate = combinedPool[rng.nextUnbiasedInt(combinedPool.length)];
      if (combinedPool.length > 1 && chars.isNotEmpty && candidate == chars.last) {
        candidate = combinedPool[rng.nextUnbiasedInt(combinedPool.length)];
      }
      chars.add(candidate);
    }

    // Cryptographic Fisher-Yates shuffle.
    for (int i = chars.length - 1; i > 0; i--) {
      final j = rng.nextUnbiasedInt(i + 1);
      final tmp = chars[i];
      chars[i] = chars[j];
      chars[j] = tmp;
    }

    return chars.join();
  }

  /// Calculates theoretical entropy in bits: length * log2(poolSize).
  static double calculateEntropyBits({
    required int length,
    bool useUppercase = true,
    bool useLowercase = true,
    bool useNumbers = true,
    bool useSymbols = true,
    bool excludeAmbiguous = false,
  }) {
    int poolSize = 0;
    int countPool(String pool) => excludeAmbiguous
        ? pool.split('').where((c) => !_ambiguousChars.contains(c)).length
        : pool.length;

    if (useUppercase) poolSize += countPool(_uppercase);
    if (useLowercase) poolSize += countPool(_lowercase);
    if (useNumbers) poolSize += countPool(_numbers);
    if (useSymbols) poolSize += countPool(_symbols);
    if (poolSize == 0) poolSize = countPool(_lowercase);

    return length * (log(poolSize) / ln2);
  }
}

/// CSPRNG stream combining `Random.secure()` with HMAC-SHA512 whitening
/// and rejection sampling for uniform unbiased integers.
class _WhitenedCsprng {
  final Random _osRandom = Random.secure();
  late Uint8List _key;
  int _blockCounter = 0;
  Uint8List _buffer = Uint8List(0);
  int _offset = 0;

  _WhitenedCsprng() {
    final seedBytes = List<int>.generate(64, (_) => _osRandom.nextInt(256));
    final microBytes = utf8.encode(
      '${DateTime.now().microsecondsSinceEpoch}:${++PasswordGeneratorService._generationCounter}',
    );
    final hmac = Hmac(sha512, seedBytes);
    _key = Uint8List.fromList(hmac.convert(microBytes).bytes);
  }

  int _nextByte() {
    if (_offset >= _buffer.length) {
      final msg = utf8.encode('encry-block-${_blockCounter++}');
      final extra = List<int>.generate(16, (_) => _osRandom.nextInt(256));
      final hmac = Hmac(sha512, _key);
      _buffer = Uint8List.fromList(hmac.convert([...msg, ...extra]).bytes);
      _offset = 0;
    }
    return _buffer[_offset++];
  }

  int _nextUint32() {
    return (_nextByte() << 24) |
        (_nextByte() << 16) |
        (_nextByte() << 8) |
        _nextByte();
  }

  /// Rejection sampling ensures zero modulo bias for any `max > 0`.
  int nextUnbiasedInt(int max) {
    if (max <= 1) return 0;
    const int maxUint32 = 0x100000000;
    final int limit = maxUint32 - (maxUint32 % max);
    while (true) {
      final value = _nextUint32();
      if (value < limit) {
        return value % max;
      }
    }
  }
}
