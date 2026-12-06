import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';

/// The machine list in `frontend.json` is read by another repository: `porelo-intellij`'s plugin takes
/// `machines[]` with `name`, `socket`, `host` and `remoteSocket`. A rename here
/// is a break there, so it is said in the channel first, and this test is what makes it deliberate.
///
/// The contract is the schema the daemon's repository publishes, fetched by `tool/fetch_machine_schema.sh` into
/// `build/machines-schema/`. Of the schema this checks the machine entry's `required`, each property's `type` (a name
/// or a list with `null`) and `minLength`; not `machinesVersion`, the `$ref` itself or any other keyword, which the
/// schema does not use. The window reads version 1 alone (absent, or the number 1 however JSON writes it) and leaves a
/// list of any other version as it is in the file, read as no machines and never written. Of the cases it holds the
/// good ones, as the window reads an entry, and the bad ones of the version, through the settings; the other bad ones
/// are the daemon's refusals, which the window does not make, since it reads an entry it cannot use as absent.
const _folder = 'build/machines-schema';

/// The fields the window keeps for itself beside the schema's: the schema allows more fields and its readers pass
/// them by, so these are named here, and any other field the window starts to write fails until it is named in one
/// place or the other.
const _windowOnly = <String>{'hostCard', 'sshConfig', 'hostProject', 'identity', 'disconnected'};

Map<String, Object?> _json(String file) {
  final source = File('$_folder/$file');
  if (!source.existsSync()) {
    fail('$_folder/$file is missing: run `bash tool/fetch_machine_schema.sh` (tool/pub_get.sh does)');
  }
  return jsonDecode(source.readAsStringSync()) as Map<String, Object?>;
}

/// What `stored` breaks of the entry schema [entry], as sentences; empty when it keeps it.
List<String> _breaks(Map<String, Object?> entry, Map<String, Object?> stored) {
  final broken = <String>[];
  for (final required in (entry['required']! as List<Object?>).cast<String>()) {
    if (!stored.containsKey(required)) broken.add('$required is required but not written');
  }
  final properties = entry['properties']! as Map<String, Object?>;
  for (final field in stored.entries) {
    final property = properties[field.key] as Map<String, Object?>?;
    if (property == null) {
      if (!_windowOnly.contains(field.key)) broken.add('${field.key} is written but the schema does not name it');
      continue;
    }
    final value = field.value;
    final types = switch (property['type']) {
      final List<Object?> several => several.cast<String>(),
      final String one => <String>[one],
      _ => const <String>[],
    };
    // A type this check does not know is not passed unseen: the check learns it first.
    if (types.isEmpty || types.any((type) => type != 'string' && type != 'null')) {
      broken.add('${field.key} has a type this check does not hold: ${property['type']}');
      continue;
    }
    if (types.contains('string') && value is! String && !(value == null && types.contains('null'))) {
      broken.add('${field.key} is not a string');
    } else if (value is String) {
      final least = property['minLength'] as int?;
      if (least != null && value.length < least) broken.add('${field.key} is shorter than $least');
    }
  }
  return broken;
}

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

