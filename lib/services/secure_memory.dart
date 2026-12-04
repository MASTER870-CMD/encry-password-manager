import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';

typedef _VirtualLockNative = Int32 Function(Pointer<Void> lpAddress, IntPtr dwSize);
typedef _VirtualLockDart = int Function(Pointer<Void> lpAddress, int dwSize);

typedef _VirtualUnlockNative = Int32 Function(Pointer<Void> lpAddress, IntPtr dwSize);
typedef _VirtualUnlockDart = int Function(Pointer<Void> lpAddress, int dwSize);

typedef _RtlZeroMemoryNative = Void Function(Pointer<Void> destination, IntPtr length);
typedef _RtlZeroMemoryDart = void Function(Pointer<Void> destination, int length);

typedef _LocalFreeNative = Pointer<Void> Function(Pointer<Void> hMem);
typedef _LocalFreeDart = Pointer<Void> Function(Pointer<Void> hMem);

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;
  external Pointer<Uint8> pbData;
}

typedef _CryptProtectDataNative = Int32 Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Utf16> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  Uint32 dwFlags,
  Pointer<_DataBlob> pDataOut,
);
typedef _CryptProtectDataDart = int Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Utf16> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  int dwFlags,
  Pointer<_DataBlob> pDataOut,
);

typedef _CryptUnprotectDataNative = Int32 Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Pointer<Utf16>> ppszDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  Uint32 dwFlags,
  Pointer<_DataBlob> pDataOut,
);
typedef _CryptUnprotectDataDart = int Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Pointer<Utf16>> ppszDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  int dwFlags,
  Pointer<_DataBlob> pDataOut,
);

class _Win32SecurityBindings {
  static final DynamicLibrary? _kernel32 =
      Platform.isWindows ? DynamicLibrary.open('kernel32.dll') : null;
  static final DynamicLibrary? _crypt32 =
      Platform.isWindows ? DynamicLibrary.open('crypt32.dll') : null;

  static final _VirtualLockDart? virtualLock = _kernel32
      ?.lookupFunction<_VirtualLockNative, _VirtualLockDart>('VirtualLock');
  static final _VirtualUnlockDart? virtualUnlock = _kernel32
      ?.lookupFunction<_VirtualUnlockNative, _VirtualUnlockDart>('VirtualUnlock');
  static final _RtlZeroMemoryDart? rtlZeroMemory = _kernel32
      ?.lookupFunction<_RtlZeroMemoryNative, _RtlZeroMemoryDart>('RtlZeroMemory');
  static final _LocalFreeDart? localFree =
      _kernel32?.lookupFunction<_LocalFreeNative, _LocalFreeDart>('LocalFree');

  static final _CryptProtectDataDart? cryptProtectData = _crypt32
      ?.lookupFunction<_CryptProtectDataNative, _CryptProtectDataDart>('CryptProtectData');
  static final _CryptUnprotectDataDart? cryptUnprotectData = _crypt32
      ?.lookupFunction<_CryptUnprotectDataNative, _CryptUnprotectDataDart>('CryptUnprotectData');
}

/// Holds sensitive key material in native memory locked against disk paging
/// (`VirtualLock` on Windows) and wiped with `RtlZeroMemory` on [dispose].
class SecureMemoryBuffer {
  Pointer<Uint8>? _ptr;
  final int length;
  bool _locked = false;
  bool _disposed = false;

  SecureMemoryBuffer.fromBytes(Uint8List source) : length = source.length {
    if (length == 0) return;
    final ptr = calloc<Uint8>(length);
    ptr.asTypedList(length).setAll(0, source);
    if (Platform.isWindows && _Win32SecurityBindings.virtualLock != null) {
      _locked = _Win32SecurityBindings.virtualLock!(ptr.cast<Void>(), length) != 0;
    }
    _ptr = ptr;
  }

  bool get isLocked => _locked;
  bool get isDisposed => _disposed;

  /// Returns a fresh copy of the protected bytes.
  Uint8List toBytes() {
    if (_disposed || _ptr == null || length == 0) {
      return Uint8List(0);
    }
    return Uint8List.fromList(_ptr!.asTypedList(length));
  }

