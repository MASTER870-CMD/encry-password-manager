// ENCRY Password Manager
// Copyright (c) 2026 Shashank Gowda NB. All rights reserved.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/init_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/error_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Never show raw Flutter red error screens with code to the user.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return const EncryErrorScreen(
      title: 'Something went wrong',
      message: 'We ran into an unexpected display issue. Your vault data remains encrypted and safe.',
    );
  };

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  runZonedGuarded(
    () => runApp(const ProviderScope(child: EncryApp())),
    (error, stack) {
      debugPrint('Unhandled error: $error');
    },
  );
}

class EncryApp extends StatelessWidget {
  const EncryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Encry Password Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const InitScreen(),
    );
  }
}
