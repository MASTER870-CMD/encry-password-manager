import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/vault_provider.dart';
import '../models/vault_item.dart';
import '../services/browser_bridge_service.dart';
import '../services/browser_installer_service.dart';
import '../services/clipboard_service.dart';
import '../services/favicon_service.dart';
import '../services/secure_assets.dart';
import 'init_screen.dart';
import '../widgets/new_item_modal.dart';
import '../widgets/antigravity_sidebar_item.dart';
import '../widgets/password_generator_dialog.dart';
import '../widgets/antigravity_action_button.dart';
import '../widgets/responsive_layout_wrapper.dart';
import '../widgets/encry_toast.dart';
import '../widgets/error_screen.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int _selectedSidebarIndex = 0;
  Timer? _inactivityTimer;
  final BrowserBridgeService _browserBridge = BrowserBridgeService();
  static const _autoLockDuration = Duration(minutes: 5);

  @override
  void initState() {
    super.initState();
    _resetInactivityTimer();
    _startBrowserBridge();
  }

  Future<void> _startBrowserBridge() async {
    await _browserBridge.start(
      onGetAllCredentials: () {
        final vault = ref.read(vaultProvider).vault;
        if (vault == null) return [];
        return vault.items.where((item) => !item.isDeleted).toList();
      },
      onGetCredentials: (domain) {
        final vault = ref.read(vaultProvider).vault;
        if (vault == null || domain.isEmpty) return [];
        final cleanHost = domain.replaceFirst(RegExp(r'^www\.'), '').toLowerCase();
        return vault.items.where((item) {
          if (item.isDeleted) return false;
          final itemDomain = item.domain.replaceFirst(RegExp(r'^www\.'), '').toLowerCase();
          if (itemDomain.isEmpty) return false;
          return cleanHost == itemDomain ||
              cleanHost.endsWith('.$itemDomain') ||
              itemDomain.endsWith('.$cleanHost');
        }).toList();
      },
      onSaveCredential: ({
        required serviceName,
        required domain,
        required username,
        required phone,
        required password,
        required notes,
        DateTime? savedAt,
      }) async {
        final cleanDomain = domain.replaceFirst(RegExp(r'^www\.'), '').toLowerCase();
        final idKey = (username.isNotEmpty ? username : phone).toLowerCase();
        final existingItems = ref.read(vaultProvider).vault?.items ?? [];

        // Never resurrect an item from an older offline queue if it was deleted more recently.
        if (savedAt != null) {
          final recentlyDeleted = existingItems.any((existing) {
            if (!existing.isDeleted || existing.deletedAt == null) return false;
            final exDomain = existing.domain.replaceFirst(RegExp(r'^www\.'), '').toLowerCase();
            final exId = (existing.username.isNotEmpty ? existing.username : existing.phone).toLowerCase();
            return exDomain == cleanDomain && exId == idKey && existing.deletedAt!.isAfter(savedAt);
          });
          if (recentlyDeleted) return;
        }

        String? iconBase64;
        if (domain.isNotEmpty) {
          iconBase64 = await FaviconService.fetchIconBase64(domain);
        }
        VaultItem? existingMatch;
        for (final existing in existingItems) {
          if (existing.isDeleted) continue;
          final exDomain = existing.domain.replaceFirst(RegExp(r'^www\.'), '').toLowerCase();
          final exId = (existing.username.isNotEmpty ? existing.username : existing.phone).toLowerCase();
          if (exDomain == cleanDomain && exId == idKey) {
            existingMatch = existing;
            break;
          }
        }
        final item = VaultItem(
          id: existingMatch?.id,
          serviceName: serviceName,
          domain: domain,
          username: username,
          phone: phone,
          password: password,
          notes: notes,
          isFavorite: existingMatch?.isFavorite ?? false,
          iconBase64: iconBase64 ?? existingMatch?.iconBase64,
        );
        await ref.read(vaultProvider.notifier).addOrUpdateItem(item);
        if (mounted) {
          EncryToast.show(
            context,
            title: 'Saved from Browser',
            subtitle: serviceName,
          );
        }
      },
    );
  }

  @override
  void dispose() {
    _inactivityTimer?.cancel();
    _browserBridge.stop();
    super.dispose();
  }

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = Timer(_autoLockDuration, () {
      if (mounted) {
        _lockVault(autoLocked: true);
      }
    });
  }

  void _selectSidebar(int index) {
    setState(() => _selectedSidebarIndex = index);
    ref.read(vaultFavoritesOnlyProvider.notifier).state = (index == 1);
  }

  void _showNewItemModal(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => const NewItemModal(),
    );
  }

  void _lockVault({bool autoLocked = false}) {
    _inactivityTimer?.cancel();
    _browserBridge.stop();
    ClipboardService.cancelPendingClear();
    ref.read(vaultSearchQueryProvider.notifier).state = '';
    ref.read(vaultFavoritesOnlyProvider.notifier).state = false;
    ref.read(vaultProvider.notifier).lockVault();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const InitScreen()),
    );
    if (autoLocked) {
      EncryToast.info(
        context,
        'Vault auto-locked',
        subtitle: 'Locked after 5 minutes of inactivity',
      );
    }
  }

  // DESKTOP / TV: Expanded Sidebar
  Widget _buildSidebar(BuildContext context, String vaultName) {
    return Container(
      width: 250,
      color: const Color(0xFF121212),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(SecureAssets.logoBytes, width: 38, height: 38, fit: BoxFit.cover),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'ENCRY\n$vaultName',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 15),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Color(0xFF2A2A2A)),
          AntigravitySidebarItem(
            icon: Icons.list,
            title: 'All Vaults',
            isSelected: _selectedSidebarIndex == 0,
            onTap: () => _selectSidebar(0),
          ),
          AntigravitySidebarItem(
            icon: Icons.star_border,
            title: 'Favorites',
            isSelected: _selectedSidebarIndex == 1,
            onTap: () => _selectSidebar(1),
          ),
          AntigravitySidebarItem(
            icon: Icons.security,
            title: 'Security Audit',
            isSelected: _selectedSidebarIndex == 2,
            onTap: () => _selectSidebar(2),
          ),
          AntigravitySidebarItem(
            icon: Icons.delete_outline_rounded,
            title: 'Trash (30d)',
            isSelected: _selectedSidebarIndex == 4,
            onTap: () => _selectSidebar(4),
          ),
          AntigravitySidebarItem(
            icon: Icons.settings,
            title: 'Settings',
            isSelected: _selectedSidebarIndex == 3,
            onTap: () => _selectSidebar(3),
          ),
          const Spacer(),
          const Divider(color: Color(0xFF2A2A2A)),
          AntigravitySidebarItem(
            icon: Icons.vpn_key,
            title: 'Generate Password',
            onTap: () => PasswordGeneratorDialog.show(context),
          ),
          AntigravitySidebarItem(
            icon: Icons.person,
            title: 'Profile Status',
            subtitle: 'AES-256-GCM • Secured',
            onTap: () => _showProfileStatusDialog(context),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: OutlinedButton(
              onPressed: _lockVault,
              child: const Text('Lock Vault'),
            ),
          )
        ],
      ),
    );
  }

  // TABLET: Navigation Rail (Icons Only)
  Widget _buildNavigationRail(BuildContext context) {
    final goldAccent = const Color(0xFFD4AF37);
    return Container(
      width: 80,
      color: const Color(0xFF121212),
      child: Column(
        children: [
          const SizedBox(height: 24),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(SecureAssets.logoBytes, width: 36, height: 36, fit: BoxFit.cover),
          ),
          const SizedBox(height: 24),
          const Divider(color: Color(0xFF2A2A2A)),
          const SizedBox(height: 16),
          _buildRailItem(Icons.list, 0, goldAccent),
          _buildRailItem(Icons.star_border, 1, goldAccent),
          _buildRailItem(Icons.security, 2, goldAccent),
          _buildRailItem(Icons.delete_outline_rounded, 4, goldAccent),
          _buildRailItem(Icons.settings, 3, goldAccent),
          const Spacer(),
          const Divider(color: Color(0xFF2A2A2A)),
          _buildRailActionItem(Icons.vpn_key, () => PasswordGeneratorDialog.show(context)),
          _buildRailActionItem(Icons.logout, _lockVault),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildRailItem(IconData icon, int index, Color goldAccent) {
    final isSelected = _selectedSidebarIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          _selectSidebar(index);
        },
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: isSelected ? goldAccent.withOpacity(0.15) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? goldAccent : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Icon(icon, color: isSelected ? goldAccent : Colors.grey, size: 24),
        ),
      ),
    );
  }

  Widget _buildRailActionItem(IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF2A2A2A), width: 1.5),
          ),
          child: Icon(icon, color: Colors.grey, size: 24),
        ),
      ),
    );
  }

  // MOBILE: Glassmorphism Bottom Navigation Bar
  Widget _buildBottomNavigationBar(BuildContext context) {
    final goldAccent = const Color(0xFFD4AF37);
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: BottomNavigationBar(
          currentIndex: _selectedSidebarIndex,
          onTap: (index) {
            HapticFeedback.selectionClick();
            _selectSidebar(index);
          },
          backgroundColor: const Color(0xFF121212).withOpacity(0.8),
          selectedItemColor: goldAccent,
          unselectedItemColor: Colors.grey,
          type: BottomNavigationBarType.fixed,
          showSelectedLabels: false,
          showUnselectedLabels: false,
          elevation: 0,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.list), label: 'Vaults'),
            BottomNavigationBarItem(icon: Icon(Icons.star_border), label: 'Favorites'),
            BottomNavigationBarItem(icon: Icon(Icons.security), label: 'Audit'),
            BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangeMasterPasswordDialog(BuildContext context) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF181818),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF2A2A2A)),
        ),
        title: const Text('Change Master Password', style: TextStyle(color: Colors.white)),
        content: SizedBox(
          width: 380,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: currentCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Current Master Password'),
                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: newCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New Master Password'),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Required';
                    if (v.length < 8) return 'Use at least 8 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: confirmCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Confirm New Master Password'),
                  validator: (v) => v != newCtrl.text ? 'Passwords do not match' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Update Password'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(vaultProvider.notifier).changeMasterPassword(
              currentCtrl.text,
              newCtrl.text,
            );
        if (context.mounted) {
          EncryToast.show(
            context,
            title: 'Master password updated',
            subtitle: 'Vault re-encrypted with Argon2id (64 MiB) & AES-256-GCM',
          );
        }
      } catch (e) {
        if (context.mounted) {
          EncryToast.error(
            context,
            'Could not update password',
            subtitle: friendlyErrorMessage(e),
          );
        }
      }
    }

    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  void _showProfileStatusDialog(BuildContext context) {
    final vaultState = ref.read(vaultProvider);
    final vault = vaultState.vault;
    if (vault == null) return;

    final favCount = vault.items.where((i) => i.isFavorite).length;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF181818),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF2A2A2A)),
        ),
        title: Row(
          children: const [
            Icon(Icons.verified_user_rounded, color: Color(0xFF2ECC71), size: 22),
            SizedBox(width: 10),
            Text('Vault Security Status', style: TextStyle(color: Colors.white, fontSize: 18)),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _statusRow('Vault Name', vault.name),
              _statusRow('Developer', 'Shashank Gowda NB'),
              _statusRow('Encryption', 'AES-256-GCM (Authenticated)'),
              _statusRow('Key Derivation', 'Argon2id (64 MiB, 3 iter, 4 lanes)'),
              _statusRow('Clipboard Auto-Clear', '25 seconds'),
              _statusRow('Inactivity Auto-Lock', '5 minutes'),
              _statusRow('Stored Items', '${vault.items.length} ($favCount favorites)'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _selectSidebar(2);
            },
            child: const Text('Run Audit', style: TextStyle(color: Color(0xFFD4AF37))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _statusRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFFA0A0A0), fontSize: 13)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createDesktopShortcut(BuildContext context) async {
    try {
      final exePath = Platform.resolvedExecutable;
      final workingDir = File(exePath).parent.path;
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      if (userProfile.isEmpty) {
        if (context.mounted) {
          EncryToast.error(context, 'Shortcut failed', subtitle: 'Could not locate your Desktop folder.');
        }
        return;
      }
      final shortcutPath = '$userProfile\\Desktop\\ENCRY Password Manager.lnk';
      final script = '''
\$s = (New-Object -ComObject WScript.Shell).CreateShortcut("$shortcutPath")
\$s.TargetPath = "$exePath"
\$s.WorkingDirectory = "$workingDir"
\$s.IconLocation = "$exePath,0"
\$s.Description = "ENCRY Password Manager"
\$s.Save()
''';
      final result = await Process.run('powershell', ['-NoProfile', '-Command', script]);
      if (context.mounted) {
        if (result.exitCode == 0) {
          EncryToast.show(
            context,
            title: 'Desktop shortcut created',
            subtitle: 'ENCRY Password Manager.lnk added to Desktop',
          );
        } else {
          EncryToast.error(context, 'Shortcut failed', subtitle: 'Could not create Desktop shortcut.');
        }
      }
    } catch (e) {
      if (context.mounted) {
        EncryToast.error(context, 'Shortcut failed', subtitle: friendlyErrorMessage(e));
      }
    }
  }

  Widget _buildSecurityAuditView(List<VaultItem> allItems) {
    final weakItems = allItems.where((i) => i.password.length < 12).toList();
    final passwordCounts = <String, int>{};
    for (final item in allItems) {
      passwordCounts[item.password] = (passwordCounts[item.password] ?? 0) + 1;
    }
    final reusedItems = allItems.where((i) => (passwordCounts[i.password] ?? 0) > 1).toList();
    final isAllGood = weakItems.isEmpty && reusedItems.isEmpty;

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: const Color(0xFF181818),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isAllGood ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
              size: 56,
              color: isAllGood ? const Color(0xFF2ECC71) : const Color(0xFFD4AF37),
            ),
            const SizedBox(height: 16),
            const Text(
              'Security Audit',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              allItems.isEmpty
                  ? 'Add items to your vault to run a security audit.'
                  : isAllGood
                      ? 'No vulnerabilities found across ${allItems.length} item(s). Your vault looks strong!'
                      : 'Found ${weakItems.length} weak password(s) and ${reusedItems.length} reused password(s).',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFA0A0A0), fontSize: 14, height: 1.5),
            ),
            if (!isAllGood) ...[
              const SizedBox(height: 20),
              if (weakItems.isNotEmpty)
                Text(
                  'Weak (< 12 chars): ${weakItems.map((e) => e.serviceName).join(', ')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFE67E22), fontSize: 13),
                ),
              if (reusedItems.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Reused: ${reusedItems.map((e) => e.serviceName).join(', ')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFE74C3C), fontSize: 13),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTrashView(BuildContext context) {
    final trashItems = ref.watch(trashItemsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Trash (30-Day Backup)', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                  SizedBox(height: 4),
                  Text('Deleted passwords are kept encrypted for 30 days before permanent removal.', style: TextStyle(color: Colors.grey, fontSize: 13)),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: trashItems.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline_rounded, size: 48, color: Color(0xFF555555)),
                      SizedBox(height: 12),
                      Text('Trash is empty.', style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(24),
                  itemCount: trashItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = trashItems[index];
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181818),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF2A2A2A)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.history_rounded, color: Color(0xFFD4AF37), size: 22),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.serviceName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.username.isNotEmpty ? item.username : item.phone} · Deletes in ${item.daysUntilPermanentDelete} day(s)',
                                  style: const TextStyle(color: Colors.grey, fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              await ref.read(vaultProvider.notifier).restoreItem(item.id);
                              if (context.mounted) {
                                EncryToast.show(context, title: 'Restored', subtitle: item.serviceName);
                              }
                            },
                            icon: const Icon(Icons.restore_rounded, color: Color(0xFF2ECC71), size: 18),
                            label: const Text('Restore', style: TextStyle(color: Color(0xFF2ECC71))),
                          ),
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  backgroundColor: const Color(0xFF181818),
                                  title: const Text('Delete Permanently?', style: TextStyle(color: Colors.white)),
                                  content: Text(
                                    'Are you sure you want to permanently delete "${item.serviceName}"? This cannot be undone.',
                                    style: const TextStyle(color: Color(0xFFB0B0B0)),
                                  ),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE74C3C), foregroundColor: Colors.white),
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Delete Forever'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true) {
                                await ref.read(vaultProvider.notifier).permanentlyDeleteItem(item.id);
                                if (context.mounted) {
                                  EncryToast.info(context, 'Permanently deleted', subtitle: item.serviceName);
                                }
                              }
                            },
                            icon: const Icon(Icons.delete_forever_rounded, color: Color(0xFFE74C3C), size: 18),
                            label: const Text('Delete', style: TextStyle(color: Color(0xFFE74C3C))),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSettingsView(BuildContext context, VaultState vaultState) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.settings_rounded, color: Color(0xFFD4AF37), size: 28),
                  SizedBox(width: 12),
                  Text(
                    'Settings',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Manage vault encryption, browser auto-fill extensions, and desktop integration.',
                style: TextStyle(fontSize: 13.5, color: Colors.grey[400]),
              ),
              const SizedBox(height: 28),

              _settingsSectionLabel('VAULT SECURITY'),
              const SizedBox(height: 10),
              _settingsCard(
                children: [
                  _settingsRow(
                    icon: Icons.key_rounded,
                    iconColor: const Color(0xFFD4AF37),
                    title: 'Change Master Password',
                    subtitle: 'Re-encrypt your vault with a fresh Argon2id (64 MiB) key & random salt',
                    actionLabel: 'Update',
                    isPrimary: true,
                    onTap: () => _showChangeMasterPasswordDialog(context),
                  ),
                  const Divider(color: Color(0xFF242424), height: 24),
                  _settingsRow(
                    icon: Icons.lock_outline_rounded,
                    iconColor: const Color(0xFF2ECC71),
                    title: 'Encrypted Vault Location',
                    subtitle: vaultState.filePath ?? 'Local .encry vault file',
                    actionLabel: 'Verify Path',
                    onTap: () => EncryToast.info(
                      context,
                      'Vault is encrypted on disk (Argon2id + AES-256-GCM)',
                      subtitle: vaultState.filePath ?? 'Local .encry file',
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),
              _settingsSectionLabel('BROWSER EXTENSION & AUTO-FILL'),
              const SizedBox(height: 10),
              _settingsCard(
                children: [
                  _settingsRow(
                    icon: Icons.extension_rounded,
                    iconColor: const Color(0xFF5DADE2),
                    title: 'Add Extension to Browsers',
                    subtitle: 'Auto-detect Chrome, Edge, Brave, Opera, Vivaldi & Firefox and install ENCRY',
                    actionLabel: 'Add Extension',
                    isPrimary: true,
                    onTap: () => _showAddExtensionDialog(context),
                  ),
                  const Divider(color: Color(0xFF242424), height: 24),
                  _settingsRow(
                    icon: Icons.vpn_key_rounded,
                    iconColor: const Color(0xFFD4AF37),
                    title: 'Copy Browser Pairing Token',
                    subtitle: 'Pair once — stored encrypted with non-extractable WebCrypto + Windows DPAPI',
                    actionLabel: 'Copy Token',
                    onTap: () async {
                      final token = await _browserBridge.getOrCreatePersistentToken();
                      await ClipboardService.copySecret(token);
                      if (context.mounted) {
                        EncryToast.show(
                          context,
                          title: 'Pairing token copied',
                          subtitle: 'Paste once into the ENCRY Browser Extension popup',
                        );
                      }
                    },
                  ),
                ],
              ),

              if (Platform.isWindows) ...[
                const SizedBox(height: 24),
                _settingsSectionLabel('DESKTOP INTEGRATION'),
                const SizedBox(height: 10),
                _settingsCard(
                  children: [
                    _settingsRow(
                      icon: Icons.desktop_windows_rounded,
                      iconColor: Colors.grey[300]!,
                      title: 'Desktop Shortcut',
                      subtitle: 'Create a quick-launch ENCRY shortcut on your Windows Desktop',
                      actionLabel: 'Create Shortcut',
                      onTap: () => _createDesktopShortcut(context),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _settingsSectionLabel(String label) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: Colors.grey[500],
      ),
    );
  }

  Widget _settingsCard({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF252525)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _settingsRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: iconColor, size: 21),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(color: Colors.grey[400], fontSize: 12.5),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        ElevatedButton(
          onPressed: onTap,
          style: ElevatedButton.styleFrom(
            backgroundColor: isPrimary ? const Color(0xFFD4AF37) : const Color(0xFF222222),
            foregroundColor: isPrimary ? Colors.black : Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: isPrimary ? BorderSide.none : const BorderSide(color: Color(0xFF333333)),
            ),
          ),
          child: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ),
      ],
    );
  }

  Future<void> _showAddExtensionDialog(BuildContext context) async {
    final browsers = await BrowserInstallerService.detectInstalledBrowsers();
    final prep = await BrowserInstallerService.prepareAndCopyExtensionPath(openFolder: false);
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161616),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF2A2A2A)),
        ),
        title: const Row(
          children: [
            Icon(Icons.extension_rounded, color: Color(0xFFD4AF37), size: 22),
            SizedBox(width: 10),
            Text('Add ENCRY Browser Extension', style: TextStyle(color: Colors.white, fontSize: 18)),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Browsers block apps from silently injecting extensions. ENCRY prepared your extension folder and copied its path to your clipboard:',
                style: TextStyle(color: Colors.grey[400], fontSize: 13),
              ),
              const SizedBox(height: 12),
              if (prep.extensionPath != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E0E0E),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF2B2B2B)),
                  ),
                  child: SelectableText(
                    prep.extensionPath!,
                    style: const TextStyle(color: Color(0xFF2ECC71), fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
              const SizedBox(height: 14),
              Text(
                'Detected Browsers (${browsers.length}) — click to copy extensions page URL:',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              if (browsers.isEmpty)
                Text('No supported browsers detected.', style: TextStyle(color: Colors.grey[500], fontSize: 12.5))
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 190),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: browsers.length,
                    itemBuilder: (_, i) {
                      final b = browsers[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          b.isChromium ? Icons.public_rounded : Icons.local_fire_department_rounded,
                          color: const Color(0xFFD4AF37),
                          size: 18,
                        ),
                        title: Text(b.name, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
                        subtitle: Text(b.extensionsUrl, style: TextStyle(color: Colors.grey[500], fontSize: 11.5)),
                        trailing: TextButton(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: b.extensionsUrl));
                            if (ctx.mounted) {
                              EncryToast.show(
                                ctx,
                                title: 'Copied ${b.extensionsUrl}',
                                subtitle: 'Paste into ${b.name} address bar',
                              );
                            }
                          },
                          child: const Text('Copy URL', style: TextStyle(color: Color(0xFFD4AF37), fontSize: 12)),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                '1. Open the browser URL above  •  2. Enable Developer mode  •  3. Click "Load unpacked" and paste the folder path.',
                style: TextStyle(color: Colors.grey[400], fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              final res = await BrowserInstallerService.prepareAndCopyExtensionPath(openFolder: true);
              if (ctx.mounted) {
                Navigator.pop(ctx);
                EncryToast.show(
                  context,
                  title: 'Extension folder ready & path copied',
                  subtitle: res.extensionPath ?? 'Paste into Load unpacked in your browser',
                );
              }
            },
            icon: const Icon(Icons.folder_open_rounded, size: 17),
            label: const Text('Copy Path & Open Folder'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD4AF37),
              foregroundColor: Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(BuildContext context, LayoutHints hints) {
    final vaultState = ref.watch(vaultProvider);

    if (_selectedSidebarIndex == 2) {
      final activeItems = (vaultState.vault?.items ?? []).where((i) => !i.isDeleted).toList();
      return _buildSecurityAuditView(activeItems);
    }

    if (_selectedSidebarIndex == 4) {
      return _buildTrashView(context);
    }
    
    if (_selectedSidebarIndex == 3) {
      return _buildSettingsView(context, vaultState);
    }

    // Default Vault view
    final items = ref.watch(filteredVaultItemsProvider);
    final sortOrder = ref.watch(vaultSortOrderProvider);
    final isFavoritesTab = _selectedSidebarIndex == 1;

    if (vaultState.vault == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final sortLabel = switch (sortOrder) {
      VaultSortOrder.aToZ => 'A–Z',
      VaultSortOrder.zToA => 'Z–A',
      VaultSortOrder.recent => 'Recent',
    };

    return Column(
      children: [
        // Top Bar
        Padding(
          padding: const EdgeInsets.all(24.0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (val) {
                    ref.read(vaultSearchQueryProvider.notifier).state = val;
                  },
                  decoration: InputDecoration(
                    hintText: isFavoritesTab ? 'Search favorites...' : 'Search vaults...',
                    prefixIcon: const Icon(Icons.search, color: Colors.grey),
                    fillColor: const Color(0xFF1E1E1E),
                    filled: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Tooltip(
                message: 'Refresh vault & sync browser bridge',
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () async {
                    await _startBrowserBridge();
                    if (mounted) {
                      EncryToast.show(
                        context,
                        title: 'Vault & Browser Bridge refreshed',
                        subtitle: '${items.length} active item${items.length == 1 ? '' : 's'} ready for sync',
                      );
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E1E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF2A2A2A)),
                    ),
                    child: const Icon(Icons.refresh_rounded, color: Color(0xFFD4AF37), size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              PopupMenuButton<VaultSortOrder>(
                tooltip: 'Sort items',
                color: const Color(0xFF1E1E1E),
                onSelected: (order) {
                  ref.read(vaultSortOrderProvider.notifier).state = order;
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: VaultSortOrder.aToZ, child: Text('Sort: A to Z')),
                  PopupMenuItem(value: VaultSortOrder.zToA, child: Text('Sort: Z to A')),
                  PopupMenuItem(value: VaultSortOrder.recent, child: Text('Sort: Recent')),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1E1E),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF2A2A2A)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sort_by_alpha, color: Color(0xFFD4AF37), size: 18),
                      if (!hints.isMobile) ...[
                        const SizedBox(width: 8),
                        Text(sortLabel, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () => _showNewItemModal(context, ref),
                icon: const Icon(Icons.add),
                label: hints.isMobile ? const Text('New') : const Text('New Item'),
                style: ElevatedButton.styleFrom(
                  padding: hints.isMobile ? const EdgeInsets.all(12) : const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                ),
              ),
            ],
          ),
        ),
        // Content Grid
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isFavoritesTab ? Icons.star_outline_rounded : Icons.lock_open_rounded,
                        size: 48,
                        color: const Color(0xFF555555),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isFavoritesTab
                            ? 'No favorite items yet.\nTap the star on any item to add it here.'
                            : 'No items found.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(24).copyWith(top: 0),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: hints.crossAxisCount,
                    mainAxisExtent: 170, // Fixed height avoids RenderFlex overflows
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _VaultItemCard(item: item);
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final vaultState = ref.watch(vaultProvider);
    
    if (vaultState.vault == null) {
      return const InitScreen();
    }

    return Listener(
      onPointerDown: (_) => _resetInactivityTimer(),
      onPointerMove: (_) => _resetInactivityTimer(),
      child: ResponsiveLayoutWrapper(
        sidebarBuilder: (context) => _buildSidebar(context, vaultState.vault!.name),
        navigationRailBuilder: _buildNavigationRail,
        bottomNavigationBarBuilder: _buildBottomNavigationBar,
        contentBuilder: _buildMainContent,
      ),
    );
  }
}

class _VaultItemCard extends ConsumerStatefulWidget {
  final VaultItem item;
  const _VaultItemCard({required this.item});

  @override
  ConsumerState<_VaultItemCard> createState() => _VaultItemCardState();
}

class _VaultItemCardState extends ConsumerState<_VaultItemCard> {
  bool _isPasswordVisible = false;
  bool _isHovering = false;
  bool _isFocused = false;
  bool _attemptedIconFetch = false;

  @override
  void initState() {
    super.initState();
    _maybeCacheIcon();
  }

  @override
  void didUpdateWidget(covariant _VaultItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.domain != widget.item.domain) {
      _attemptedIconFetch = false;
      _maybeCacheIcon();
    }
  }

  Future<void> _maybeCacheIcon() async {
    if (_attemptedIconFetch) return;
    if (widget.item.iconBase64 != null && widget.item.iconBase64!.isNotEmpty) return;
    final domain = widget.item.domain.trim();
    if (domain.isEmpty) return;

    _attemptedIconFetch = true;
    final fetched = await FaviconService.fetchIconBase64(domain);
    if (fetched != null && mounted) {
      await ref.read(vaultProvider.notifier).addOrUpdateItem(
            widget.item.copyWith(iconBase64: fetched),
          );
    }
  }

  void _copyToClipboard(BuildContext context, String text, String label) {
    ClipboardService.copySecret(text);
    EncryToast.show(
      context,
      title: '$label copied',
      subtitle: 'Auto-clears from clipboard in 25s',
    );
  }

  void _editItem() {
    showDialog(
      context: context,
      builder: (context) => NewItemModal(existingItem: widget.item),
    );
  }

  Widget _buildLogo() {
    final iconData = widget.item.iconBase64;
    if (iconData != null && iconData.isNotEmpty) {
      try {
        final bytes = base64Decode(iconData);
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildMonogramLogo(),
        );
      } catch (_) {
        // Corrupted cached icon falls back cleanly to local monogram.
      }
    }
    return _buildMonogramLogo();
  }

  Widget _buildMonogramLogo() {
    final name = widget.item.serviceName.trim();
    final firstLetter = name.isNotEmpty ? name[0].toUpperCase() : '?';
    const palette = [
      Color(0xFFD4AF37),
      Color(0xFF3498DB),
      Color(0xFF2ECC71),
      Color(0xFF9B59B6),
      Color(0xFFE67E22),
      Color(0xFF1ABC9C),
    ];
    final color = palette[name.hashCode.abs() % palette.length];
    return Container(
      color: color.withValues(alpha: 0.16),
      child: Center(
        child: Text(
          firstLetter,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _isHovering || _isFocused;
    final goldAccent = const Color(0xFFD4AF37);
    
    return FocusableActionDetector(
      onShowFocusHighlight: (hasFocus) => setState(() => _isFocused = hasFocus),
      onShowHoverHighlight: (hasHover) => setState(() => _isHovering = hasHover),
      actions: {
        ActivateIntent: CallbackAction<Intent>(
          onInvoke: (intent) {
            _editItem();
            return null;
          },
        ),
      },
      mouseCursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        transform: Matrix4.identity()..scale(active ? 1.02 : 1.0),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF242424) : const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isFocused ? goldAccent : (active ? const Color(0xFF3A3A3A) : const Color(0xFF2A2A2A)),
            width: _isFocused ? 2.5 : 1.0,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.5),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  )
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  )
                ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _editItem,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            )
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: _buildLogo(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.item.serviceName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (widget.item.username.isNotEmpty) widget.item.username,
                                if (widget.item.phone.isNotEmpty) widget.item.phone,
                              ].join(' • '),
                              style: const TextStyle(color: Colors.grey, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (widget.item.notes.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                widget.item.notes,
                                style: const TextStyle(color: Color(0xFF7A7A7A), fontSize: 11),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: IconButton(
                          icon: Icon(
                            widget.item.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
                            color: widget.item.isFavorite ? goldAccent : Colors.grey,
                            size: 21,
                          ),
                          tooltip: widget.item.isFavorite ? 'Remove from favorites' : 'Add to favorites',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () async {
                            try {
                              final wasFav = widget.item.isFavorite;
                              await ref.read(vaultProvider.notifier).toggleFavorite(widget.item.id);
                              if (context.mounted) {
                                EncryToast.info(
                                  context,
                                  wasFav ? 'Removed from Favorites' : 'Added to Favorites',
                                  subtitle: widget.item.serviceName,
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                EncryToast.error(context, 'Action failed', subtitle: friendlyErrorMessage(e));
                              }
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.grey, size: 20),
                          tooltip: 'Delete item',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                backgroundColor: const Color(0xFF181818),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: const BorderSide(color: Color(0xFF2A2A2A)),
                                ),
                                title: Text('Delete ${widget.item.serviceName}?', style: const TextStyle(color: Colors.white)),
                                content: const Text(
                                  'Are you sure you want to delete this password? It will be kept in Trash for 30 days before permanent deletion.',
                                  style: TextStyle(color: Color(0xFFB0B0B0)),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFE74C3C),
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Delete'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true) return;
                            try {
                              await ref.read(vaultProvider.notifier).deleteItem(widget.item.id);
                              if (context.mounted) {
                                EncryToast.info(
                                  context,
                                  'Moved to Trash (30d backup)',
                                  subtitle: widget.item.serviceName,
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                EncryToast.error(context, 'Delete failed', subtitle: friendlyErrorMessage(e));
                              }
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF121212),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF2A2A2A)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _isPasswordVisible ? widget.item.password : '••••••••••••',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: _isPasswordVisible ? 14 : 18,
                              letterSpacing: _isPasswordVisible ? 1 : 4,
                              fontFamily: 'monospace',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Tooltip(
                            message: _isPasswordVisible ? 'Hide password' : 'Show password',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  _isPasswordVisible ? Icons.visibility_off : Icons.visibility,
                                  color: Colors.grey,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Tooltip(
                            message: 'Copy password',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _copyToClipboard(context, widget.item.password, 'Password'),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.copy, color: Colors.grey, size: 18),
                              ),
                            ),
                          ),
                        ),
                      ],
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
