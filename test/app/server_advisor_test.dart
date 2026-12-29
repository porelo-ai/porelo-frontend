import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/server_advisor.dart';

/// Holds the advisor to the rule of porelo-host's page. Harm: a person rents a server too small for the work, or the
/// two name different ones for the same work.
void main() {
  final examples = (jsonDecode(File('test/fixtures/server-advisor-examples.json').readAsStringSync()) as List<Object?>)
      .cast<Map<String, Object?>>();

  test('the worked examples are there, and end in every size and beyond', () {
    expect(examples, hasLength(57));
    expect({for (final example in examples) example['size']}, {'S', 'M', 'L', 'XL', 'XXL', null});
  });

  for (final example in examples) {
    final people = example['people']! as int;
    final agents = example['agents']! as int;
    final builds = example['builds']! as int;
    final vms = example['vms']! as int;
    final forgejo = example['forgejo']! as bool;
    final kind = switch (example['buildGb']) {
      3.0 => BuildKind.java,
      5.0 => BuildKind.nativeImage,
      final other => throw StateError('no kind of build counts $other GB'),
    };
    final server = example['size'] ?? 'no size';
    test(
      '$people people, $agents agents, $builds builds of ${kind.name}, $vms VMs${forgejo ? ', Forgejo' : ''}: $server',
      () {
        final work = ServerWork(people: people, agents: agents, builds: builds, vms: vms, kind: kind, forgejo: forgejo);
        expect(
          {'cpus': work.cpus, 'memoryGb': work.memoryGb, 'diskGb': work.diskGb, 'size': work.size?.label},
          {
            'cpus': example['cpus'],
            // The examples hold two decimals.
            'memoryGb': closeTo(example['memoryGb']! as num, 0.005 + 1e-9),
            'diskGb': example['diskGb'],
            'size': example['size'],
          },
        );
      },
    );
  }

  // The most agents each size carries for one person, a third of them building; null where it carries none.
  const most = [
    (work: 'agents only', forgejo: false, vms: 0, agents: [6, 12, 24, 48, 94]),
    (work: 'with Forgejo', forgejo: true, vms: 0, agents: [null, 5, 18, 42, 90]),
    (work: 'with two VMs', forgejo: false, vms: 2, agents: [null, null, 16, 38, 78]),
    (work: 'with both', forgejo: true, vms: 2, agents: [null, null, 12, 31, 72]),
  ];
  for (final row in most) {
    test('each size carries its most agents and no more, ${row.work}', () {
      final carried = <ServerSize?, int>{};
      for (var agents = 1; agents <= 100; agents++) {
        carried[ServerWork(agents: agents, vms: row.vms, forgejo: row.forgejo).size] = agents;
      }
      expect([for (final size in ServerSize.values) carried[size]], row.agents);
      expect(carried[null], 100, reason: 'beyond the largest size no size carries it');
    });
  }

  test('a third of the agents build, rounded up, until the person sets the builds', () {
    expect(
      [
        for (final agents in [1, 3, 4, 15, 100]) ServerWork(agents: agents).builds,
      ],
      [1, 1, 2, 5, 34],
    );
    expect(const ServerWork(agents: 15, builds: 9).builds, 9);
  });

  test('a VM always asks for a physical server', () {
    for (final kind in BuildKind.values) {
      for (final forgejo in [false, true]) {
        for (final agents in [1, 15, 60]) {
          expect(ServerWork(agents: agents, vms: 1, kind: kind, forgejo: forgejo).reason, ServerReason.vms);
        }
      }
    }
  });

  test('without a VM the size, a native image, Forgejo and the builds decide the kind of server', () {
    expect(const ServerWork(agents: 94).reason, ServerReason.largest);
    expect(const ServerWork(kind: BuildKind.nativeImage).reason, ServerReason.nativeImage);
    expect(const ServerWork(forgejo: true).reason, ServerReason.severalBuilds);
    expect(const ServerWork(builds: 2).reason, ServerReason.severalBuilds);
    expect(const ServerWork(agents: 3).reason, ServerReason.oneBuild);
  });

  test('it is said where only the share of the memory asks for a larger size', () {
    // Two people with Forgejo: the sums of five agents fit M, the share of each person does not.
    expect(const ServerWork(people: 2, agents: 5, forgejo: true).sizeReason, SizeReason.sharePerPerson);
    expect(const ServerWork(people: 2, agents: 4, forgejo: true).sizeReason, isNot(SizeReason.sharePerPerson));
    expect(const ServerWork(people: 20, vms: 1).sizeReason, SizeReason.shareOfVms);
    // Beyond the largest size: by the share with VMs, by the disk without.
    expect(const ServerWork(agents: 79, vms: 2).sizeReason, SizeReason.sharePerPerson);
    expect(const ServerWork(agents: 95).sizeReason, SizeReason.disk);
  });

  test('the smallest size needs no reason, and the memory comes before the CPUs and those before the disk', () {
    expect(const ServerWork().sizeReason, isNull);
    // 7 agents: 18 GB, 6 CPUs and 130 GB of disk on M.
    expect(const ServerWork(agents: 7).sizeReason, SizeReason.memory);
    expect(const ServerWork(agents: 13).sizeReason, SizeReason.cpus);
    expect(const ServerWork(agents: 13, builds: 1).sizeReason, SizeReason.disk);
  });

  test('a kind of build that was not measured counts as Java', () {
    final unmeasured = BuildKind.values.where((kind) => !kind.measured);
    expect(unmeasured, [BuildKind.other]);
    expect(unmeasured.single.countedGb, BuildKind.java.countedGb);
  });
}
