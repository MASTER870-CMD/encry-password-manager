import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/vault.dart';
import 'crypto_service.dart';

class VaultStorageService {
  static Future<void> saveLastVaultPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_vault_path', path);
  }

  static Future<String?> getLastVaultPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('last_vault_path');
  }

  static Future<void> clearLastVaultPath() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('last_vault_path');
  }

  static Future<String?> pickVaultFile() async {
    FilePickerResult? result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['encry'],
      dialogTitle: 'Select Encry Vault',
    );

    if (result != null && result.files.single.path != null) {
      return result.files.single.path!;
    }
    return null;
  }

  static Future<String?> pickSaveLocation(String defaultName) async {
    String? initialDir;
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        final vaultsDir = Directory('$userProfile\\Documents\\ENCRY Vaults');
        if (!await vaultsDir.exists()) {
          await vaultsDir.create(recursive: true);
        }
        initialDir = vaultsDir.path;
      }
    }

    String? outputFile = await FilePicker.saveFile(
      dialogTitle: 'Create New Encry Vault',
      fileName: '$defaultName.encry',
      initialDirectory: initialDir,
      type: FileType.custom,
      allowedExtensions: ['encry'],
    );
    return outputFile;
  }

  /// Opens a v2 (PBKDF2 + AES-GCM) or legacy v1 (SHA-256 + AES-CBC) vault.
  /// Automatically upgrades legacy v1 vaults to v2 on disk.
  static Future<({Vault vault, encrypt.Key key, Uint8List salt})> openVaultWithPassword(
    String path,
    String masterPassword,
  ) async {
    final file = File(path);
    if (!await file.exists()) {
      throw Exception('File not found');
    }

    final fileContent = await file.readAsString();
    if (fileContent.trim().isEmpty) {
      throw Exception('File is empty');
    }

    final result = await CryptoService.decryptVaultAuto(fileContent, masterPassword);
    final Map<String, dynamic> jsonMap = jsonDecode(result.plaintext);
    final vault = Vault.fromJson(jsonMap);

    if (result.wasLegacy) {
      await saveVaultV2(vault, path, result.key, result.salt);
    }

    return (vault: vault, key: result.key, salt: result.salt);
  }

  /// Legacy opener kept for compatibility.
  static Future<Vault> openVault(String path, encrypt.Key key) async {
    final file = File(path);
    if (!await file.exists()) {
      throw Exception('File not found');
    }

    final base64Ciphertext = await file.readAsString();
    if (base64Ciphertext.isEmpty) {
      throw Exception('File is empty');
    }

    final plaintextJson = CryptoService.decryptVault(base64Ciphertext, key);
    final Map<String, dynamic> jsonMap = jsonDecode(plaintextJson);
    return Vault.fromJson(jsonMap);
  }

  /// Atomically writes a v3 Argon2id + AES-256-GCM encrypted vault (write-to-temp + flush + rename).
  static Future<void> saveVaultV2(
    Vault vault,
    String path,
    encrypt.Key key,
    Uint8List salt,
  ) async {
    final jsonString = jsonEncode(vault.toJson());
    final payload = CryptoService.encryptVaultV3WithKey(jsonString, key, salt);
    await _atomicWriteString(path, payload);
  }

  /// Legacy saver (now also atomic).
  static Future<void> saveVault(Vault vault, String path, encrypt.Key key) async {
    final jsonString = jsonEncode(vault.toJson());
    final base64Ciphertext = CryptoService.encryptVault(jsonString, key);
    await _atomicWriteString(path, base64Ciphertext);
  }

  static Future<void> _atomicWriteString(String path, String content) async {
    final tempFile = File('$path.tmp');
    await tempFile.writeAsString(content, flush: true);
    final targetFile = File(path);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await tempFile.rename(path);
  }
}
