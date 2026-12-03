import 'dart:async';
import 'package:flutter/services.dart';

/// Copies sensitive secrets to the clipboard and automatically clears them
/// after a short timeout if the clipboard still holds that secret.
class ClipboardService {
  static Timer? _clearTimer;
  static String? _lastCopiedSecret;

  static const Duration clearDelay = Duration(seconds: 25);

  static Future<void> copySecret(String secret) async {
    _clearTimer?.cancel();
    _lastCopiedSecret = secret;
    await Clipboard.setData(ClipboardData(text: secret));

    _clearTimer = Timer(clearDelay, () async {
      try {
        final current = await Clipboard.getData(Clipboard.kTextPlain);
        if (current?.text == _lastCopiedSecret) {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
      } catch (_) {
        // Ignore clipboard access errors in background/headless environments.
      } finally {
        _lastCopiedSecret = null;
      }
    });
  }

  static void cancelPendingClear() {
    _clearTimer?.cancel();
    _clearTimer = null;
    _lastCopiedSecret = null;
  }
}
