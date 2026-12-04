import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import '../models/vault.dart';
import '../models/vault_item.dart';
import '../services/crypto_service.dart';
import '../services/secure_memory.dart';
import '../services/vault_storage_service.dart';

class VaultState {
  final Vault? vault;
  final String? filePath;
  final encrypt.Key? masterKey;
  final Uint8List? salt;

  VaultState({this.vault, this.filePath, this.masterKey, this.salt});

  VaultState copyWith({
    Vault? vault,
    String? filePath,
    encrypt.Key? masterKey,
    Uint8List? salt,
  }) {
    return VaultState(
      vault: vault ?? this.vault,
      filePath: filePath ?? this.filePath,
      masterKey: masterKey ?? this.masterKey,
      salt: salt ?? this.salt,
    );
  }
}

class VaultNotifier extends StateNotifier<VaultState> {
  VaultNotifier() : super(VaultState());

  static const int trashRetentionDays = 30;
  SecureMemoryBuffer? _lockedKeyBuffer;
  SecureMemoryBuffer? _lockedSaltBuffer;

  void _lockActiveKeyInNativeMemory(encrypt.Key key, Uint8List salt) {
    _lockedKeyBuffer?.dispose();
    _lockedSaltBuffer?.dispose();
    _lockedKeyBuffer = SecureMemoryBuffer.fromBytes(key.bytes);
    _lockedSaltBuffer = SecureMemoryBuffer.fromBytes(salt);
  }

  List<VaultItem> _purgeExpiredTrash(List<VaultItem> items) {
    final now = DateTime.now();
    return items.where((item) {
      if (item.deletedAt == null) return true;
      return now.difference(item.deletedAt!).inDays < trashRetentionDays;
    }).toList();
  }

  Future<void> loadVaultWithPassword(String path, String masterPassword) async {
    final opened = await VaultStorageService.openVaultWithPassword(path, masterPassword);
    final purgedItems = _purgeExpiredTrash(opened.vault.items);
    final vault = purgedItems.length == opened.vault.items.length
        ? opened.vault
        : opened.vault.copyWith(items: purgedItems);

    if (purgedItems.length != opened.vault.items.length) {
      await VaultStorageService.saveVaultV2(vault, path, opened.key, opened.salt);
    }

    _lockActiveKeyInNativeMemory(opened.key, opened.salt);
    state = VaultState(
      vault: vault,
      filePath: path,
      masterKey: opened.key,
      salt: opened.salt,
    );
  }

  Future<void> createVaultWithPassword(String path, String name, String masterPassword) async {
    final salt = CryptoService.generateSalt(16);
    final key = await CryptoService.deriveKeyArgon2id(masterPassword, salt);
    final vault = Vault(name: name, items: []);
    await VaultStorageService.saveVaultV2(vault, path, key, salt);
    _lockActiveKeyInNativeMemory(key, salt);
    state = VaultState(
      vault: vault,
      filePath: path,
      masterKey: key,
      salt: salt,
    );
  }

  Future<void> _persistVault(Vault updatedVault) async {
    if (state.filePath == null || state.masterKey == null) return;
    if (state.salt != null) {
      await VaultStorageService.saveVaultV2(
        updatedVault,
        state.filePath!,
        state.masterKey!,
        state.salt!,
      );
    } else {
      await VaultStorageService.saveVault(
        updatedVault,
        state.filePath!,
        state.masterKey!,
      );
    }
    state = state.copyWith(vault: updatedVault);
  }

  Future<void> addOrUpdateItem(VaultItem item) async {
    if (state.vault == null || state.filePath == null || state.masterKey == null) return;

    final currentItems = List<VaultItem>.from(state.vault!.items);
    final index = currentItems.indexWhere((i) => i.id == item.id);

    if (index >= 0) {
      currentItems[index] = item;
    } else {
      currentItems.add(item);
    }

    await _persistVault(state.vault!.copyWith(items: currentItems));
  }

  Future<void> toggleFavorite(String id) async {
    if (state.vault == null || state.filePath == null || state.masterKey == null) return;

    final currentItems = state.vault!.items.map((item) {
      if (item.id == id) {
        return item.copyWith(isFavorite: !item.isFavorite);
      }
      return item;
    }).toList();

    await _persistVault(state.vault!.copyWith(items: currentItems));
  }

  /// Soft-deletes an item to Trash (30-day encrypted backup).
  Future<void> deleteItem(String id) async {
    if (state.vault == null || state.filePath == null || state.masterKey == null) return;

    final currentItems = state.vault!.items.map((item) {
      if (item.id == id) {
        return item.copyWith(deletedAt: DateTime.now());
      }
      return item;
    }).toList();
    await _persistVault(state.vault!.copyWith(items: _purgeExpiredTrash(currentItems)));
  }

