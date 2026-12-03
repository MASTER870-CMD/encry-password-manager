import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';

class AntigravityActionButton extends StatefulWidget {
  final String text;
  final VoidCallback onTap;
  final bool isPrimary;

  const AntigravityActionButton({
    super.key,
    required this.text,
    required this.onTap,
    this.isPrimary = true,
  });

  @override
  State<AntigravityActionButton> createState() => _AntigravityActionButtonState();
}

class _AntigravityActionButtonState extends State<AntigravityActionButton> with SingleTickerProviderStateMixin {
  bool _isHovering = false;
  bool _isPressed = false;
  bool _isFocused = false;
  
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      reverseDuration: const Duration(milliseconds: 400),
    );
    
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.elasticOut,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails details) {
    HapticFeedback.lightImpact();
    setState(() => _isPressed = true);
    _controller.forward();
  }

  void _handleTapUp(TapUpDetails details) {
    HapticFeedback.selectionClick();
    setState(() => _isPressed = false);
    _controller.reverse();
    widget.onTap();
  }

  void _handleTapCancel() {
    setState(() => _isPressed = false);
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final goldAccent = const Color(0xFFD4AF37);
    
    // Primary Style: Solid off-white background, dark text
    // Secondary Style: Transparent background, subtle dark grey border, light text
    final active = _isHovering || _isFocused;
    final bgColor = widget.isPrimary ? Colors.white : Colors.transparent;
    final textColor = widget.isPrimary ? const Color(0xFF121212) : Colors.white;
    final borderColor = widget.isPrimary ? (_isFocused ? goldAccent : Colors.transparent) : (active ? goldAccent.withOpacity(0.5) : const Color(0xFF2A2A2A));
    
    // Slight shadow or glow for hover on primary
    final boxShadow = widget.isPrimary && active
        ? [BoxShadow(color: Colors.white.withOpacity(0.2), blurRadius: 12, offset: const Offset(0, 4))]
        : (widget.isPrimary
            ? [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 4, offset: const Offset(0, 2))]
            : <BoxShadow>[]);

    return FocusableActionDetector(
      onShowFocusHighlight: (hasFocus) {
        setState(() {
          _isFocused = hasFocus;
          if (hasFocus) {
            _controller.forward();
          } else {
            _controller.reverse();
          }
        });
      },
      onShowHoverHighlight: (hasHover) => setState(() => _isHovering = hasHover),
      actions: {
        ActivateIntent: CallbackAction<Intent>(
          onInvoke: (intent) {
            _handleTapDown(TapDownDetails());
            Future.delayed(const Duration(milliseconds: 100), () {
              if (mounted) _handleTapUp(TapUpDetails(kind: PointerDeviceKind.mouse));
            });
            return null;
          },
        ),
      },
      mouseCursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: _handleTapDown,
        onTapUp: _handleTapUp,
        onTapCancel: _handleTapCancel,
        behavior: HitTestBehavior.opaque,
        child: AnimatedBuilder(
          animation: _scaleAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: _scaleAnimation.value,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor, width: _isFocused ? 2.5 : 1.5),
                  boxShadow: boxShadow,
                ),
                child: Text(
                  widget.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            );
          }
        ),
      ),
    );
  }
}
