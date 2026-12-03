import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';

class AntigravitySidebarItem extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const AntigravitySidebarItem({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.isSelected = false,
    this.subtitle,
  });

  @override
  State<AntigravitySidebarItem> createState() => _AntigravitySidebarItemState();
}

class _AntigravitySidebarItemState extends State<AntigravitySidebarItem> with SingleTickerProviderStateMixin {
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
      reverseDuration: const Duration(milliseconds: 300),
    );
    
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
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
    final goldAccent = const Color(0xFFD4AF37); // Subtle gold
    final active = _isHovering || _isFocused;
    final textColor = widget.isSelected ? goldAccent : (active ? Colors.white : Colors.grey);
    final iconColor = widget.isSelected ? goldAccent : (active ? Colors.white : Colors.grey);
    final bgColor = widget.isSelected 
        ? goldAccent.withOpacity(0.1) 
        : (active ? const Color(0xFF1E1E1E) : Colors.transparent);
    
    // Add gold border on focus for TV DPAD highlight
    final borderColor = _isFocused ? goldAccent : (widget.isSelected ? goldAccent.withOpacity(0.3) : Colors.transparent);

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
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: borderColor,
                    width: _isFocused ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(widget.icon, color: iconColor, size: 22),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            style: TextStyle(
                              color: textColor,
                              fontWeight: widget.isSelected ? FontWeight.bold : FontWeight.normal,
                              fontSize: 15,
                            ),
                          ),
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle!,
                              style: TextStyle(
                                color: widget.isSelected ? goldAccent.withOpacity(0.7) : Colors.green,
                                fontSize: 11,
                              ),
                            ),
                          ]
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
        ),
      ),
    );
  }
}
