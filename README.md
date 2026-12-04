<div align="center">
  <img src="assets/images/app_logo.png" alt="ENCRY Password Manager Logo" width="110" />
  <h1>ENCRY Password Manager</h1>
  <p><strong>Offline-First, Zero-Cloud Encrypted Password Manager for Windows &amp; macOS</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Encryption-AES--256--GCM-2ECC71?style=for-the-badge" alt="AES-256-GCM" />
    <img src="https://img.shields.io/badge/KDF-Argon2id%20(64%20MiB)-D4AF37?style=for-the-badge" alt="Argon2id" />
    <img src="https://img.shields.io/badge/Built%20With-Flutter%20%26%20Dart-02569B?style=for-the-badge&logo=flutter" alt="Flutter" />
    <img src="https://img.shields.io/badge/License-Personal%20Free%20%7C%20Commercial%20Paid-white?style=for-the-badge" alt="License" />
  </p>
</div>

---

## Overview

**ENCRY Password Manager** is a fast, modern, **100% offline-first** password manager built with Flutter. Your credentials live in a single portable `.encry` vault file on your own drive—no cloud accounts, no subscriptions, and no telemetry.

Designed and built by **Shashank Gowda NB**.

---

## Screenshots

| Unlock Vault | Vault Dashboard |
| :---: | :---: |
| ![Unlock Vault](docs/screenshots/unlock.png) | ![Vault Dashboard](docs/screenshots/dashboard.png) |

| Security Audit | Vault Security Status |
| :---: | :---: |
| ![Security Audit](docs/screenshots/security_audit.png) | ![Vault Security Status](docs/screenshots/security_status.png) |

| Settings & Desktop Shortcut |
| :---: |
| <img src="docs/screenshots/settings.png" width="600" alt="Settings" /> |

---

## Key Features

- **Authenticated Vault Encryption (`AES-256-GCM`)**: Every `.encry` vault is encrypted with AES-256 in GCM mode, automatically rejecting any tampered or corrupted files.
- **Memory-Hard Key Derivation (`Argon2id`)**: Derives a 256-bit key using **Argon2id (64 MiB memory, 3 iterations, 4 lanes)** and a unique random 16-byte per-vault salt in a background isolate.
- **Native Windows Memory & Token Protection**: Locks active key bytes in physical RAM with **`VirtualLock`** (anti-swap), wipes them with **`RtlZeroMemory`** on lock, and binds the local pairing token with **Windows DPAPI (`CryptProtectData`)**.
- **Encrypted Embedded Assets**: App logo and siren audio are AES-256-GCM encrypted inside the compiled binary with zero plain `.png` or `.mp3` files on disk.
- **Browser Extension & Multi-Browser Installer**: Pair once forever using a **non-extractable WebCrypto `CryptoKey`** in IndexedDB and an encrypted offline cache—works even when the desktop app is closed. Settings auto-detects Chrome, Edge, Brave, Opera, Vivaldi, and Firefox for fast setup.
- **Cryptographic Password Generator**: Combines OS `Random.secure()` with **HMAC-SHA512 whitening** and **unbiased rejection sampling** (zero modulo bias), supporting 8–64 characters, ambiguous-character exclusion, and live entropy readout (bits).
- **Offline-Ready Service Icons & 30-Day Trash**: Automatically fetches service icons once when online and stores them encrypted inside your `.encry` vault; deleted items stay recoverable for 30 days before permanent purge.
- **Active Defense**:
  - **25-second clipboard auto-clear** after copying any password
  - **5-minute inactivity auto-lock**
  - **Continuous anti-mute intruder siren** (3+ wrong attempts force-unmute to 100% continuously until lockout ends)
  - **Atomic vault writes** (`.tmp` + flush + rename) to prevent file corruption

---

## Security Architecture

| Layer | Implementation |
| :--- | :--- |
| **Symmetric Cipher** | `AES-256-GCM` with random 96-bit IV per save |
| **Key Derivation (v3)** | `Argon2id` (64 MiB memory, 3 iterations, 4 lanes, 16-byte random salt) |
| **Native RAM Guard** | Windows `VirtualLock` (anti-pagefile swap) + `RtlZeroMemory` on lock |
| **Extension Security** | Non-extractable WebCrypto `CryptoKey` + PBKDF2-SHA256 (310k) + AES-256-GCM cache + Windows DPAPI |
| **Password Generator** | `Random.secure()` + `HMAC-SHA512` whitening + rejection sampling + Fisher-Yates shuffle |
| **File Integrity** | GCM authentication tag + atomic `.tmp` write-and-rename |
| **Legacy Compatibility** | Auto-upgrades v1 (`AES-CBC`) and v2 (`PBKDF2`) `.encry` vaults to v3 (`Argon2id`) on unlock |

