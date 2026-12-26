import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/keystore.dart';
import 'package:porelo_host/porelo_host.dart' show SecretStore, SecretStoreFailed;

/// A keystore that refuses, and quotes what it was given the way a platform message can.
class _Refusing implements FlutterSecureStorage {
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw PlatformException(code: 'no secret service', message: 'could not store $value');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A keyring that keeps what it is given, and refuses or keeps silent where told.
class _Keyring implements SecretStore {
  final kept = <String, String>{};
  Future<void>? answersAfter;
  String? refuses;
  int asked = 0;
  int closed = 0;

  Future<void> _answer() async {
    asked++;
    await answersAfter;
    if (refuses case final why?) throw SecretStoreFailed(why);
  }

  @override
  Future<String?> read(String name) async {
    await _answer();
    return kept[name];
  }

  @override
  Future<void> write(String name, String value) async {
    await _answer();
    kept[name] = value;
  }

  @override
  Future<void> remove(String name) async {
    await _answer();
    kept.remove(name);
  }

  @override
  Future<void> close() async => closed++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Keyring keyring;
  late PlatformDeviceKeyStore store;
  setUp(() {
    keyring = _Keyring();
    store = PlatformDeviceKeyStore(keyring: () => keyring);
  });

  test('a key is kept per node and read back as it was written', () async {
    await store.write('node-a', const DeviceKey(slot: 'slot-1', share: 'c2hhcmU='));

    final kept = await store.read('node-a');
    expect(kept?.slot, 'slot-1');
    expect(kept?.share, 'c2hhcmU=');
    expect(await store.read('node-b'), isNull, reason: "one node's key opened another's");
  });

  test('deleting forgets that node only', () async {
    await store.write('node-a', const DeviceKey(slot: 'slot-1', share: 'YQ=='));
    await store.write('node-b', const DeviceKey(slot: 'slot-2', share: 'Yg=='));

    await store.delete('node-a');

    expect(await store.read('node-a'), isNull);
    expect((await store.read('node-b'))?.slot, 'slot-2');
  });

  test('an entry this did not write is no key, so enrolling again replaces it', () async {
    keyring.kept['porelo-device-key:node-a'] = 'not json';

    expect(await store.read('node-a'), isNull);
  });

  test("a refusal says the keystore's reason and never what was being written", () async {
    final store = PlatformDeviceKeyStore(storage: _Refusing());

    final failure = await store
        .write('node-a', const DeviceKey(slot: '', share: 'the-share-itself'))
        .then<Object?>((_) => null, onError: (Object error) => error);

    expect(failure, isA<DeviceKeyStoreFailed>());
    expect('$failure', contains('no secret service'));
    expect('$failure', isNot(contains('the-share-itself')));
  });

  // Harm: every visit to a page puts one more question of the keyring on the desktop while the first still stands.
  test('a keyring still being asked is not asked again, and is let go of', () async {
    final opened = Completer<void>();
    keyring.answersAfter = opened.future;
    final both = Future.wait([store.read('node-a'), store.read('node-a')]);
    await pumpEventQueue();
    expect(keyring.asked, 1);

    opened.complete();
    await both;
    await store.read('node-a');
    expect((keyring.asked, keyring.closed), (2, 2), reason: 'asked anew once it answered, and each way to it closed');
  });

  // Harm: a device just enrolled reads as holding no key, or a revoked one as still holding it.
  test('a key written while the keyring is still asked is read as written', () async {
    final opened = Completer<void>();
    keyring.answersAfter = opened.future;
    final early = store.read('node-a');
    keyring.answersAfter = null;
    await store.write('node-a', const DeviceKey(slot: 'slot-1', share: 'YQ=='));

    final late = store.read('node-a');
    expect(identical(early, late), isFalse, reason: 'the question from before the write answers for before it');
    opened.complete();
    expect((await late)?.slot, 'slot-1');
    await early;
  });

  test("the keyring's refusal is said as the keystore's own", () async {
    keyring.refuses = 'the keyring does not answer';

    await expectLater(
      store.read('node-a'),
      throwsA(isA<DeviceKeyStoreFailed>().having((it) => it.reason, 'reason', 'the keyring does not answer')),
    );
  });

  test('on Linux it claims user scope, never more', () {
    expect(PlatformDeviceKeyStore().storage, storageHere);
  });

  // Harm: on a Mac no key could ever be written: the data protection keychain, the plugin's default, refuses an app
  // without the entitlement a developer account gives.
  test('on macOS a key goes to the login keychain', () async {
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? asked;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked = call;
      return null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    await PlatformDeviceKeyStore(storage: PlatformDeviceKeyStore.platformStorage)
        .write('node-a', const DeviceKey(slot: 'slot-1', share: 'c2hhcmU='));

    expect(asked?.method, 'write');
    final options = (asked!.arguments as Map<Object?, Object?>)['options']! as Map<Object?, Object?>;
    expect(options['usesDataProtectionKeychain'], 'false');
  });
}
