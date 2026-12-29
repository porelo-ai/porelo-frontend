// Linux: HostRun uses chmod; upload-path guards are exercised through bash.
@Tags(['linux'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

import '../bin/porelo_host.dart' show runHostCommand;
import 'host_run_test.dart' show ScriptedRemote;
import 'server_contract_test.dart' show sshKey;

const _removal =
    "pgrep -f '[a]nsible-playbook -c local -i /var/tmp/porelo-host/' >/dev/null || "
    'rm -rf --one-file-system -- /var/tmp/porelo-host';

void main() {
  late Directory scratch;
  late File collection;
  late File machineFile;
  late ScriptedRemote remote;
  late StringBuffer output;
  late StringBuffer errors;
  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('up-given-');
    collection = File('${scratch.path}/collection.tar.gz');
    await collection.writeAsBytes([0, 128, 255, 10]);
    machineFile = await File('${scratch.path}/machine.yml').writeAsString('organization:\n  pin: "hank key\\n"\n');
    output = StringBuffer();
    errors = StringBuffer();
    remote = ScriptedRemote([
      jsonEncode({'v': 1, 'state': 'ok', 'task': 'finished', 'text': 'Host ready'}),
      jsonEncode({
        'v': 1,
        'state': 'host',
        'host': {
          'address': '192.0.2.7',
          'ssh_host_key': sshKey,
          'homeserver': 'orchard',
          'services': [
            {'name': 'forge-web', 'port': 3000, 'opens': 'browser', 'socket': '/run/porelo-forge/web.sock'},
            {'name': 'forge-git', 'port': 3001, 'opens': 'git', 'socket': '/run/porelo-forge/git.sock'},
          ],
        },
      }),
    ]);
  });
  tearDown(() => scratch.delete(recursive: true));

  Future<int> up({
    bool limits = true,
    String? digest,
    List<String> extra = const [],
    String given = '192.0.2.7',
    String? machine,
    String? version,
  }) async => runHostCommand(
    [
      'up',
      '--public-key',
      sshKey,
      '--given',
      given,
      '--host-key',
      sshKey,
      '--host-name',
      'orchard',
      if (limits) ...['--forge-runner-capacity', '1', '--forge-job-cpus', '1', '--forge-job-memory', '768m'],
      '--collection',
      collection.path,
      '--collection-sha256',
      digest ?? sha256.convert(await collection.readAsBytes()).toString(),
      '--machine-file',
      machine ?? machineFile.path,
      ...extra,
    ],
    remote: remote,
    output: output,
    errors: errors,
    environment: {'XDG_STATE_HOME': scratch.path, 'LOCALAPPDATA': scratch.path},
    version: version,
  );

  // Harm: a server given by name or IPv6 address never completes, because the host reports its own IPv4 address; or its
  // card records that address, and not the one this computer reaches it at.
  for (final given in ['orchard.example.org', '2001:db8::7']) {
    test('a server given at $given completes with the address it was given at', () async {
      expect(await up(given: given), Exit.done, reason: '$output $errors');
      final steps = LineSplitter.split(output.toString()).map(Step.fromLine).whereType<Step>().toList();
      expect(steps.last.host!.address, given);
      expect(steps[steps.length - 2].address, given);
    });

    // Harm: without the address to compare, a machine with another host key is taken for the one given.
    test('a server given at $given with another host key is refused', () async {
      final record = jsonDecode(remote.lines.last) as Map<String, Object?>;
      const other = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
      remote.lines.last = jsonEncode({
        ...record,
        'host': {...record['host']! as Map<String, Object?>, 'ssh_host_key': other},
      });
      expect(await up(given: given), Exit.refused);
      final steps = LineSplitter.split(output.toString()).map(Step.fromLine).whereType<Step>();
      expect(steps.where((step) => step.state == StepState.host), isEmpty);
    });
  }

  // Harm: an IPv4 address that a machine does not report as its own goes unnoticed, as it did not before.
  test('a server given at an IPv4 address it does not report is still refused', () async {
    expect(await up(given: '192.0.2.8'), Exit.refused);
    expect('$output', contains('address differs'));
  });

  // Harm: preparation cannot run, or records a host ready before executing the checked setup.
  // Harm: a person chooses VMs in the dialog, and the host is installed without them, or the other way round.
  test('up writes the chosen features and VM pool into the inventory', () async {
    expect(
      await up(
        given: '192.0.2.7',
        extra: [
          '--features',
          'matrix,forge,kvm,vm-pool,filter',
          '--vm-pool-systems',
          'ubuntu,fedora',
          '--vm-pool-accounts',
          '2',
        ],
      ),
      Exit.done,
      reason: '$output $errors',
    );
    final inventory = jsonDecode(
      remote.runs.singleWhere((r) => r.command == 'cat > /var/tmp/porelo-host/inventory.yml').input,
    ) as Map<String, Object?>;
    final variables = (inventory['all']! as Map<String, Object?>)['vars']! as Map<String, Object?>;
    expect(variables['porelo_host_features'], ['matrix', 'forge', 'kvm', 'vm-pool', 'filter']);
    expect(variables['porelo_host_vm_pool'], {
      'systems': ['ubuntu', 'fedora'],
      'accounts': 2,
    });
  });

  // Harm: a host is laid out for a number nobody gave, or not for the one given.
  for (final (given, expected) in [
    (['--people', '3'], 3),
    (<String>[], null),
  ]) {
    test('up with ${given.isEmpty ? 'no number of people' : given.join(' ')} hands the host just that', () async {
      expect(await up(extra: given), Exit.done, reason: '$output $errors');
      final inventory = jsonDecode(
        remote.runs.singleWhere((r) => r.command == 'cat > /var/tmp/porelo-host/inventory.yml').input,
      ) as Map<String, Object?>;
      final variables = (inventory['all']! as Map<String, Object?>)['vars']! as Map<String, Object?>;
      expect(variables.containsKey('porelo_host_people'), expected != null);
      expect(variables['porelo_host_people'], expected);
    });
  }

  Future<Object?> channelOf({String? version, List<String> extra = const []}) async {
    expect(
      await up(version: version, extra: extra),
      Exit.done,
      reason: '$output $errors',
    );
    final inventory = jsonDecode(
      remote.runs.singleWhere((r) => r.command == 'cat > /var/tmp/porelo-host/inventory.yml').input,
    ) as Map<String, Object?>;
    return ((inventory['all']! as Map<String, Object?>)['vars']! as Map<String, Object?>)['porelo_host_distribution'];
  }

  // Harm: a released window prepares hosts from snapshots, and a person who chose releases gets untested packages.
  test('a host prepared by a released porelo-host installs from releases', () async {
    expect(await channelOf(version: '0.6.0'), 'releases');
  });

  // Harm: a snapshot window prepares hosts from releases, which lack what its own host plays ask.
  test('a host prepared by a snapshot porelo-host installs from snapshots', () async {
    expect(await channelOf(version: '0.6.0~snapshot.41'), 'snapshots');
  });

  // Harm: a development build, with no version compiled in, prepares hosts from releases.
  test('a host prepared by a development build installs from snapshots', () async {
    expect(await channelOf(), 'snapshots');
  });

  // Harm: a build whose version was left empty or kept as the pubspec's own prepares hosts from releases.
  test('a host prepared by a porelo-host of no release version installs from snapshots', () async {
    expect(await channelOf(version: ''), 'snapshots');
  });

  test('a host prepared by a porelo-host of the pubspec version installs from snapshots', () async {
    expect(await channelOf(version: '0.5.1-SNAPSHOT'), 'snapshots');
  });

  // Harm: a channel asked for on the command line is overruled by the command's own version.
  test('snapshots asked of a released porelo-host wins', () async {
    expect(await channelOf(version: '0.6.0', extra: ['--distribution', 'snapshots']), 'snapshots');
  });

  // Harm: a channel asked for on the command line is overruled by the command's own version.
  test('releases asked of a snapshot porelo-host wins', () async {
    expect(await channelOf(version: '0.6.0~snapshot.41', extra: ['--distribution', 'releases']), 'releases');
  });

  // Harm: a feature the collection does not know, or a VM pool without what it needs, reaches the machine.
  for (final refused in [
    ['--features', 'matrix,chess'],
    ['--features', 'matrix,forge,vm-pool', '--vm-pool-systems', 'ubuntu', '--vm-pool-accounts', '2'],
    ['--features', 'forge,kvm,vm-pool', '--vm-pool-systems', 'ubuntu', '--vm-pool-accounts', '9'],
    ['--kvm', 'true'],
  ]) {
    test('up refuses ${refused.join(' ')} before anything reaches the machine', () async {
      expect(await up(given: '192.0.2.7', extra: refused), isNot(Exit.done));
      expect(remote.commands, isEmpty);
    });
  }

  test('up given runs the rehearsed preparation in order and completes the host', () async {
    expect(await up(), Exit.done, reason: errors.toString());
    expect(remote.commands, [
      'true',
      remote.commands[1],
      remote.commands[2],
      'cat > /var/tmp/porelo-host/inventory.yml',
      'copy ${machineFile.path} /var/tmp/porelo-host/machine.yml',
      remote.commands[5],
      remote.commands[6],
      'env LC_ALL=C.UTF-8 LANG=C.UTF-8 ANSIBLE_HOME=/var/tmp/porelo-host/ansible '
          'ANSIBLE_COLLECTIONS_PATH=/var/tmp/porelo-host/collections:/usr/share/porelo-host/collection '
          'ANSIBLE_STDOUT_CALLBACK=porelo.host.lines ansible-playbook -c local -i /var/tmp/porelo-host/inventory.yml porelo.host.up',
      _removal,
    ]);
    expect(remote.commands[2], matches(r'^copy .*/collection\.tar\.gz /var/tmp/porelo-host/collection\.tar\.gz$'));
    expect(
      remote.commands[6],
      startsWith(
        "set -e; if command -v cloud-init >/dev/null; then cloud-init status --wait >/dev/null || [ \$? -le 2 ]; fi\n"
        'found=\$(sha256sum < /var/tmp/porelo-host/collection.tar.gz | cut -d " " -f 1)\n',
      ),
    );
    expect(
      remote.commands[6],
      endsWith(
        'env LC_ALL=C.UTF-8 LANG=C.UTF-8 ANSIBLE_HOME=/var/tmp/porelo-host/ansible ansible-galaxy collection install --force '
        '-p /var/tmp/porelo-host/collections /var/tmp/porelo-host/collection.tar.gz >/dev/null',
      ),
    );
    expect(remote.users.toSet(), {'root'});
    final inventory = jsonDecode(
      remote.runs.singleWhere((r) => r.command == 'cat > /var/tmp/porelo-host/inventory.yml').input,
    );
    expect(inventory, {
      'all': {
        'hosts': {'localhost': <String, Object?>{}},
        'vars': {
          'porelo_host_inventory_version': 3,
          'porelo_host_installation': 'host',
          'porelo_host_name': 'orchard',
          'porelo_host_features': ['matrix', 'forge', 'filter'],
          'porelo_host_distribution': 'snapshots',
          'forge_runner_capacity': 1,
          'forge_job_cpus': 1,
          'forge_job_memory': '768m',
        },
      },
    });
    final steps = LineSplitter.split(output.toString()).map(Step.fromLine).toList();
    expect(steps.every((s) => s != null), isTrue);
    expect(steps[steps.length - 2]!.step, 'up');
    expect(steps.last!.host!.stored, {
      'name': 'orchard',
      'address': '192.0.2.7',
      'ssh_port': 22,
      'ssh_host_key': sshKey,
      'services': PreparedHost.defaultLocalServices,
      'host_services': {
        'forge': {'web_port': 3000, 'git_port': 3001},
      },
    });
  });
  // Harm: a reported failure, even with exit 0, must not produce a ready host.
  for (final state in ['failed', 'waiting']) {
    for (final trailing in ['none', 'ok', 'host']) {
      test('a $state line followed by $trailing keeps the gate words and refuses even with exit zero', () async {
        final later = trailing == 'none' ? <String>[] : [trailing == 'ok' ? remote.lines.first : remote.lines.last];
        remote.lines = [
          jsonEncode({
            'v': 1,
            'state': state,
            'task': 'matrix-gate',
            'text': 'Prepare the Matrix gate',
            'msg': "unknown verb 'gate'",
          }),
          ...later,
        ];
        expect(await up(), Exit.refused);
        final steps = LineSplitter.split(output.toString()).map(Step.fromLine).whereType<Step>();
        expect(steps.where((s) => s.state == StepState.host), isEmpty);
        expect(steps.last.text, 'Prepare the Matrix gate');
        expect(steps.last.words, "unknown verb 'gate'");
        expect(steps.any((s) => s.text == 'Prepare the Matrix gate' && s.words == "unknown verb 'gate'"), isTrue);
      });
    }
  }
  // Harm: malformed stop fields must never turn failed setup into a ready host.
  for (final state in ['failed', 'waiting']) {
    for (final field in ['msg', 'needs', 'seconds', 'task']) {
      for (final afterHost in [false, true]) {
        test('malformed $state $field after host=$afterHost stops preparation', () async {
          remote.lines = [
            if (afterHost) ...remote.lines,
            jsonEncode({'v': 1, 'state': state, field: null}),
            if (!afterHost) ...remote.lines,
          ];
          expect(await up(), Exit.refused);
          final steps = LineSplitter.split(output.toString()).map(Step.fromLine).whereType<Step>();
          expect(steps.where((s) => s.state == StepState.host), isEmpty);
          expect(steps.last.fix, isNotEmpty);
        });
      }
    }
  }
  // Harm: changed or incomplete host records must not redirect a signed card.
  for (final mode in [
    'missing',
    'wrong-key',
    'wrong-address',
    'wrong-name',
    'repeated',
    'trailing',
    'failed-process',
  ]) {
    test('a $mode completion never records a ready host', () async {
      final host = jsonDecode(remote.lines.last) as Map<String, dynamic>;
      switch (mode) {
        case 'missing':
          remote.lines.removeLast();
        case 'wrong-key':
          host['host']['ssh_host_key'] =
              'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcH';
          remote.lines[1] = jsonEncode(host);
        case 'wrong-address':
          host['host']['address'] = '192.0.2.8';
          remote.lines[1] = jsonEncode(host);
        case 'wrong-name':
          host['host']['name'] = 'elsewhere';
          remote.lines[1] = jsonEncode(host);
        case 'repeated':
          remote.lines.add(remote.lines.last);
        case 'trailing':
          remote.lines.add(remote.lines.first);
        case 'failed-process':
          remote.playExit = 2;
      }
      expect(await up(), Exit.refused);
      expect(
        LineSplitter.split(output.toString())
            .map(Step.fromLine)
            .whereType<Step>()
            .where((s) => s.state == StepState.host),
        isEmpty,
      );
    });
  }
  // Harm: a substituted collection must not execute commands as root.
  test('a digest mismatch refuses before SSH', () async {
    expect(await up(digest: '0' * 64), Exit.refused);
    expect(remote.commands, isEmpty);
  });
  // Harm: a server is installed and only then finds no machine file, or takes one that changed on the way.
  test('the machine file reaches root alone, checked by its digest, before the host is set up', () async {
    expect(await up(), Exit.done, reason: errors.toString());
    final place = remote.runs.singleWhere((run) => run.command.contains('/etc/porelo-host/setup/machine.yml'));
    expect(place.command, contains('install -d -o root -g root -m 0700 /etc/porelo-host/setup'));
    expect(place.command, contains('-m 0600 /var/tmp/porelo-host/machine.yml /etc/porelo-host/setup/machine.yml'));
    expect(place.command, contains('rm -f /var/tmp/porelo-host/machine.yml'));
    expect(place.command, contains('sha256sum -c -'));
    expect(place.input, '${sha256.convert(await machineFile.readAsBytes())}  /etc/porelo-host/setup/machine.yml\n');
    expect(
      remote.commands.indexWhere((command) => command.contains('machine.yml')),
      lessThan(remote.commands.indexWhere((command) => command.contains('porelo.host.up'))),
    );
  });

  // Harm: a server is set up with no organization, or a link leads root to take another file.
  test('a server with no plain machine file refuses before SSH', () async {
    expect(await up(machine: '${scratch.path}/absent.yml'), Exit.refused);
    await Link('${scratch.path}/link.yml').create(machineFile.path);
    expect(await up(machine: '${scratch.path}/link.yml'), Exit.refused);
    expect(remote.commands, isEmpty);
    expect(
      await runHostCommand(
        ['up', '--given', '192.0.2.7', '--host-key', sshKey, '--host-name', 'orchard', '--public-key', sshKey],
        remote: remote,
        output: output,
        errors: errors,
      ),
      Exit.usage,
    );
    expect(remote.commands, isEmpty);
  });

  // Harm: a card names the person's local forwards, which the host never listens on.
  test("the host's own service ports stay apart from the local forwards, whatever it says of them", () async {
    expect(await up(extra: ['--forge-web-port', '3100']), Exit.done);
    final host = Step.fromLine(LineSplitter.split(output.toString()).last)!.host!;
    expect(host.services['forge']!['web_port'], 3100);
    expect(host.hostServices, {
      'forge': {'web_port': 3000, 'git_port': 3001},
    });
  });

  test('a host with no forge names no service port, and a broken one is refused', () {
    PreparedHost read(Object? services) =>
        PreparedHost.read({'address': '192.0.2.7', 'ssh_host_key': sshKey, 'services': services}, hostName: 'orchard');
    expect(read(<Object?>[]).hostServices, isEmpty);
    expect(PreparedHost.read(read(<Object?>[]).stored).hostServices, isEmpty);
    Map<String, Object?> entry(String name, Object? port) => {
      'name': name,
      'port': port,
      'opens': 'x',
      'socket': '/run/x',
    };
    for (final broken in <Object?>[
      {
        'forge': {'web_port': 3000, 'git_port': 3001},
      },
      [entry('forge-web', 3000)],
      [entry('forge-web', 3000), entry('forge-git', 3001), entry('forge-git', 3002)],
      [entry('transport', 0)],
      [entry('transport', '8448')],
      ['transport'],
    ]) {
      expect(() => read(broken), throwsFormatException, reason: '$broken');
    }
    // Harm: a service listening on another socket than the one the window forwards to is reached nowhere, silently.
    for (final (name, socket) in [
      ('forge-web', '/run/porelo-forge/git.sock'),
      ('forge-git', '/run/other/git.sock'),
      ('transport', '/run/porelo-matrix/other.sock'),
    ]) {
      final broken = [
        if (name.startsWith('forge')) ...[
          {...entry('forge-web', 3000), 'socket': '/run/porelo-forge/web.sock'},
          {...entry('forge-git', 3001), 'socket': '/run/porelo-forge/git.sock'},
        ],
        if (name == 'transport') {...entry('transport', 8448), 'socket': '/run/porelo-matrix/client.sock'},
      ].map((each) => each['name'] == name ? {...each, 'socket': socket} : each).toList();
      expect(() => read(broken), throwsA(isA<FormatException>().having((e) => e.message, 'message', contains(socket))));
    }
    for (final broken in <Object?>[]) {
      expect(() => read(broken), throwsFormatException, reason: '$broken');
    }
  });

  // Harm: a host's summary in porelo-host's list form is refused, so no first setup finishes; or a port is filed on
  // the card under another service's name.
  test("the host's services are read from its summary's list, and what this build does not know is passed over", () {
    final host = PreparedHost.read({
      'address': '192.0.2.7',
      'ssh_host_key': sshKey,
      'services': [
        {'name': 'forge-web', 'port': 3000, 'opens': 'browser', 'socket': '/run/porelo-forge/web.sock'},
        {'name': 'forge-git', 'port': 3001, 'opens': 'git', 'socket': '/run/porelo-forge/git.sock'},
        {
          'name': 'transport',
          'port': 8448,
          'opens': 'messaging',
          'socket': '/run/porelo-matrix/client.sock',
          'settings': {'homeserver': 'matrix.orchard.porelo.internal'},
        },
        {'name': 'telescope', 'port': 9000, 'opens': 'browser', 'socket': '/run/telescope.sock'},
      ],
    }, hostName: 'orchard');
    expect(host.hostServices, {
      'forge': {'web_port': 3000, 'git_port': 3001},
      'matrix': {'port': 8448},
    });
    expect(PreparedHost.read(host.stored).hostServices, host.hostServices, reason: 'a saved completion keeps them');
  });

  // Harm: invalid settings or endpoint values must not reach privileged commands.
  for (final extra in [
    ['--forge-job-cpus', '0'],
    ['--people', '0'],
    ['--people', '-1'],
    ['--people', '1.5'],
    ['--people', 'three'],
    ['--forge-job-memory', '768m;id'],
    ['--given', '127.0.0.1'],
    ['--host-key', 'ssh-ed25519 AAAA'],
  ]) {
    test('invalid public input $extra refuses before SSH', () async {
      expect(await up(extra: extra), Exit.refused);
      expect(remote.commands, isEmpty);
    });
  }
  test('omitted job limits leave the role defaults and chosen local ports stay local', () async {
    expect(await up(limits: false, extra: ['--forge-web-port', '3100']), Exit.done);
    final inventory = jsonDecode(remote.runs.singleWhere((r) => r.command.endsWith('/inventory.yml')).input);
    expect((inventory['all']['vars'] as Map).keys.toSet(), {
      'porelo_host_inventory_version',
      'porelo_host_installation',
      'porelo_host_name',
      'porelo_host_features',
      'porelo_host_distribution',
    });
    expect(Step.fromLine(LineSplitter.split(output.toString()).last)!.host!.services['forge']!['web_port'], 3100);
  });
  // Harm: changing the chosen file after validation must not execute an unchecked collection as root.
  test('preparation uploads the checked bytes when the source changes during SSH', () async {
    final replacing = _ReplacingRemote(remote.lines, collection);
    remote = replacing;
    expect(await up(), Exit.done);
    expect(replacing.copied, [0, 128, 255, 10]);
  });
  // Harm: a tarball swapped on the host after the copy is installed by ansible-galaxy as root, which can write outside
  // its target.
  for (final swapped in [false, true]) {
    test(
      swapped
          ? 'a collection swapped on the host after the copy is refused before ansible-galaxy runs, naming both digests'
          : 'the collection copied unchanged reaches ansible-galaxy',
      () async {
        expect(await up(), Exit.done, reason: errors.toString());
        final install = remote.commands.singleWhere((command) => command.contains('ansible-galaxy collection install'));
        final work = Directory('${scratch.path}/remote-work')..createSync();
        final stubs = Directory('${scratch.path}/stubs')..createSync();
        final installed = File('${scratch.path}/installed');
        Future<void> stub(String tool, String body) async {
          File('${stubs.path}/$tool').writeAsStringSync('#!/bin/sh\n$body\n');
          await Process.run('chmod', ['+x', '${stubs.path}/$tool']);
        }

        for (final tool in ['apt-get', 'cloud-init', 'install', 'tar']) {
          await stub(tool, 'exit 0');
        }
        await stub('ansible-galaxy', 'touch ${installed.path}');
        await File('${work.path}/collection.tar.gz').writeAsBytes(swapped ? [42] : await collection.readAsBytes());
        final result = await Process.run(
          'bash',
          ['-c', install.replaceAll('/var/tmp/porelo-host', work.path)],
          environment: {'PATH': '${stubs.path}:${Platform.environment['PATH']}'},
        );
        if (swapped) {
          expect(result.exitCode, Exit.refused, reason: 'A swapped collection must end the step.');
          expect(installed.existsSync(), isFalse, reason: 'ansible-galaxy must not see a swapped collection.');
          expect(result.stderr, contains(sha256.convert([42]).toString()), reason: 'The host names what it found.');
          expect(
            result.stderr,
            contains(sha256.convert(await collection.readAsBytes()).toString()),
            reason: 'The host names what it expected.',
          );
        } else {
          expect(result.exitCode, 0, reason: '${result.stderr}');
          expect(installed.existsSync(), isTrue, reason: 'The checked collection must be installed.');
        }
      },
    );
  }

  // Harm: Porelo is taken off a server, and what came with Ansible stays there for good, named by nobody.
  for (final recorded in [true, false]) {
    test(
      recorded
          ? 'each package Ansible adds stands in the record before it is installed, one that was there does not'
          : 'where the record cannot be written, Ansible is not installed',
      () async {
        expect(await up(), Exit.done, reason: errors.toString());
        final install = remote.commands.singleWhere((command) => command.contains('ansible-galaxy collection install'));
        final work = Directory('${scratch.path}/remote-work')..createSync();
        final stubs = Directory('${scratch.path}/stubs')..createSync();
        final calls = File('${scratch.path}/calls');
        Future<void> stub(String tool, String body) async {
          File('${stubs.path}/$tool').writeAsStringSync('#!/bin/sh\n$body\n');
          await Process.run('chmod', ['+x', '${stubs.path}/$tool']);
        }

        for (final tool in ['cloud-init', 'install', 'ansible-galaxy']) {
          await stub(tool, 'exit 0');
        }
        await stub('tar', 'echo "tar \$*" >> ${calls.path}');
        await stub('python3', 'echo "python3 \$*" >> ${calls.path}; exit ${recorded ? 0 : 5}');
        await stub('apt-get', '''
case "\$*" in
  *--simulate*) cat <<'END'
Reading package lists...
Inst openssl [3.5.1-1] (3.5.2-1 Ubuntu:26.04 [amd64])
Inst python3-winrm (0.4.3-2 Ubuntu:26.04 [all])
Inst ansible-core (2.19.4-1 Ubuntu:26.04 [all])
Conf python3-winrm (0.4.3-2 Ubuntu:26.04 [all])
END
  ;;
  *) echo "apt-get \$*" >> ${calls.path} ;;
esac''');
        await File('${work.path}/collection.tar.gz').writeAsBytes(await collection.readAsBytes());
        final result = await Process.run(
          'bash',
          ['-c', install.replaceAll('/var/tmp/porelo-host', work.path)],
          environment: {'PATH': '${stubs.path}:${Platform.environment['PATH']}'},
        );
        const recorder = 'roles/base/files/porelo-host-added';
        expect(calls.readAsLinesSync(), [
          'tar --no-same-owner -xzf ${work.path}/collection.tar.gz -C ${work.path} $recorder',
          'apt-get update -q',
          'python3 -I ${work.path}/$recorder add package python3-winrm ansible-core',
          if (recorded) 'apt-get install -y -q --no-install-recommends ansible-core',
        ]);
        expect(result.exitCode, recorded ? 0 : 5, reason: '${result.stderr}');
      },
    );
  }

  // Harm: the preparation's folder stays on every server for good, or goes while another run plays from it.
  for (final (what, playing) in [('nothing', false), ('another run', true)]) {
    test(
      'while $what plays from it, the folder of the preparation ${playing ? 'stays' : 'goes'}, also after a failure',
      () async {
        remote.lines.clear();
        expect(await up(), isNot(Exit.done));
        expect(remote.commands.last, _removal);
        final work = Directory('${scratch.path}/remote-work')..createSync();
        File('${work.path}/inventory.yml').createSync();
        final play = playing
            ? await Process.start('bash', [
                '-c',
                'exec -a "ansible-playbook -c local -i ${work.path}/inventory.yml" sleep 30',
              ])
            : null;
        addTearDown(() => play?.kill());
        if (playing) await Future<void>.delayed(const Duration(milliseconds: 200));
        final result = await Process.run('bash', ['-c', _removal.replaceAll('/var/tmp/porelo-host', work.path)]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(work.existsSync(), playing);
      },
    );
  }

  // Harm: a local host account must not redirect privileged preparation writes through symlinks.
  for (final target in ['directory', 'collection.tar.gz', 'inventory.yml']) {
    test('preparation refuses a symlink at its $target upload path', () async {
      expect(await up(), Exit.done);
      final work = '${scratch.path}/remote-work';
      final outside = Directory('${scratch.path}/outside');
      await outside.create();
      if (target == 'directory') {
        await Link(work).create(outside.path);
      } else {
        await Directory(work).create();
        await Link('$work/$target').create('${outside.path}/untouched');
      }
      final command = remote.commands[1].replaceAll('/var/tmp/porelo-host', work);
      // Root ownership is the stand-in; symlinks are real filesystem entries.
      final result = await Process.run('bash', ['-c', "stat() { printf '%s' '0:700'; }\n$command"]);
      expect(result.exitCode, isNot(0), reason: 'An unsafe root upload destination must be refused.');
      expect(await File('${outside.path}/untouched').exists(), isFalse);
    });
  }
}

class _ReplacingRemote extends ScriptedRemote {
  _ReplacingRemote(super.lines, this.source);
  final File source;
  List<int>? copied;
  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String)? onLine,
  }) async {
    if (command == 'true') await source.writeAsBytes([42]);
    return super.run(host, user, command, input: input, onLine: onLine);
  }

  @override
  Future<RemoteResult> copy(String host, String user, String from, String to) async {
    if (to.endsWith('collection.tar.gz')) copied = await File(from).readAsBytes();
    return super.copy(host, user, from, to);
  }
}