void main() {
  final schema = _json('machines-1.schema.json');
  final entry = (schema['\$defs']! as Map<String, Object?>)['machine']! as Map<String, Object?>;

  group('against the published schema', () {
    const environment = <String, String>{'XDG_RUNTIME_DIR': '/run/user/1000'};
    final written = <String, Machine>{
      'a local daemon': const Machine(name: 'here', socketPath: '/run/user/1000/porelo/porelod.sock'),
      'a machine through a tunnel': const Machine(
        name: 'vm',
        socketPath: '/run/user/1000/porelo-tunnel-vm.sock',
        host: 'somebody@192.0.2.10',
        remoteSocket: '/run/user/1012/porelo/porelod.sock',
      ),
      'a WSL distribution': const Machine(
        name: 'Ubuntu on this PC',
        socketPath: '',
        kind: 'wsl',
        distribution: 'Ubuntu',
      ),
      'a machine imported from a host card': Machine.fromHostCard(
        HostCardSsh(
          name: 'build',
          address: '192.0.2.20',
          sshPort: 22,
          hostKey: _key,
          login: 'somebody',
          publicKey: _key,
        ),
        socketPath: '/run/user/1000/porelo-tunnel-build.sock',
        sshConfig: '/home/somebody/.ssh/porelo/build.conf',
        hostProject: 'build',
      ),
      'a machine set aside as disconnected': const Machine(
        name: 'away',
        socketPath: '/run/user/1000/porelo-tunnel-away.sock',
        host: 'somebody@192.0.2.11',
        remoteSocket: '/run/user/1012/porelo/porelod.sock',
        disconnected: true,
      ),
    };

    for (final each in written.entries) {
      test('${each.key} is stored with fields the schema names, of their type, and every required one', () {
        expect(_breaks(entry, each.value.stored), isEmpty);
      });
    }

    test('the check sees a field the schema does not name, a wrong type and a missing name', () {
      expect(_breaks(entry, <String, Object?>{'name': 'a', 'remote': 'x'}), isNotEmpty);
      expect(_breaks(entry, <String, Object?>{'name': 'a', 'disconnected': true}), isEmpty);
      expect(_breaks(entry, <String, Object?>{'name': 7}), isNotEmpty);
      expect(_breaks(entry, <String, Object?>{'socket': '/s'}), isNotEmpty);
      expect(_breaks(entry, <String, Object?>{'name': ''}), isNotEmpty);
      expect(_breaks(entry, <String, Object?>{'name': ' ', 'kind': null}), isEmpty);
    });

    test('every good case is read to what the cases file says, for the fields the window has', () {
      final good = (_json('machines-1-cases.json')['good']! as List<Object?>).cast<Map<String, Object?>>();
      expect(good, isNotEmpty);
      for (final each in good) {
        // A case holds its document parsed, or raw text as written.
        final document =
            (each['text'] is String ? jsonDecode(each['text']! as String) : each['document'])! as Map<String, Object?>;
        final entries = ((document['machines'] as List<Object?>?) ?? const <Object?>[]).cast<Map<String, Object?>>();
        final reads = (each['machines']! as List<Object?>).cast<Map<String, Object?>>();
        expect(entries.length, reads.length, reason: each['about'] as String?);
        for (var at = 0; at < entries.length; at++) {
          final machine = Machine.fromStored(entries[at], environment: environment);
          final reason = '${each['about']}: machine ${at + 1}';
          final expected = reads[at];
          expect(machine.name, expected['name'], reason: reason);
          expect(machine.kind, expected['kind'] ?? '', reason: reason);
          expect(machine.host, expected['host'] ?? '', reason: reason);
          expect(machine.remoteSocket, expected['remoteSocket'] ?? '', reason: reason);
          expect(machine.distribution, expected['distribution'] ?? '', reason: reason);
          // An entry that names a host and no socket gets the window's own endpoint, which the schema leaves to it.
          if (expected.containsKey('socket') || expected['host'] == null) {
            expect(machine.socketPath, expected['socket'] ?? '', reason: reason);
          }
        }
      }
    });
  });

  // Harm: a list of a version this window does not know read as this version's and saved back in its form.
  test('every bad case of the version is read as no machines and stays in the file through a save', () async {
    final bad = (_json('machines-1-cases.json')['bad']! as List<Object?>).cast<Map<String, Object?>>();
    var held = 0;
    for (final each in bad) {
      final document =
          (each['text'] is String ? jsonDecode(each['text']! as String) : each['document'])! as Map<String, Object?>;
      if (!document.containsKey('machinesVersion')) continue;
      held++;
      final store = MemorySettingsStore(document);
      final settings = Settings(store);
      await settings.load();
      final reason = each['words'] as String?;
      expect(await settings.machines(), isEmpty, reason: reason);
      await settings.rememberMachines(const [Machine(name: 'new', socketPath: '/run/new.sock')]);
      final written = await store.read();
      expect(written['machinesVersion'], document['machinesVersion'], reason: reason);
      expect(written['machines'], document['machines'], reason: reason);
      settings.dispose();
    }
    expect(held, greaterThanOrEqualTo(4), reason: 'the cases hold 2, "1", 1.5 and null');
  });

  test('a machine reached through a tunnel is stored with the four fields the plugin reads', () {
    const machine = Machine(
      name: 'vm',
      socketPath: '/run/user/1000/porelo-tunnel-vm.sock',
      host: 'somebody@192.0.2.10',
      remoteSocket: '/run/user/1012/porelo/porelod.sock',
    );

    expect(machine.stored, <String, Object?>{
      'name': 'vm',
      'socket': '/run/user/1000/porelo-tunnel-vm.sock',
      'host': 'somebody@192.0.2.10',
      'remoteSocket': '/run/user/1012/porelo/porelod.sock',
    });
  });

  test('a machine somebody else forwards, or this computer, is stored without host and remote socket', () {
    const machine = Machine(name: 'here', socketPath: '/run/user/1000/porelo/porelod.sock');

    expect(machine.stored, <String, Object?>{'name': 'here', 'socket': '/run/user/1000/porelo/porelod.sock'});
    expect(Machine.fromStored(machine.stored).needsATunnel, isFalse);
  });

  test('a WSL distribution is stored as the plugin is told to expect it, with no socket', () {
    const stored = <String, Object?>{'name': 'Ubuntu on this PC', 'kind': 'wsl', 'distribution': 'Ubuntu'};

    final machine = Machine.fromStored(stored);

    expect(machine.kind, 'wsl');
    expect(machine.distribution, 'Ubuntu');
    expect(machine.stored, stored);
  });

  test('an entry of a kind this version does not know is kept as it was, every field', () {
    const stored = <String, Object?>{'name': 'later', 'kind': 'teleport', 'cluster': 'x', 'port': 7};

    expect(Machine.fromStored(stored).stored, stored);
  });

  test('neither a WSL entry nor an unknown kind is reached here; a plain socket is', () {
    expect(
      Machine.fromStored(const <String, Object?>{'name': 'w', 'kind': 'wsl', 'distribution': 'Ubuntu'})
          .whyNotReachableHere,
      contains('WSL distribution Ubuntu is reached from Windows'),
    );
    expect(
      Machine.fromStored(const <String, Object?>{'name': 'l', 'kind': 'teleport'}).whyNotReachableHere,
      contains('"teleport"'),
    );
    expect(const Machine(name: 'here', socketPath: '/run/user/1000/porelo/porelod.sock').whyNotReachableHere, isNull);
  });

  test('loading and saving the list keeps a WSL entry and an unknown kind beside the others', () async {
    final entries = <Map<String, Object?>>[
      <String, Object?>{'name': 'here', 'socket': '/run/user/1000/porelo/porelod.sock'},
      <String, Object?>{'name': 'Ubuntu on this PC', 'kind': 'wsl', 'distribution': 'Ubuntu'},
      <String, Object?>{'name': 'later', 'kind': 'teleport', 'cluster': 'x'},
    ];
    final store = MemorySettingsStore(<String, Object?>{'machines': entries});
    final settings = Settings(store);
    await settings.load();

    final loaded = await settings.machines();
    await settings.rememberMachines(loaded);

    expect(<Map<String, Object?>>[for (final each in await settings.machines()) each.stored], entries);
  });
}
