@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:porelo_host/src/secret_store.dart';
import 'package:porelo_host/src/secret_store_linux.dart';
import 'package:test/test.dart';

/// A keyring that takes every question and never answers one.
class _Silent extends DBusObject {
  _Silent() : super(DBusObjectPath('/org/freedesktop/secrets'));

  final asked = Completer<void>();

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) {
    if (!asked.isCompleted) asked.complete();
    return Completer<DBusMethodResponse>().future;
  }
}

void main() {
  // Harm: whoever waits for a device's key waits for good, and with them the page that asked.
  test('a keyring that never answers is given up on, and said', () async {
    final folder = await Directory.systemTemp.createTemp('bus');
    addTearDown(() => folder.delete(recursive: true));
    final server = DBusServer();
    addTearDown(server.close);
    final address = await server.listenAddress(DBusAddress.unix(path: '${folder.path}/bus'));
    final keyring = DBusClient(address);
    addTearDown(keyring.close);
    final silent = _Silent();
    await keyring.requestName('org.freedesktop.secrets');
    await keyring.registerObject(silent);
    final window = DBusClient(address);
    addTearDown(window.close);
    final store = SecretServiceStore(bus: window, answerWithin: const Duration(milliseconds: 200));

    await expectLater(
      store.read('a-key').timeout(const Duration(seconds: 10)),
      throwsA(isA<SecretStoreFailed>().having((it) => it.message, 'message', 'the keyring does not answer')),
    );

    expect(silent.asked.isCompleted, isTrue, reason: 'the keyring was reached and kept silent');
  });

  // Harm: a session bus that went away ends as an error nobody catches, and the page says nothing.
  test('a bus that is gone is said as the store refusing', () async {
    final folder = await Directory.systemTemp.createTemp('bus');
    addTearDown(() => folder.delete(recursive: true));
    final server = DBusServer();
    final address = await server.listenAddress(DBusAddress.unix(path: '${folder.path}/bus'));
    final window = DBusClient(address);
    await window.ping();
    await window.close();
    await server.close();

    await expectLater(SecretServiceStore(bus: window).read('a-key'), throwsA(isA<SecretStoreFailed>()));
  });
}
