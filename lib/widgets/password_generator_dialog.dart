import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/clipboard_service.dart';
import '../services/password_generator_service.dart';
import 'encry_toast.dart';

class PasswordGeneratorDialog extends StatefulWidget {
  const PasswordGeneratorDialog({super.key});

  /// Helper to show this premium dialog
  static Future<void> show(BuildContext context) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, animation, secondaryAnimation) => const PasswordGeneratorDialog(),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: FadeTransition(
            opacity: animation,
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<PasswordGeneratorDialog> createState() => _PasswordGeneratorDialogState();
}

class _PasswordGeneratorDialogState extends State<PasswordGeneratorDialog> {
  static const _goldAccent = Color(0xFFD4AF37);
  static const _darkCharcoal = Color(0xFF141414);
  static const _darkGrey = Color(0xFF1E1E1E);

  String _generatedPassword = '';
  double _passwordLength = 20;
  bool _useUppercase = true;
  bool _useLowercase = true;
  bool _useNumbers = true;
  bool _useSymbols = true;
  bool _excludeAmbiguous = false;
  double _entropyBits = 0;

  @override
  void initState() {
    super.initState();
    _generatePassword();
  }

  void _generatePassword() {
    if (!_useUppercase && !_useLowercase && !_useNumbers && !_useSymbols) {
      _useLowercase = true;
    }

    final length = _passwordLength.toInt();
    final password = PasswordGeneratorService.generate(
      length: length,
      useUppercase: _useUppercase,
      useLowercase: _useLowercase,
      useNumbers: _useNumbers,
      useSymbols: _useSymbols,
      excludeAmbiguous: _excludeAmbiguous,
    );
    final entropy = PasswordGeneratorService.calculateEntropyBits(
      length: length,
      useUppercase: _useUppercase,
      useLowercase: _useLowercase,
      useNumbers: _useNumbers,
      useSymbols: _useSymbols,
      excludeAmbiguous: _excludeAmbiguous,
    );

    setState(() {
      _generatedPassword = password;
      _entropyBits = entropy;
    });
  }

  void _copyToClipboard() {
    HapticFeedback.heavyImpact();
    ClipboardService.copySecret(_generatedPassword);
    EncryToast.show(
      context,
      title: 'Generated password copied',
      subtitle: 'Auto-clears from clipboard in 25s',
    );
  }

  (String, Color) get _strengthBadge {
    if (_entropyBits >= 110) {
      return ('Unbreakable • ${_entropyBits.toStringAsFixed(0)} bits', const Color(0xFF2ECC71));
    }
    if (_entropyBits >= 80) {
      return ('Very Strong • ${_entropyBits.toStringAsFixed(0)} bits', _goldAccent);
    }
    if (_entropyBits >= 60) {
      return ('Strong • ${_entropyBits.toStringAsFixed(0)} bits', const Color(0xFF3498DB));
    }
    return ('Moderate • ${_entropyBits.toStringAsFixed(0)} bits', const Color(0xFFE67E22));
  }

  Widget _buildOptionTile(String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onChanged(!value);
          _generatePassword();
        },
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: value ? _goldAccent.withValues(alpha: 0.12) : _darkGrey,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: value ? _goldAccent.withValues(alpha: 0.6) : const Color(0xFF2A2A2A),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: value ? Colors.white : const Color(0xFFA0A0A0),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(color: Color(0xFF7A7A7A), fontSize: 11),
                    ),
                  ],
                ),
              ),
              Icon(
                value ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: value ? _goldAccent : const Color(0xFF555555),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (strengthLabel, strengthColor) = _strengthBadge;
    final pwFontSize = _passwordLength > 36 ? 14.0 : (_passwordLength > 24 ? 16.0 : 19.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Container(
        width: 460,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _darkCharcoal,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF2A2A2A)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.6),
              blurRadius: 32,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Password Generator',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Password Display
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(
                  color: _darkGrey,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _goldAccent.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        _generatedPassword,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: pwFontSize,
                          letterSpacing: 1.3,
                          color: _goldAccent,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 22),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        _generatePassword();
                      },
                      tooltip: 'Regenerate',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Entropy & Algorithm Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: strengthColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: strengthColor.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shield_rounded, color: strengthColor, size: 15),
                    const SizedBox(width: 8),
                    Text(
                      strengthLabel,
                      style: TextStyle(
                        color: strengthColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Length Slider
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Length', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: _goldAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_passwordLength.toInt()} chars',
                      style: const TextStyle(color: _goldAccent, fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderThemeData(
                  activeTrackColor: _goldAccent,
                  inactiveTrackColor: Colors.grey.shade800,
                  thumbColor: _goldAccent,
                  overlayColor: _goldAccent.withValues(alpha: 0.2),
                  trackHeight: 4,
                ),
                child: Slider(
                  value: _passwordLength,
                  min: 8,
                  max: 64,
                  divisions: 56,
                  onChanged: (val) {
                    setState(() => _passwordLength = val);
                    _generatePassword();
                  },
                ),
              ),

              const SizedBox(height: 8),

              // 2x2 Character Class Grid
              Row(
                children: [
                  _buildOptionTile('Uppercase', 'A – Z', _useUppercase, (val) => setState(() => _useUppercase = val)),
                  const SizedBox(width: 10),
                  _buildOptionTile('Lowercase', 'a – z', _useLowercase, (val) => setState(() => _useLowercase = val)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _buildOptionTile('Numbers', '0 – 9', _useNumbers, (val) => setState(() => _useNumbers = val)),
                  const SizedBox(width: 10),
                  _buildOptionTile('Symbols', '!@#\$%^&*', _useSymbols, (val) => setState(() => _useSymbols = val)),
                ],
              ),
              const SizedBox(height: 10),

              // Exclude Ambiguous Compact Row
              InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  setState(() => _excludeAmbiguous = !_excludeAmbiguous);
                  _generatePassword();
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: _excludeAmbiguous ? _goldAccent.withValues(alpha: 0.12) : _darkGrey,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _excludeAmbiguous ? _goldAccent.withValues(alpha: 0.6) : const Color(0xFF2A2A2A),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Exclude Ambiguous (0/O, 1/l/I)',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                      Icon(
                        _excludeAmbiguous ? Icons.check_circle_rounded : Icons.circle_outlined,
                        color: _excludeAmbiguous ? _goldAccent : const Color(0xFF555555),
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Copy Button
              ElevatedButton.icon(
                onPressed: _copyToClipboard,
                icon: const Icon(Icons.copy_rounded, color: _darkCharcoal, size: 18),
                label: const Text(
                  'Copy to Clipboard',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _darkCharcoal),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _goldAccent,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