  /// Zeroes native memory with `RtlZeroMemory`, unlocks pages, and frees buffer.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final ptr = _ptr;
    _ptr = null;
    if (ptr == null || length == 0) return;

    if (Platform.isWindows && _Win32SecurityBindings.rtlZeroMemory != null) {
      _Win32SecurityBindings.rtlZeroMemory!(ptr.cast<Void>(), length);
    } else {
      ptr.asTypedList(length).fillRange(0, length, 0);
    }

    if (_locked && Platform.isWindows && _Win32SecurityBindings.virtualUnlock != null) {
      _Win32SecurityBindings.virtualUnlock!(ptr.cast<Void>(), length);
      _locked = false;
    }
    calloc.free(ptr);
  }
}

/// Windows DPAPI (`CryptProtectData` / `CryptUnprotectData`) helper for binding
/// local secrets (like the browser bridge pairing token) to the current OS user/TPM.
class WindowsDpapi {
  static const int _cryptProtectUiForbidden = 0x1;
  static const String _prefix = 'dpapi:';

  static String protectString(String plaintext) {
    if (!Platform.isWindows || _Win32SecurityBindings.cryptProtectData == null) {
      return plaintext;
    }

    final inputBytes = Uint8List.fromList(utf8.encode(plaintext));
    final inBuf = calloc<Uint8>(inputBytes.length);
    inBuf.asTypedList(inputBytes.length).setAll(0, inputBytes);

    final dataIn = calloc<_DataBlob>()
      ..ref.cbData = inputBytes.length
      ..ref.pbData = inBuf;
    final dataOut = calloc<_DataBlob>();

    try {
      final ok = _Win32SecurityBindings.cryptProtectData!(
        dataIn,
        nullptr,
        nullptr,
        nullptr,
        nullptr,
        _cryptProtectUiForbidden,
        dataOut,
      );
      if (ok == 0 || dataOut.ref.pbData == nullptr) {
        return plaintext;
      }
      final protectedBytes = Uint8List.fromList(
        dataOut.ref.pbData.asTypedList(dataOut.ref.cbData),
      );
      return '$_prefix${base64Encode(protectedBytes)}';
    } finally {
      _Win32SecurityBindings.rtlZeroMemory?.call(inBuf.cast<Void>(), inputBytes.length);
      calloc.free(inBuf);
      calloc.free(dataIn);
      if (dataOut.ref.pbData != nullptr) {
        _Win32SecurityBindings.localFree?.call(dataOut.ref.pbData.cast<Void>());
      }
      calloc.free(dataOut);
    }
  }

  static String unprotectString(String stored) {
    if (!stored.startsWith(_prefix)) return stored;
    if (!Platform.isWindows || _Win32SecurityBindings.cryptUnprotectData == null) {
      return '';
    }

    final rawBytes = Uint8List.fromList(base64Decode(stored.substring(_prefix.length)));
    final inBuf = calloc<Uint8>(rawBytes.length);
    inBuf.asTypedList(rawBytes.length).setAll(0, rawBytes);

    final dataIn = calloc<_DataBlob>()
      ..ref.cbData = rawBytes.length
      ..ref.pbData = inBuf;
    final dataOut = calloc<_DataBlob>();

    try {
      final ok = _Win32SecurityBindings.cryptUnprotectData!(
        dataIn,
        nullptr,
        nullptr,
        nullptr,
        nullptr,
        _cryptProtectUiForbidden,
        dataOut,
      );
      if (ok == 0 || dataOut.ref.pbData == nullptr) {
        return '';
      }
      final plainBytes = dataOut.ref.pbData.asTypedList(dataOut.ref.cbData);
      return utf8.decode(plainBytes);
    } finally {
      calloc.free(inBuf);
      calloc.free(dataIn);
      if (dataOut.ref.pbData != nullptr) {
        _Win32SecurityBindings.rtlZeroMemory?.call(
          dataOut.ref.pbData.cast<Void>(),
          dataOut.ref.cbData,
        );
        _Win32SecurityBindings.localFree?.call(dataOut.ref.pbData.cast<Void>());
      }
      calloc.free(dataOut);
    }
  }
}
