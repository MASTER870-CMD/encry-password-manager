import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/vault_item.dart';
import 'secure_memory.dart';

typedef SaveCredentialCallback = Future<void> Function({
  required String serviceName,
  required String domain,
  required String username,
  required String phone,
  required String password,
  required String notes,
  DateTime? savedAt,
});

typedef GetCredentialsCallback = List<VaultItem> Function(String domain);
typedef GetAllCredentialsCallback = List<VaultItem> Function();

/// Authenticated loopback HTTP bridge (127.0.0.1:47892) for the ENCRY
/// Chrome / Edge / Brave browser extension.
class BrowserBridgeService {
  static const int port = 47892;
  static const String _tokenPrefsKey = 'encry_bridge_token';

  static HttpServer? _server;
  String? _sessionToken;

  String get sessionToken => _sessionToken ??= _generateToken();

  Future<String> getOrCreatePersistentToken() async {
    if (_sessionToken != null) return _sessionToken!;
    final prefs = await SharedPreferences.getInstance();
    var raw = prefs.getString(_tokenPrefsKey);
    String token = '';
    if (raw != null && raw.isNotEmpty) {
      token = raw.startsWith('dpapi:') ? WindowsDpapi.unprotectString(raw) : raw;
    }
    if (token.length < 16) {
      token = _generateToken();
      await prefs.setString(_tokenPrefsKey, WindowsDpapi.protectString(token));
    } else if (raw != null && !raw.startsWith('dpapi:')) {
      // Upgrade legacy plaintext token to Windows DPAPI protected storage.
      await prefs.setString(_tokenPrefsKey, WindowsDpapi.protectString(token));
    }
    _sessionToken = token;
    return token;
  }

  String _generateToken() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return List<String>.generate(24, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<void> start({
    required SaveCredentialCallback onSaveCredential,
    required GetCredentialsCallback onGetCredentials,
    required GetAllCredentialsCallback onGetAllCredentials,
  }) async {
    await stop();
    await getOrCreatePersistentToken();

    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        _server = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          port,
          shared: true,
        );
        break;
      } catch (_) {
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
    }
    if (_server == null) return;

    try {
      _server!.listen((HttpRequest request) async {
        _addCorsHeaders(request, request.response);

        if (request.method == 'OPTIONS') {
          request.response.statusCode = HttpStatus.noContent;
          await request.response.close();
          return;
        }

        final token = (request.headers.value('x-encry-token') ?? '').trim();
        if (!_constantTimeEquals(token, _sessionToken!)) {
          request.response.statusCode = HttpStatus.unauthorized;
          request.response.write(jsonEncode({'ok': false, 'error': 'Invalid pairing token'}));
          await request.response.close();
          return;
        }

        if (request.method == 'GET' && request.uri.path == '/status') {
          request.response.statusCode = HttpStatus.ok;
          request.response.write(jsonEncode({'ok': true, 'unlocked': true}));
          await request.response.close();
          return;
        }

        if (request.method == 'GET' && request.uri.path == '/all-credentials') {
          final allItems = onGetAllCredentials();
          request.response.statusCode = HttpStatus.ok;
          request.response.write(jsonEncode({
            'ok': true,
            'items': allItems
                .map((i) => {
                      'id': i.id,
                      'serviceName': i.serviceName,
                      'domain': i.domain,
                      'username': i.username,
                      'phone': i.phone,
                      'password': i.password,
                    })
                .toList(),
          }));
          await request.response.close();
          return;
        }

        if (request.method == 'GET' && request.uri.path == '/credentials') {
          final domain = (request.uri.queryParameters['domain'] ?? '').trim().toLowerCase();
          final matches = onGetCredentials(domain);
          request.response.statusCode = HttpStatus.ok;
          request.response.write(jsonEncode({
            'ok': true,
            'items': matches
                .map((i) => {
                      'id': i.id,
                      'serviceName': i.serviceName,
                      'domain': i.domain,
                      'username': i.username,
                      'phone': i.phone,
                      'password': i.password,
                    })
                .toList(),
          }));
          await request.response.close();
          return;
        }

        if (request.method == 'POST' && request.uri.path == '/save-credential') {
          try {
            final body = await utf8.decoder.bind(request).join();
            final data = jsonDecode(body) as Map<String, dynamic>;
            final password = (data['password'] as String?) ?? '';
            final username = (data['username'] as String?)?.trim() ?? '';
            final phone = (data['phone'] as String?)?.trim() ?? '';
            final domain = (data['domain'] as String?)?.trim() ?? '';
            final serviceName = (data['serviceName'] as String?)?.trim() ?? domain;
            final notes = (data['notes'] as String?)?.trim() ?? 'Saved via ENCRY Browser Extension';
            final savedAtRaw = (data['savedAt'] as String?)?.trim();
            final savedAt = savedAtRaw != null ? DateTime.tryParse(savedAtRaw) : null;

            if (password.isEmpty || (username.isEmpty && phone.isEmpty)) {
              request.response.statusCode = HttpStatus.badRequest;
              request.response.write(jsonEncode({'ok': false, 'error': 'Missing credentials'}));
              await request.response.close();
              return;
            }

            await onSaveCredential(
              serviceName: serviceName.isEmpty ? 'Website Login' : serviceName,
              domain: domain,
              username: username,
              phone: phone,
              password: password,
              notes: notes,
              savedAt: savedAt,
            );

            request.response.statusCode = HttpStatus.ok;
            request.response.write(jsonEncode({'ok': true}));
            await request.response.close();
          } catch (_) {
            request.response.statusCode = HttpStatus.badRequest;
            request.response.write(jsonEncode({'ok': false, 'error': 'Invalid request'}));
            await request.response.close();
          }
          return;
        }

        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      });
    } catch (_) {
      // Port may already be in use if another instance is open.
    }
  }

  void _addCorsHeaders(HttpRequest request, HttpResponse response) {
    final origin = request.headers.value('origin') ?? '';
    // Zero-Trust: only allow browser extension origins, never arbitrary websites.
    if (origin.startsWith('chrome-extension://') || origin.startsWith('extension://')) {
      response.headers.set('Access-Control-Allow-Origin', origin);
      response.headers.set('Vary', 'Origin');
    }
    response.headers.set('Access-Control-Allow-Headers', 'Content-Type, X-Encry-Token');
    response.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    response.headers.contentType = ContentType.json;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
