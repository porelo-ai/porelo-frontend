import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show SecretServiceStore, SecretStore, SecretStoreFailed;

import 'device_key.dart';

/// This device's keys in the platform's keystore: on Linux the Secret Service's default collection, which unlocks at
/// login, on macOS the login keychain.
///
/// One entry per node, holding the keyslot id and the share. **Nothing else keeps the share**: not
/// the settings, not a file, not an operation record.
///
/// **On Linux the keyring is asked over the session bus without holding the window up**: libsecret, which
/// [FlutterSecureStorage] calls there, waits on the thread the window draws and takes clicks on.
class PlatformDeviceKeyStore implements DeviceKeyStore {
  /// Constructor, optionally with the storage to use instead of the platform's, and the way to [keyring], opened anew
  /// for each use, instead of the one Linux has; null where the platform is asked through [FlutterSecureStorage].
  PlatformDeviceKeyStore({FlutterSecureStorage? storage, SecretStore Function()? keyring})
    : _storage = storage ?? platformStorage,
      _keyring = keyring ?? (storage == null && Platform.isLinux ? SecretServiceStore.new : null);

  /// The platform's own storage. On macOS the login keychain: the data protection keychain, the plugin's default,
  /// needs an entitlement only a developer account gives.
  @visibleForTesting
  static const platformStorage = FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));

  final FlutterSecureStorage _storage;
  final SecretStore Function()? _keyring;

  /// The reads still out: a keyring nobody has opened yet is asked, and puts up its own question, only once. One from
  /// before a write answers for before it, so it is not shared after it.
  final _reading = <String, Future<DeviceKey?>>{};

  @override
  KeyslotStorage get storage => storageHere;

  static String _entry(String node) => 'porelo-device-key:$node';

  @override
  Future<DeviceKey?> read(String node) {
    if (_reading[node] case final out?) return out;
    late final Future<DeviceKey?> asked;
    return _reading[node] = asked = _read(node).whenComplete(() {
      if (identical(_reading[node], asked)) _reading.remove(node);
    });
  }

  Future<DeviceKey?> _read(String node) async {
    final entry = _entry(node);
    final stored = await _guarded(() => _storage.read(key: entry), (keyring) => keyring.read(entry));
    if (stored == null) return null;
    try {
      final map = jsonDecode(stored) as Map<String, Object?>;
      final slot = map['slot'];
      final share = map['share'];
      if (slot is! String || share is! String || share.isEmpty) return null;
      return DeviceKey(slot: slot, share: share);
    } on Object {
      // Not something this wrote. Treated as no key, so enrolling again replaces it.
      return null;
    }
  }

  @override
  Future<void> write(String node, DeviceKey key) {
    _reading.remove(node);
    final entry = _entry(node);
    final value = jsonEncode(<String, String>{'slot': key.slot, 'share': key.share});
    return _guarded(() => _storage.write(key: entry, value: value), (keyring) => keyring.write(entry, value));
  }

  @override
  Future<void> delete(String node) {
    _reading.remove(node);
    return _guarded(() => _storage.delete(key: _entry(node)), (keyring) => keyring.remove(_entry(node)));
  }

  /// Asks the keyring where there is one, else the platform, and says a failure of either **without** anything that was
  /// being written: a platform message can quote its arguments, and one of them is the share.
  Future<T> _guarded<T>(Future<T> Function() platform, Future<T> Function(SecretStore keyring) ofTheKeyring) async {
    final open = _keyring;
    try {
      if (open == null) return await platform();
      final keyring = open();
      try {
        return await ofTheKeyring(keyring);
      } finally {
        await keyring.close();
      }
    } on PlatformException catch (ex) {
      throw DeviceKeyStoreFailed(ex.code);
    } on SecretStoreFailed catch (ex) {
      throw DeviceKeyStoreFailed(ex.message);
    } on SocketException {
      throw const DeviceKeyStoreFailed('the session bus cannot be reached');
    }
  }
}