  /// Restores a deleted item from Trash back into the active vault.
  Future<void> restoreItem(String id) async {
    if (state.vault == null || state.filePath == null || state.masterKey == null) return;

    final currentItems = state.vault!.items.map((item) {
      if (item.id == id) {
        return item.copyWith(clearDeletedAt: true);
      }
      return item;
    }).toList();
    await _persistVault(state.vault!.copyWith(items: currentItems));
  }

  /// Permanently removes an item from Trash.
  Future<void> permanentlyDeleteItem(String id) async {
    if (state.vault == null || state.filePath == null || state.masterKey == null) return;

    final currentItems = List<VaultItem>.from(state.vault!.items)..removeWhere((i) => i.id == id);
    await _persistVault(state.vault!.copyWith(items: currentItems));
  }

  /// Verifies the current master password against the vault on disk, then
  /// re-encrypts with a fresh random salt + Argon2id key for [newPassword].
  Future<void> changeMasterPassword(String currentPassword, String newPassword) async {
    if (state.vault == null || state.filePath == null) {
      throw Exception('No active vault.');
    }
    // Verify old password by decrypting the stored vault file.
    await VaultStorageService.openVaultWithPassword(state.filePath!, currentPassword);

    final newSalt = CryptoService.generateSalt(16);
    final newKey = await CryptoService.deriveKeyArgon2id(newPassword, newSalt);
    await VaultStorageService.saveVaultV2(state.vault!, state.filePath!, newKey, newSalt);
    _lockActiveKeyInNativeMemory(newKey, newSalt);

    state = state.copyWith(masterKey: newKey, salt: newSalt);
  }

  void lockVault() {
    // Zero-fill key & salt byte buffers and wipe native VirtualLock'd RAM.
    try {
      state.masterKey?.bytes.fillRange(0, state.masterKey!.bytes.length, 0);
      state.salt?.fillRange(0, state.salt!.length, 0);
    } catch (_) {
      // Ignore if buffer is unmodifiable.
    }
    _lockedKeyBuffer?.dispose();
    _lockedSaltBuffer?.dispose();
    _lockedKeyBuffer = null;
    _lockedSaltBuffer = null;
    state = VaultState();
  }
}

final vaultProvider = StateNotifierProvider<VaultNotifier, VaultState>((ref) {
  return VaultNotifier();
});

enum VaultSortOrder { aToZ, zToA, recent }

final vaultSearchQueryProvider = StateProvider<String>((ref) => '');
final vaultFavoritesOnlyProvider = StateProvider<bool>((ref) => false);
final vaultSortOrderProvider = StateProvider<VaultSortOrder>((ref) => VaultSortOrder.aToZ);

final filteredVaultItemsProvider = Provider<List<VaultItem>>((ref) {
  final vaultState = ref.watch(vaultProvider);
  final searchQuery = ref.watch(vaultSearchQueryProvider).toLowerCase();
  final favoritesOnly = ref.watch(vaultFavoritesOnlyProvider);
  final sortOrder = ref.watch(vaultSortOrderProvider);

  if (vaultState.vault == null) return [];

  var items = vaultState.vault!.items.where((item) {
    if (item.isDeleted) return false;
    if (favoritesOnly && !item.isFavorite) return false;
    if (searchQuery.isEmpty) return true;
    return item.serviceName.toLowerCase().contains(searchQuery) ||
        item.domain.toLowerCase().contains(searchQuery) ||
        item.username.toLowerCase().contains(searchQuery) ||
        item.phone.toLowerCase().contains(searchQuery) ||
        item.notes.toLowerCase().contains(searchQuery);
  }).toList();

  switch (sortOrder) {
    case VaultSortOrder.aToZ:
      items.sort((a, b) => a.serviceName.toLowerCase().compareTo(b.serviceName.toLowerCase()));
      break;
    case VaultSortOrder.zToA:
      items.sort((a, b) => b.serviceName.toLowerCase().compareTo(a.serviceName.toLowerCase()));
      break;
    case VaultSortOrder.recent:
      items = items.reversed.toList();
      break;
  }

  return items;
});

final trashItemsProvider = Provider<List<VaultItem>>((ref) {
  final vaultState = ref.watch(vaultProvider);
  if (vaultState.vault == null) return [];

  final deleted = vaultState.vault!.items.where((item) => item.isDeleted).toList();
  deleted.sort((a, b) => (b.deletedAt ?? DateTime(0)).compareTo(a.deletedAt ?? DateTime(0)));
  return deleted;
});
