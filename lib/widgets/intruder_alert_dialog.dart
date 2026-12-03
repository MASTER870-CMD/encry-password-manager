import 'dart:async';
import 'package:flutter/material.dart';
import '../services/alarm_service.dart';

class IntruderAlertDialog extends StatefulWidget {
  final DateTime lockedUntil;

  const IntruderAlertDialog({super.key, required this.lockedUntil});

  static Future<void> show(BuildContext context, DateTime lockedUntil) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.red.withValues(alpha: 0.28),
      builder: (_) => IntruderAlertDialog(lockedUntil: lockedUntil),
    );
  }

  @override
  State<IntruderAlertDialog> createState() => _IntruderAlertDialogState();
}

class _IntruderAlertDialogState extends State<IntruderAlertDialog>
    with SingleTickerProviderStateMixin {
  late Timer _countdownTimer;
  late final AnimationController _pulseController;
  int _secondsLeft = 0;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..repeat(reverse: true);

    _updateRemaining();
    _countdownTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _updateRemaining();
    });
  }

  void _updateRemaining() {
    final diff = widget.lockedUntil.difference(DateTime.now()).inSeconds + 1;
    if (diff <= 0) {
      _countdownTimer.cancel();
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (mounted && diff != _secondsLeft) {
      setState(() => _secondsLeft = diff);
    }
  }

  @override
  void dispose() {
    _countdownTimer.cancel();
    _pulseController.dispose();
    AlarmService.stopAlarm();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, child) {
          final borderAlpha = 0.45 + (_pulseController.value * 0.55);
          return Container(
            width: 440,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: const Color(0xFF1A0909),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: const Color(0xFFE74C3C).withValues(alpha: borderAlpha),
                width: 2.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFE74C3C).withValues(alpha: 0.3 * _pulseController.value),
                  blurRadius: 36,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: child,
          );
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFE74C3C).withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFE74C3C),
                size: 42,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'SECURITY LOCKOUT',
              style: TextStyle(
                color: Color(0xFFE74C3C),
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Multiple incorrect master password attempts detected.\nVault access is temporarily locked.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFD0D0D0), fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF2B0F0F),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE74C3C).withValues(alpha: 0.4)),
              ),
              child: Text(
                'Try again in ${_secondsLeft}s',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
