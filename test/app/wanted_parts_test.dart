import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/wanted_parts.dart';

void main() {
  OperatingSystem runs(String id, String version, [String processor = 'x86_64']) =>
      OperatingSystem(id: id, version: version, name: '$id $version', processor: processor);

  // Harm: an installation that breaks off halfway, since a part was asked for that this machine cannot have.
  test('each part is had only where it can run', () {
    List<WantedPart> can(OperatingSystem? system) => [
      for (final part in WantedPart.values)
        if (part.whyNot(system) == null) part,
    ];
    expect(can(runs('ubuntu', '26.04')), WantedPart.values);
    expect(can(runs('ubuntu', '26.04', 'aarch64')), [WantedPart.filter, WantedPart.chat, WantedPart.forge]);
    expect(can(runs('ubuntu', '26.10')), [WantedPart.filter, WantedPart.gvisor]);
    expect(can(runs('debian', '13')), [WantedPart.filter, WantedPart.gvisor]);
    expect(can(runs('fedora', '43')), [WantedPart.filter, WantedPart.gvisor]);
    expect(can(runs('almalinux', '10')), [WantedPart.filter]);
    expect(can(null), [WantedPart.filter]);
  });

  // Harm: what was ticked for one machine is installed on another that cannot have it.
  test('what was ticked before another machine was named does not reach it', () {
    final adding = AddMachine()
      ..address = '203.0.113.10'
      ..login = 'ubuntu'
      ..system = runs('ubuntu', '26.04')
      ..want(WantedPart.vms, wanted: true);
    expect(adding.wantedParts, [WantedPart.filter, WantedPart.forge, WantedPart.vms]);
    adding.address = '203.0.113.11';
    expect(adding.system, isNull);
    expect(adding.wantedParts, [WantedPart.filter]);
    adding.system = runs('debian', '13');
    expect(adding.wantedParts, [WantedPart.filter]);
  });

  test('VMs bring the forge and go with it', () {
    final wanted = WantedParts()..want(WantedPart.vms, wanted: true);
    final here = runs('ubuntu', '26.04');
    expect(wanted.on(here, organization: false), [WantedPart.filter, WantedPart.forge, WantedPart.vms]);
    wanted.want(WantedPart.forge, wanted: false);
    expect(wanted.on(here, organization: false), [WantedPart.filter]);
  });

  test('an organization gets the chat unless it says otherwise', () {
    final wanted = WantedParts();
    final here = runs('ubuntu', '26.04');
    expect(wanted.on(here, organization: true), [WantedPart.filter, WantedPart.chat]);
    wanted.want(WantedPart.chat, wanted: false);
    expect(wanted.on(here, organization: true), [WantedPart.filter]);
  });

  test('no agent is chosen in advance, and only one of Porelo can be', () {
    final wanted = WantedParts();
    expect(wanted.agents, isEmpty);
    expect(() => wanted.wantAgent('--with', wanted: true), throwsArgumentError);
    wanted
      ..wantAgent('porelo-agent-pi', wanted: true)
      ..wantAgent('porelo-agent-claude', wanted: true);
    expect(wanted.agents, ['porelo-agent-claude', 'porelo-agent-pi']);
  });
}
