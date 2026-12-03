import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/vault_provider.dart';
import '../services/vault_storage_service.dart';
import '../widgets/encry_toast.dart';
import '../widgets/error_screen.dart';
import 'dashboard_screen.dart';
import 'dart:io';

class InitScreen extends ConsumerStatefulWidget {
  const InitScreen({super.key});

  @override
  ConsumerState<InitScreen> createState() => _InitScreenState();
}

class _InitScreenState extends ConsumerState<InitScreen> {
  bool _isLoading = true;
  String? _lastVaultPath;
  int _failedAttempts = 0;
  DateTime? _lockedUntil;

  @override
  void initState() {
    super.initState();
    _checkLastVault();
  }

  Future<void> _checkLastVault() async {
    final path = await VaultStorageService.getLastVaultPath();
    if (path != null && File(path).existsSync()) {
      setState(() {
        _lastVaultPath = path;
      });
    } else {
      if (path != null) {
        await VaultStorageService.clearLastVaultPath();
      }
    }
    setState(() {
      _isLoading = false;
    });
  }

  void _clearLastVault() {
    VaultStorageService.clearLastVaultPath();
    setState(() {
      _lastVaultPath = null;
    });
  }

  Future<void> _createNewVault() async {
    final passwordController = TextEditingController();
    final nameController = TextEditingController();
    
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create New Vault'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Vault Name'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Master Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (result == true && passwordController.text.isNotEmpty && nameController.text.isNotEmpty) {
      final savePath = await VaultStorageService.pickSaveLocation(nameController.text);
      if (savePath != null) {
        setState(() => _isLoading = true);
        try {
          await ref.read(vaultProvider.notifier).createVaultWithPassword(
                savePath,
                nameController.text.trim(),
                passwordController.text,
              );
          await VaultStorageService.saveLastVaultPath(savePath);
          if (mounted) _navigateToDashboard();
        } catch (e) {
          if (mounted) _showError(friendlyErrorMessage(e));
        } finally {
          if (mounted) setState(() => _isLoading = false);
        }
      }
    }
  }

  Future<void> _openExistingVault() async {
    final path = await VaultStorageService.pickVaultFile();
    if (path != null) {
      _promptPasswordForPath(path);
    }
  }

  Future<void> _promptPasswordForPath(String path) async {
    if (_lockedUntil != null && DateTime.now().isBefore(_lockedUntil!)) {
      final remaining = _lockedUntil!.difference(DateTime.now()).inSeconds + 1;
      _showError('Too many failed attempts. Please wait ${remaining}s before trying again.');
      return;
    }

    final passwordController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unlock Vault'),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Master Password'),
          autofocus: true,
          onSubmitted: (_) => Navigator.pop(context, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );

    if (result == true && passwordController.text.isNotEmpty) {
      setState(() => _isLoading = true);
      try {
        await ref.read(vaultProvider.notifier).loadVaultWithPassword(path, passwordController.text);
        _failedAttempts = 0;
        _lockedUntil = null;
        await VaultStorageService.saveLastVaultPath(path);
        if (mounted) _navigateToDashboard();
      } catch (e) {
        _failedAttempts++;
        if (_failedAttempts >= 3) {
          final cooldownSeconds = 10 * (1 << (_failedAttempts - 3).clamp(0, 4));
          _lockedUntil = DateTime.now().add(Duration(seconds: cooldownSeconds));
        }
        if (mounted) _showError(friendlyErrorMessage(e));
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  void _navigateToDashboard() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const DashboardScreen()),
    );
  }

  void _showError(String msg) {
    EncryToast.error(context, 'Could not open vault', subtitle: msg);
  }

  Widget _buildRightPanelContent() {
    if (_isLoading) {
      return const CircularProgressIndicator();
    }

    if (_lastVaultPath != null) {
      final fileName = _lastVaultPath!.split(Platform.pathSeparator).last;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset('assets/images/app_logo.png', width: 72, height: 72, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Unlock $fileName',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _lastVaultPath!,
            style: const TextStyle(color: Colors.grey, fontSize: 12),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 48),
          ElevatedButton(
            onPressed: () => _promptPasswordForPath(_lastVaultPath!),
            child: const Text('Unlock'),
          ),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              TextButton(
                onPressed: _openExistingVault,
                child: const Text('Open another vault', style: TextStyle(color: Colors.grey)),
              ),
              const Text('|', style: TextStyle(color: Colors.grey, height: 2.5)),
              TextButton(
                onPressed: _clearLastVault,
                child: const Text('Clear memory', style: TextStyle(color: Colors.grey)),
              ),
            ],
          )
        ],
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Storage Location',
          style: TextStyle(color: Colors.grey, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            border: Border.all(color: const Color(0xFF2A2A2A)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: const [
              Icon(Icons.computer, color: Colors.white),
              SizedBox(width: 12),
              Text('Local Drive', style: TextStyle(fontWeight: FontWeight.bold)),
              Spacer(),
              Icon(Icons.check_circle, color: Colors.white, size: 20),
            ],
          ),
        ),
        const SizedBox(height: 48),
        ElevatedButton(
          onPressed: _createNewVault,
          child: const Text('Create New Vault'),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _openExistingVault,
          child: const Text('Open Existing Vault'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isSmallScreen = constraints.maxWidth < 700;

          if (isSmallScreen) {
            return SingleChildScrollView(
              child: Column(
                children: [
                  Container(
                    height: 250,
                    width: double.infinity,
                    color: Colors.black,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.asset('assets/images/app_logo.png', width: 72, height: 72, fit: BoxFit.cover),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'ENCRY',
                          style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 8),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    color: const Color(0xFF121212),
                    padding: const EdgeInsets.all(32.0),
                    child: _buildRightPanelContent(),
                  ),
                ],
              ),
            );
          }

          return Row(
            children: [
              // Left Panel
              Expanded(
                child: Container(
                  color: Colors.black,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Image.asset('assets/images/app_logo.png', width: 100, height: 100, fit: BoxFit.cover),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'ENCRY',
                          style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, letterSpacing: 8),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'ENTERPRISE VAULT SYSTEM',
                          style: TextStyle(color: Colors.grey, letterSpacing: 2),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'By Shashank Gowda NB',
                          style: TextStyle(color: Color(0xFFD4AF37), fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Right Panel
              Expanded(
                child: Container(
                  color: const Color(0xFF121212),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(48.0),
                      child: _buildRightPanelContent(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
