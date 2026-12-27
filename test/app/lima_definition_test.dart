import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:yaml/yaml.dart';

YamlMap _definition({int cpus = 10, int memoryGb = 8, bool closes = true, LimaImage image = limaImageArm}) =>
    loadYaml(limaDefinition(image: image, cpus: cpus, memoryGb: memoryGb, closesTheMacsLoopback: closes)) as YamlMap;

void main() {
  // Harm: a list copied from a Mac has the window on Windows or Linux look for a limactl that is not there.
  test('a Lima VM in the list is reached from a Mac alone', () {
    final before = desk;
    addTearDown(() => desk = before);
    final vm = Machine.lima(name: 'work', vm: 'work', hostKey: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA');
    for (final (on, reached) in <(Desk, bool)>[
      (MacDesk(const {'HOME': '/Users/alice'}), true),
      (LinuxDesk(const {'HOME': '/home/alice'}), false),
      (WindowsDesk(const {}), false),
    ]) {
      desk = on;
      expect(vm.whyNotReachableHere, reached ? isNull : contains('from the Mac it runs on alone'), reason: '$on');
    }
  });

  // Harm: an agent in the VM reads the person's home, which Lima's own template mounts.
  test('no folder of the Mac is in the VM', () {
    expect(_definition()['mounts'], isEmpty);
  });

  // Harm: a port on the VM's loopback, a gate or a broker, opens on the Mac: without guestIPMustBeZero: false Lima
  // reads 0.0.0.0 as that one address and forwards every port bound to 127.0.0.1.
  test('one rule ignores every port of the VM on every address, and nothing else is forwarded', () {
    expect(_definition()['portForwards'], <Object>[
      <String, Object>{'guestIP': '0.0.0.0', 'guestIPMustBeZero': false, 'proto': 'any', 'ignore': true},
    ]);
  });

  // Harm: a program listening for the person alone on the Mac answers an agent in the VM.
  test("the Mac's loopback is closed to the VM where Lima can close it", () {
    expect(_definition()['networkOpts'], <String, Object>{'hostLoopback': false});
    expect(_definition(closes: false).containsKey('networkOpts'), isFalse);
  });

  // Harm: another image than the one this build was given becomes the machine the work runs on.
  // Harm too: a Mac gets the image of the other processor, which never starts there.
  test('the one image is that of the Mac, held by its digest', () {
    for (final (abi, arch, name) in <(Abi, String, String)>[
      (Abi.macosArm64, 'aarch64', 'arm64'),
      (Abi.macosX64, 'x86_64', 'amd64'),
    ]) {
      final made = _definition(image: limaImageFor(abi));
      final image = (made['images'] as YamlList).single as YamlMap;
      expect(image['arch'], arch);
      expect(image['location'], endsWith('-$name.img'));
      expect(image['digest'], matches(RegExp(r'^sha256:[0-9a-f]{64}$')));
      expect(made['vmType'], 'vz');
    }
    expect(limaImageArm.digest, isNot(limaImageIntel.digest));
  });

  // Harm: the VM takes other memory than the person chose, or an account number Porelo refuses.
  test('the VM has the processors and memory given, and an account Porelo runs for', () {
    final made = _definition(cpus: 12, memoryGb: 16);
    expect(made['cpus'], 12);
    expect(made['memory'], '16GiB');
    expect(made['disk'], '80GiB');
    expect((made['user'] as YamlMap)['uid'], 1000);
  });
}
