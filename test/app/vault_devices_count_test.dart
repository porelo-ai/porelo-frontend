import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/vault.dart';

import '../features/support/world.dart' show FakeBackend;

void main() {
  // Harm: a vault is said to be opened by no device, before the machine named any.
  test('the devices of a vault are counted only once the machine named them', () async {
    final vault = Vault(keys: MemoryDeviceKeyStore());
    expect(vault.devices.countWords, 'not read');
    await vault.devices.look(FakeBackend(const []));
    expect(vault.devices.countWords, '1');
  });
}
