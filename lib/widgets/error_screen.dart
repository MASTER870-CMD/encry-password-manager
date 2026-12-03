import 'package:flutter/material.dart';

/// Maps internal exceptions into clean, user-friendly messages without code or stack traces.
String friendlyErrorMessage(Object error) {
  final raw = error.toString().toLowerCase();

  if (raw.contains('decrypt') || raw.contains('master password')) {
    return 'Incorrect master password or corrupted vault file.';
  }
  if (raw.contains('no such file') || raw.contains('not found') || raw.contains('cannot find')) {
    return 'Vault file could not be found. It may have been moved or deleted.';
  }
  if (raw.contains('permission') || raw.contains('access is denied')) {
    return 'Permission denied while accessing the vault file.';
  }
  if (raw.contains('format') || raw.contains('json')) {
    return 'This vault file appears to be damaged or in an unsupported format.';
  }
  return 'Something went wrong. Please try again.';
}

class EncryErrorScreen extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  const EncryErrorScreen({
    super.key,
    this.title = 'Something went wrong',
    this.message = 'We ran into an unexpected issue. Your vault data remains encrypted and safe.',
    this.onRetry,
    this.retryLabel = 'Try Again',
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0A0A0A),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: const Color(0xFF161616),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF2A2A2A)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.6),
                blurRadius: 30,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFFE74C3C).withOpacity(0.14),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE74C3C).withOpacity(0.4)),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: Color(0xFFE74C3C),
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFA0A0A0),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(retryLabel),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