---

## How to Use (For End Users)

### 1. Install on Windows
1. Download and run **`ENCRY_Password_Manager_Setup.exe`** (from Releases or `build/installer/`).
2. If Windows SmartScreen appears, click **More info → Run anyway**.
3. Choose your install directory (default: `Program Files\ENCRY Password Manager`) and keep **Create a desktop shortcut** checked.

### 2. Create Your First Vault
1. Open **ENCRY Password Manager** from your Desktop or Start Menu.
2. Click **Create New Vault**, enter a **Vault Name** and a strong **Master Password**.
3. Save your `.encry` file (defaults to `Documents\ENCRY Vaults` so app updates or uninstalls never touch your passwords).

> **Important:** ENCRY has zero backdoors and never stores your master password. If you forget your master password, your `.encry` file cannot be decrypted.

### 3. Manage Passwords
- **Add / Edit**: Click **+ New Item** (or click any card to edit).
- **Copy Safely**: Click the copy icon—your password is copied and automatically wiped from the clipboard after **25 seconds**.
- **Generate Strong Passwords**: Click **Generate Password** in the sidebar to create high-entropy passwords up to 64 characters.
- **Check Vault Health**: Open **Security Audit** to spot weak or reused passwords, or click **Profile Status** for live encryption details.

---

## Developer Setup

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.11.4` Dart SDK)
- Windows 10/11 with Visual Studio C++ Desktop workload (for Windows builds)
- *(Optional)* [Inno Setup 6](https://jrsoftware.org/isinfo.php) to compile the Windows installer

### Run & Test Locally
```bash
git clone https://github.com/MASTER870-CMD/encry-password-manager.git
cd encry-password-manager
flutter pub get
flutter test
flutter run -d windows
```

### Build Windows Release & Installer
```bash
flutter build windows --release
"C:\Program Files (x86)\Inno Setup 6\ISCC.exe" "installer\encry_setup.iss"
```
The compiled installer is output to `build/installer/ENCRY_Password_Manager_Setup.exe`.

---

## Project Structure

```text
lib/
├── main.dart                          # App entry point & global friendly crash handler
├── models/
│   ├── vault.dart                     # Vault model & metadata
│   └── vault_item.dart                # VaultItem model (with isFavorite & offline iconBase64)
├── providers/
│   └── vault_provider.dart            # Riverpod state, search, favorites & A–Z/Z–A/Recent sorting
├── screens/
│   ├── init_screen.dart               # Vault creation, unlock & brute-force cooldown
│   └── dashboard_screen.dart          # Responsive vault dashboard, Security Audit & Settings
├── services/
│   ├── crypto_service.dart            # PBKDF2-HMAC-SHA256 + AES-256-GCM + v1 migration
│   ├── vault_storage_service.dart     # Atomic .encry file read/write & Documents\ENCRY Vaults
│   ├── password_generator_service.dart# HMAC-SHA512 whitened CSPRNG password generator
│   ├── favicon_service.dart           # One-time favicon fetcher for offline caching
│   └── clipboard_service.dart         # 25-second clipboard auto-clear
├── theme/
│   └── app_theme.dart                 # Dark gold & charcoal theme
└── widgets/
    ├── encry_toast.dart               # Animated floating toast notifications
    ├── error_screen.dart              # Friendly "Something went wrong" crash screen
    ├── new_item_modal.dart            # Add / edit vault item dialog
    └── password_generator_dialog.dart # Interactive password generator UI
```

---

## Author & License

Created by **Shashank Gowda NB**.

- **Personal / Non-Commercial Use**: **100% Free** for individuals.
- **Company / Commercial / Enterprise Use**: **Paid Commercial License Required** — any company, organization, or commercial product using or redistributing this software must obtain a paid license from **Shashank Gowda NB** via [GitHub](https://github.com/MASTER870-CMD/encry-password-manager).

See [LICENSE](LICENSE) for full terms. Copyright and attribution notices must be preserved in all copies.
