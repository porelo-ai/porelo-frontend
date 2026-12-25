import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

const sshKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
Map<String, Object?> hostValues() => {
  'name': 'orchard',
  'address': '203.0.113.7',
  'ssh_port': 22,
  'ssh_host_key': sshKey,
  'services': {
    'forge': {'web_port': 8081, 'git_port': 8082},
    'matrix': {'port': 8083},
  },
};
void main() {
  // Harm: a server in a private network cannot finish when the reader demands retired host fields.
  test('Machines completion accepts a private address without retired fields', () {
    final host = PreparedHost.read({
      'address': '192.0.2.24',
      'ssh_host_key': sshKey,
      'homeserver': 'orchard',
      'services': [
        {'name': 'forge-web', 'port': 8080, 'opens': 'browser', 'socket': '/run/porelo-forge/web.sock'},
        {'name': 'forge-git', 'port': 2222, 'opens': 'git', 'socket': '/run/porelo-forge/git.sock'},
      ],
    }, hostName: 'orchard');
    expect(host.name, 'orchard');
    expect(host.sshPort, 22);
    expect(host.services, PreparedHost.defaultLocalServices);
    expect(host.address, '192.0.2.24');
  });

  // Harm: an obsolete field directs a newly prepared server's SSH connection to another service.
  test('Machines completion cannot override the preparation SSH port', () {
    final result = PreparedHost.read({...hostValues(), 'ssh_port': 2222, 'services': <Object?>[]}, hostName: 'orchard');
    expect(result.sshPort, 22);
  });

  // Harm: unusable SSH targets are accepted for signed host cards.
  for (final address in [
    '127.0.0.1',
    '0.0.0.0',
    '0.0.0.1',
    '224.0.0.1',
    '240.0.0.1',
    '255.255.255.255',
    '::ffff:0:1',
    '::ffff:ffff:ffff',
    'localhost',
    'orchard.localhost',
    '::1',
    '::',
    'ff02::1',
    '::ffff:7f00:1',
    '-oProxyCommand=x',
    '2001:db8::7%eth0',
  ]) {
    test('completion refuses unusable SSH address $address', () {
      expect(() => PreparedHost.read({...hostValues(), 'address': address}), throwsFormatException);
    });
  }

  // Harm: a saved card or given server by name or IPv6 address, which Core's card takes, stops reading back.
  for (final address in ['orchard.example.org', 'orchard', '2001:db8::7', '::ffff:c000:207', '203.0.113.7']) {
    test('a saved card reads back at $address', () {
      final saved = PreparedHost.read({...hostValues(), 'name': 'orchard', 'address': address});
      expect(saved.address, address);
      expect(PreparedHost.read(saved.stored).address, address);
    });
  }

  // Harm: Core's host card is misread, so its host is taken from another field than Core names it in, or an address
  // Core's card takes refuses every joinable project.
  test('Core\'s host card is read with Core\'s fields and every address form its card takes', () {
    Map<String, Object?> card(String address) => {
      'host': 'orchard',
      'address': address,
      'ssh_port': 2222,
      'ssh_host_key': sshKey,
      'services': {
        'forge': {'web_port': 8081, 'git_port': 8082},
        'matrix': {'port': 8083},
      },
      'signed_by': 'SHA256:${'A' * 43}',
    };
    for (final address in ['203.0.113.7', 'orchard.example.org', 'orchard', '2001:db8::7', '::1', '127.0.0.1']) {
      final host = PreparedHost.card(card(address));
      expect((host.name, host.address, host.sshPort), ('orchard', address, 2222), reason: address);
    }
    expect(() => PreparedHost.card({...card('203.0.113.7'), 'host': null, 'name': 'orchard'}), throwsFormatException);
    for (final address in ['', '0177.0.0.1', '127.1', 'a b', 'fe80::1%eth0', '[::1]', 'host:22', '-oProxy', 'x.0x7f']) {
      expect(() => PreparedHost.card(card(address)), throwsFormatException, reason: address);
    }
  });

  // Harm: invalid limits or port collisions can exhaust a host or connect to the wrong service.
  test('preparation settings reject invalid limits and round trip the optional role defaults', () {
    expect(const HostPreparationSettings().roleSettings, isEmpty);
    final choices = HostPreparationSettings.read({
      'forge_runner_capacity': 1,
      'forge_job_cpus': 1,
      'forge_job_memory': '768m',
      'forge_web_port': 3100,
      'forge_git_port': 3101,
      'matrix_port': 8548,
    });
    expect(HostPreparationSettings.read(choices.stored).stored, choices.stored);
    for (final patch in <Map<String, Object?>>[
      {'forge_runner_capacity': 0},
      {'forge_job_cpus': -1},
      {'forge_job_cpus': '1'},
      {'forge_job_memory': '768m;touch file'},
      {'forge_job_memory': '0m'},
      {'forge_web_port': 0},
      {'forge_git_port': 65536},
      {'matrix_port': 3000},
    ]) {
      expect(() => HostPreparationSettings.read(patch), throwsFormatException, reason: '$patch must not reach setup');
    }
  });

  // Harm: shell syntax or an extra authorized key reaches root's bootstrap command.
  test('bootstrap takes exactly one checked card key into a separate-terminal instruction', () {
    expect(
      hostRootBootstrapCommand(sshKey),
      contains("printf '%s\\n' '$sshKey' | sudo tee /root/.ssh/authorized_keys"),
    );
    expect(() => hostRootBootstrapCommand('$sshKey\n$sshKey'), throwsFormatException);
  });

  // Harm: a malformed service endpoint or host key redirects trust before publication.
  test('SSH completion round trips its checked public fields and rejects malformed endpoints', () {
    final json = <String, Object?>{
      'name': 'orchard',
      'address': '203.0.113.7',
      'ssh_port': 22,
      'ssh_host_key': sshKey,
      'services': {
        'forge': {'web_port': 3000, 'git_port': 3001},
        'matrix': {'port': 8448},
      },
    };
    final host = PreparedHost.read(json);
    expect(host.stored, json);
    expect(Step.fromLine(Step('host', StepState.host, host: host).toLine())!.host!.stored, json);
    for (final patch in <Map<String, Object?>>[
      {'ssh_port': '22'},
      {'ssh_port': 0},
      {'ssh_host_key': '$sshKey comment'},
      {'name': '../elsewhere'},
      {
        'services': {
          'forge': {'web_port': 3000, 'git_port': 3000},
          'matrix': {'port': 8448},
        },
      },
      {
        'services': {
          'forge': {'web_port': 3000},
          'matrix': {'port': 8448},
        },
      },
    ]) {
      expect(() => PreparedHost.read({...json, ...patch}), throwsFormatException);
    }
  });

  // Harm: malformed host endpoints can redirect a person's SSH connection or browser to another service.
  test('the SSH completion refuses missing or malformed public fields', () {
    for (final field in hostValues().keys) {
      final raw = hostValues()..remove(field);
      expect(() => PreparedHost.read(raw), throwsFormatException, reason: 'the completion must supply $field');
    }
    for (final invalid in [0, -1, 65536, '22']) {
      expect(() => PreparedHost.read({...hostValues(), 'ssh_port': invalid}), throwsFormatException);
    }
    expect(() => PreparedHost.read({...hostValues(), 'name': '-option'}), throwsFormatException);
    expect(() => PreparedHost.read({...hostValues(), 'ssh_host_key': 'ssh-ed25519 malformed'}), throwsFormatException);
    expect(
      () => PreparedHost.read({
        ...hostValues(),
        'services': {
          'forge': {'web_port': 8081, 'git_port': 8081},
          'matrix': {'port': 8083},
        },
      }),
      throwsFormatException,
    );
  });

  // Harm: a host without a forge given the limits of a forge it does not have.
  test('with the forge off, its job limits reach neither the role nor the check', () {
    const settings = HostPreparationSettings(features: ['matrix', 'filter'], forgeRunnerCapacity: 1, forgeJobCpus: 1);
    expect(settings.roleSettings, isEmpty);
    expect(hostCheckChoices(settings).containsKey('jobs'), isFalse);
    expect(hostCheckChoices(settings).containsKey('job_cpus'), isFalse);
    expect(hostCheckChoices(settings)['forge'], isFalse);
  });

  // Harm: the collection stops a run on a feature set it refuses, after the machine was already reached.
  test('the features are refused by name for vm-pool without kvm, an unknown one and one named twice', () {
    String refusal(HostPreparationSettings settings) {
      try {
        settings.check();
      } on FormatException catch (error) {
        return error.message;
      }
      return 'accepted';
    }

    expect(
      refusal(const HostPreparationSettings(features: ['matrix', 'forge', 'vm-pool', 'filter'], vmPool: VmPool())),
      allOf(contains('vm-pool'), contains('kvm')),
    );
    expect(refusal(const HostPreparationSettings(features: ['matrix', 'chess'])), contains('chess'));
    expect(
      refusal(const HostPreparationSettings(features: ['matrix', 'forge', 'forge'])),
      contains('forge is named twice'),
    );
    expect(
      refusal(
        const HostPreparationSettings(
          features: ['forge', 'kvm', 'vm-pool'],
          vmPool: VmPool(systems: []),
        ),
      ),
      contains('at least one system'),
    );
    expect(
      refusal(const HostPreparationSettings(features: ['forge', 'kvm', 'vm-pool'], vmPool: VmPool(accounts: 9))),
      contains('1 to 8 accounts'),
    );
    expect(
      refusal(
        const HostPreparationSettings(
          features: ['forge', 'kvm', 'vm-pool'],
          vmPool: VmPool(systems: ['arch']),
        ),
      ),
      contains('arch'),
    );
    expect(refusal(const HostPreparationSettings(features: ['forge'], vmPool: VmPool())), contains('vm-pool'));
    expect(refusal(const HostPreparationSettings(features: [])), 'accepted', reason: 'no feature at all installs none');
    expect(
      refusal(
        const HostPreparationSettings(
          features: ['matrix', 'forge', 'kvm', 'vm-pool', 'filter'],
          vmPool: VmPool(systems: ['ubuntu', 'fedora'], accounts: 8),
        ),
      ),
      'accepted',
    );
    expect(
      () => HostPreparationSettings.fromArguments(['--features', 'matrix,chess']),
      throwsFormatException,
      reason: 'a host command never passes on a feature the collection does not know',
    );
  });

  // Harm: a host set up before features were named is set up again without its forge, or with one it never had.
  test('an older record with the forge off reads as matrix and filter, with kvm as all four but the pool', () {
    expect(HostPreparationSettings.read({'forge': false}).features, ['matrix', 'filter']);
    expect(HostPreparationSettings.read({'kvm': true}).features, ['matrix', 'forge', 'kvm', 'filter']);
    expect(HostPreparationSettings.read({'forge': true, 'kvm': true}).vmPool, isNull);
    expect(HostPreparationSettings.read(<String, Object>{}).features, ['matrix', 'forge', 'filter']);
    final carried = HostPreparationSettings.read({'forge': false}).stored;
    expect(carried['features'], ['matrix', 'filter']);
    expect(carried.keys, isNot(anyOf(contains('forge'), contains('kvm'))), reason: 'never both forms written');
  });

  // Harm: a host asked for gVisor never gets it, or one set up as before asks for something new.
  test('gvisor stands last where it is chosen, alone too, and is off unless chosen', () {
    final chosen = const HostPreparationSettings().withFeatures(['gvisor', 'filter', 'matrix']);
    expect(chosen.features, ['matrix', 'filter', 'gvisor']);
    expect(chosen.check, returnsNormally);
    expect(const HostPreparationSettings(features: ['gvisor']).check, returnsNormally);
    expect(HostPreparationSettings.read(chosen.stored).stored, chosen.stored);
    expect(chosen.arguments, containsAllInOrder(['--features', 'matrix,filter,gvisor']));
    expect(const HostPreparationSettings().features, ['matrix', 'forge', 'filter']);
  });

  // Harm: a retried setup installs other features than the person chose.
  test('the features and the pool round trip through the saved record and the arguments', () {
    const chosen = HostPreparationSettings(
      features: ['matrix', 'forge', 'kvm', 'vm-pool', 'filter'],
      vmPool: VmPool(systems: ['fedora'], accounts: 3),
    );
    expect(HostPreparationSettings.read(chosen.stored).stored, chosen.stored);
    expect(HostPreparationSettings.fromArguments(chosen.arguments).stored, chosen.stored);
    expect(
      chosen.arguments,
      containsAllInOrder([
        '--features',
        'matrix,forge,kvm,vm-pool,filter',
        '--vm-pool-systems',
        'fedora',
        '--vm-pool-accounts',
        '3',
      ]),
    );
    const none = HostPreparationSettings(features: []);
    expect(HostPreparationSettings.fromArguments(none.arguments).features, isEmpty);
    expect(const HostPreparationSettings().withFeatures(['filter', 'vm-pool', 'kvm', 'forge']).features, [
      'forge',
      'kvm',
      'vm-pool',
      'filter',
    ]);
  });

  // Harm: a changed feature or a retry drops the number of people, and the next setup shrinks the host.
  test('the number of people stays with changed features, a saved record and the arguments', () {
    const chosen = HostPreparationSettings(people: 5);
    expect(HostPreparationSettings.read(chosen.stored).people, 5);
    expect(HostPreparationSettings.fromArguments(chosen.arguments).people, 5);
    expect(chosen.withFeatures(['matrix']).people, 5);
    expect(chosen.withPeople(7).people, 7);
    expect(chosen.withPeople(null).people, isNull, reason: 'left out, the host works it out');
    expect(HostPreparationSettings.read(<String, Object?>{}).people, isNull, reason: 'a record from before');
  });

  // Harm: taking Porelo off a host fails on an option down does not know, and a forge's role is told of people.
  test('the number of people reaches neither the take-down nor the forge limits', () {
    const chosen = HostPreparationSettings(people: 5);
    expect(chosen.arguments, containsAllInOrder(['--people', '5']));
    expect(chosen.featureArguments, isNot(contains('--people')));
    expect(chosen.roleSettings, isEmpty);
  });

  // Harm: a host is laid out for nobody, or for a number read out of something that is none.
  test('a number of people that is no whole number above 0 is refused from a record and the arguments', () {
    for (final refused in <Object>[0, -1, 1.5, 'three', '3', true]) {
      expect(() => HostPreparationSettings.read({'people': refused}), throwsFormatException, reason: '$refused');
    }
    for (final refused in ['0', '-1', '1.5', 'three', '']) {
      expect(
        () => HostPreparationSettings.fromArguments(['--people', refused]),
        throwsFormatException,
        reason: refused,
      );
    }
    expect(() => const HostPreparationSettings(people: 0).check(), throwsFormatException);
  });
}
