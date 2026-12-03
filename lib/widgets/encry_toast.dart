import 'dart:async';
import 'package:flutter/material.dart';

enum EncryToastType { success, info, error }

class EncryToast {
  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;

  static void show(
    BuildContext context, {
    required String title,
    String? subtitle,
    EncryToastType type = EncryToastType.success,
    Duration duration = const Duration(seconds: 2),
  }) {
    _dismissTimer?.cancel();
    _currentEntry?.remove();
    _currentEntry = null;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _ToastOverlay(
        title: title,
        subtitle: subtitle,
        type: type,
        onDismiss: () {
          if (_currentEntry == entry) {
            _dismissTimer?.cancel();
            entry.remove();
            _currentEntry = null;
          }
        },
      ),
    );

    _currentEntry = entry;
    overlay.insert(entry);

    _dismissTimer = Timer(duration, () {
      if (_currentEntry == entry) {
        entry.remove();
        _currentEntry = null;
      }
    });
  }

  static void copied(BuildContext context, String label) {
    show(
      context,
      title: '$label copied',
      subtitle: 'Ready to paste from your clipboard',
      type: EncryToastType.success,
    );
  }

  static void info(BuildContext context, String title, {String? subtitle}) {
    show(
      context,
      title: title,
      subtitle: subtitle,
      type: EncryToastType.info,
    );
  }

  static void error(BuildContext context, String title, {String? subtitle}) {
    show(
      context,
      title: title,
      subtitle: subtitle,
      type: EncryToastType.error,
      duration: const Duration(seconds: 4),
    );
  }
}

class _ToastOverlay extends StatefulWidget {
  final String title;
  final String? subtitle;
  final EncryToastType type;
  final VoidCallback onDismiss;

  const _ToastOverlay({
    required this.title,
    this.subtitle,
    required this.type,
    required this.onDismiss,
  });

  @override
  State<_ToastOverlay> createState() => _ToastOverlayState();
}

class _ToastOverlayState extends State<_ToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _accentColor {
    switch (widget.type) {
      case EncryToastType.success:
        return const Color(0xFF2ECC71);
      case EncryToastType.info:
        return const Color(0xFFD4AF37);
      case EncryToastType.error:
        return const Color(0xFFE74C3C);
    }
  }

  IconData get _icon {
    switch (widget.type) {
      case EncryToastType.success:
        return Icons.check_circle_rounded;
      case EncryToastType.info:
        return Icons.auto_awesome_rounded;
      case EncryToastType.error:
        return Icons.error_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor;

    return Positioned(
      bottom: 28,
      right: 28,
      left: MediaQuery.of(context).size.width < 600 ? 20 : null,
      child: Material(
        color: Colors.transparent,
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Container(
              constraints: const BoxConstraints(minWidth: 260, maxWidth: 380),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withOpacity(0.45), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.55),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: accent.withOpacity(0.12),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(_icon, color: accent, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            style: const TextStyle(
                              color: Color(0xFFA0A0A0),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: widget.onDismiss,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close, color: Color(0xFF707070), size: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
