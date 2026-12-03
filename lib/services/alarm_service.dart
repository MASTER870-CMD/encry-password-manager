import 'dart:io';
import 'package:flutter/services.dart';

/// Plays a loud system alert sequence when repeated unauthorized unlock
/// attempts trigger a security lockout.
class AlarmService {
  static Future<void> playIntruderAlarm() async {
    try {
      await SystemSound.play(SystemSoundType.alert);
      if (Platform.isWindows) {
        // Non-blocking loud Windows speaker/audio alert burst.
        Process.run('powershell', [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-Command',
          '[System.Media.SystemSounds]::Hand.Play(); [console]::beep(1400,220); [console]::beep(1800,220); [console]::beep(1400,220); [console]::beep(1800,260)'
        ]);
      } else if (Platform.isMacOS) {
        Process.run('afplay', ['/System/Library/Sounds/Sosumi.aiff']);
      }
    } catch (_) {
      // Ignore if audio device is unavailable.
    }
  }
}
