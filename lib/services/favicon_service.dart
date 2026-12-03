import 'dart:convert';
import 'dart:io';

/// Fetches a service favicon once when online and returns it as Base64
/// so it can be stored inside the encrypted vault and rendered offline.
class FaviconService {
  static final Set<String> _inFlight = {};

  static Future<String?> fetchIconBase64(String domain) async {
    final cleanDomain = domain.trim();
    if (cleanDomain.isEmpty) return null;
    if (_inFlight.contains(cleanDomain)) return null;

    _inFlight.add(cleanDomain);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final uri = Uri.https('www.google.com', '/s2/favicons', {
        'domain': cleanDomain,
        'sz': '128',
      });
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 4));
      final response = await request.close().timeout(const Duration(seconds: 4));

      if (response.statusCode != 200) return null;

      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > 128 * 1024) {
          return null; // Reject unexpectedly large payloads
        }
      }

      if (bytes.isEmpty) return null;
      return base64Encode(bytes);
    } catch (_) {
      // Offline or unreachable — gracefully fall back to local monogram.
      return null;
    } finally {
      client.close(force: true);
      _inFlight.remove(cleanDomain);
    }
  }
}
