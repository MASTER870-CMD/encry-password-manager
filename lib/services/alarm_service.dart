import 'dart:io';
import 'package:flutter/services.dart';
import 'secure_assets.dart';

/// Auto-unmutes the system audio, sets volume to 100%, and plays the encrypted
/// intruder siren MP3 when repeated failed unlock attempts trigger a lockout.
class AlarmService {
  static Process? _activeProcess;
  static File? _tempAlarmFile;

  static Future<String?> _materializeTempAlarm() async {
    try {
      final tmp = File('${Directory.systemTemp.path}${Platform.pathSeparator}encry_alert_${DateTime.now().millisecondsSinceEpoch}.mp3');
      await tmp.writeAsBytes(SecureAssets.alarmBytes, flush: true);
      _tempAlarmFile = tmp;
      return tmp.path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> playIntruderAlarm() async {
    try {
      await stopAlarm();
      await SystemSound.play(SystemSoundType.alert);
      final alarmPath = await _materializeTempAlarm();

      if (Platform.isWindows) {
        final escapedPath = (alarmPath ?? '').replaceAll("'", "''");
        final psScript = '''
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioEndpointVolume {
  int f0(); int f1(); int f2(); int f3();
  int SetMasterVolumeLevelScalar(float fLevel, Guid pguidEventContext);
  int f5(); int f6(); int f7(); int f8(); int f9(); int f10();
  int SetMute([MarshalAs(UnmanagedType.Bool)] bool bMute, Guid pguidEventContext);
}
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice { int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface); }
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator { int f0(); int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice); }
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
public class AudioForce {
  public static void MaxVolume() {
    var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
    IMMDevice dev;
    enumerator.GetDefaultAudioEndpoint(0, 1, out dev);
    var iid = typeof(IAudioEndpointVolume).GUID;
    object volObj;
    dev.Activate(ref iid, 23, IntPtr.Zero, out volObj);
    var vol = (IAudioEndpointVolume)volObj;
    vol.SetMute(false, Guid.Empty);
    vol.SetMasterVolumeLevelScalar(1.0f, Guid.Empty);
  }
}
"@
try { [AudioForce]::MaxVolume() } catch {}
if ('$escapedPath' -ne '' -and (Test-Path '$escapedPath')) {
  Add-Type -AssemblyName PresentationCore
  \$p = New-Object System.Windows.Media.MediaPlayer
  \$p.Volume = 1.0
  \$p.Open([Uri]'$escapedPath')
  \$p.Add_MediaEnded({ \$p.Position = [TimeSpan]::Zero; \$p.Play() })
  \$p.Play()
  \$deadline = (Get-Date).AddSeconds(120)
  while ((Get-Date) -lt \$deadline) {
    try { [AudioForce]::MaxVolume() } catch {}
    Start-Sleep -Milliseconds 250
  }
  \$p.Stop()
  \$p.Close()
  Remove-Item -LiteralPath '$escapedPath' -Force -ErrorAction SilentlyContinue
} else {
  \$deadline = (Get-Date).AddSeconds(120)
  while ((Get-Date) -lt \$deadline) {
    try { [AudioForce]::MaxVolume() } catch {}
    [System.Media.SystemSounds]::Hand.Play()
    [console]::beep(1400,250); [console]::beep(1800,250)
  }
}
''';
        _activeProcess = await Process.start('powershell', [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-Command',
          psScript,
        ]);
      } else if (Platform.isMacOS) {
        if (alarmPath != null) {
          _activeProcess = await Process.start('sh', [
            '-c',
            'trap "rm -f \'$alarmPath\'; exit 0" TERM INT; while true; do osascript -e "set volume output muted false" -e "set volume output volume 100" >/dev/null 2>&1; afplay "$alarmPath" & pid=\$!; while kill -0 \$pid 2>/dev/null; do osascript -e "set volume output muted false" -e "set volume output volume 100" >/dev/null 2>&1; sleep 0.3; done; done',
          ]);
        } else {
          _activeProcess = await Process.start('sh', [
            '-c',
            'while true; do osascript -e "set volume output muted false" -e "set volume output volume 100" >/dev/null 2>&1; afplay /System/Library/Sounds/Sosumi.aiff; done',
          ]);
        }
      }
    } catch (_) {
      // Ignore if audio device is unavailable.
    }
  }

  static Future<void> stopAlarm() async {
    try {
      _activeProcess?.kill();
    } catch (_) {
      // Ignore already-exited process.
    } finally {
      _activeProcess = null;
    }
    try {
      if (_tempAlarmFile != null && await _tempAlarmFile!.exists()) {
        await _tempAlarmFile!.delete();
      }
    } catch (_) {
      // Ignore if still locked briefly.
    } finally {
      _tempAlarmFile = null;
    }
  }
}
