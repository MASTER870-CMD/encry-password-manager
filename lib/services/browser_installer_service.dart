import 'dart:io';
import 'package:flutter/services.dart';

class DetectedBrowser {
  final String id;
  final String name;
  final String executablePath;
  final String extensionsUrl;
  final bool isChromium;

  const DetectedBrowser({
    required this.id,
    required this.name,
    required this.executablePath,
    required this.extensionsUrl,
    required this.isChromium,
  });
}

class BrowserInstallerService {
  /// Scans standard install locations on Windows and macOS for installed browsers.
  static Future<List<DetectedBrowser>> detectInstalledBrowsers() async {
    final detected = <DetectedBrowser>[];

    if (Platform.isWindows) {
      final pf = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
      final pf86 = Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)';
      final localApp = Platform.environment['LOCALAPPDATA'] ?? '';

      final candidates = <({String id, String name, String url, bool chromium, List<String> paths})>[
        (
          id: 'chrome',
          name: 'Google Chrome',
          url: 'chrome://extensions',
          chromium: true,
          paths: [
            '$pf\\Google\\Chrome\\Application\\chrome.exe',
            '$pf86\\Google\\Chrome\\Application\\chrome.exe',
            if (localApp.isNotEmpty) '$localApp\\Google\\Chrome\\Application\\chrome.exe',
          ],
        ),
        (
          id: 'edge',
          name: 'Microsoft Edge',
          url: 'edge://extensions',
          chromium: true,
          paths: [
            '$pf86\\Microsoft\\Edge\\Application\\msedge.exe',
            '$pf\\Microsoft\\Edge\\Application\\msedge.exe',
          ],
        ),
        (
          id: 'brave',
          name: 'Brave Browser',
          url: 'brave://extensions',
          chromium: true,
          paths: [
            '$pf\\BraveSoftware\\Brave-Browser\\Application\\brave.exe',
            '$pf86\\BraveSoftware\\Brave-Browser\\Application\\brave.exe',
            if (localApp.isNotEmpty) '$localApp\\BraveSoftware\\Brave-Browser\\Application\\brave.exe',
          ],
        ),
        (
          id: 'opera',
          name: 'Opera',
          url: 'opera://extensions',
          chromium: true,
          paths: [
            if (localApp.isNotEmpty) '$localApp\\Programs\\Opera\\opera.exe',
            '$pf\\Opera\\opera.exe',
          ],
        ),
        (
          id: 'vivaldi',
          name: 'Vivaldi',
          url: 'vivaldi://extensions',
          chromium: true,
          paths: [
            if (localApp.isNotEmpty) '$localApp\\Vivaldi\\Application\\vivaldi.exe',
            '$pf\\Vivaldi\\Application\\vivaldi.exe',
          ],
        ),
        (
          id: 'firefox',
          name: 'Mozilla Firefox',
          url: 'about:debugging#/runtime/this-firefox',
          chromium: false,
          paths: [
            '$pf\\Mozilla Firefox\\firefox.exe',
            '$pf86\\Mozilla Firefox\\firefox.exe',
          ],
        ),
      ];

      for (final c in candidates) {
        for (final p in c.paths) {
          if (await File(p).exists()) {
            detected.add(DetectedBrowser(
              id: c.id,
              name: c.name,
              executablePath: p,
              extensionsUrl: c.url,
              isChromium: c.chromium,
            ));
            break;
          }
        }
      }
    } else if (Platform.isMacOS) {
      final candidates = <({String id, String name, String url, bool chromium, String appPath})>[
        (id: 'chrome', name: 'Google Chrome', url: 'chrome://extensions', chromium: true, appPath: '/Applications/Google Chrome.app'),
        (id: 'edge', name: 'Microsoft Edge', url: 'edge://extensions', chromium: true, appPath: '/Applications/Microsoft Edge.app'),
        (id: 'brave', name: 'Brave Browser', url: 'brave://extensions', chromium: true, appPath: '/Applications/Brave Browser.app'),
        (id: 'opera', name: 'Opera', url: 'opera://extensions', chromium: true, appPath: '/Applications/Opera.app'),
        (id: 'vivaldi', name: 'Vivaldi', url: 'vivaldi://extensions', chromium: true, appPath: '/Applications/Vivaldi.app'),
        (id: 'firefox', name: 'Mozilla Firefox', url: 'about:debugging#/runtime/this-firefox', chromium: false, appPath: '/Applications/Firefox.app'),
      ];
      for (final c in candidates) {
        if (await Directory(c.appPath).exists()) {
          detected.add(DetectedBrowser(
            id: c.id,
            name: c.name,
            executablePath: c.appPath,
            extensionsUrl: c.url,
            isChromium: c.chromium,
          ));
        }
      }
    }

    return detected;
  }

  /// Resolves the bundled `browser_extension` folder and copies it to a stable
  /// user-accessible directory (`Documents\ENCRY Vaults\ENCRY Browser Extension` on Windows).
  static Future<String?> prepareExtensionDirectory() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      '$exeDir${Platform.pathSeparator}browser_extension',
      '${Directory.current.path}${Platform.pathSeparator}browser_extension',
    ];

    String? sourceDir;
    for (final c in candidates) {
      if (await File('$c${Platform.pathSeparator}manifest.json').exists()) {
        sourceDir = c;
        break;
      }
    }
    if (sourceDir == null) return null;

    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        final targetDir = Directory('$userProfile\\Documents\\ENCRY Vaults\\ENCRY Browser Extension');
        if (!await targetDir.exists()) {
          await targetDir.create(recursive: true);
        }
        await for (final entity in Directory(sourceDir).list(recursive: true)) {
          if (entity is File) {
            final rel = entity.path.substring(sourceDir.length + 1);
            final destFile = File('${targetDir.path}\\$rel');
            await destFile.parent.create(recursive: true);
            await entity.copy(destFile.path);
          }
        }
        return targetDir.path;
      }
    }
    return sourceDir;
  }

  /// Prepares the extension folder on disk, copies its path to the clipboard,
  /// and optionally opens the folder in Explorer (without spamming blank browser tabs).
  static Future<({String? extensionPath, bool openedFolder})> prepareAndCopyExtensionPath({
    bool openFolder = true,
  }) async {
    final extPath = await prepareExtensionDirectory();
    if (extPath != null) {
      await Clipboard.setData(ClipboardData(text: extPath));
      if (openFolder && Platform.isWindows) {
        await Process.start('explorer.exe', [extPath], mode: ProcessStartMode.detached);
        return (extensionPath: extPath, openedFolder: true);
      }
      if (openFolder && Platform.isMacOS) {
        await Process.start('open', [extPath], mode: ProcessStartMode.detached);
        return (extensionPath: extPath, openedFolder: true);
      }
    }
    return (extensionPath: extPath, openedFolder: false);
  }
}
