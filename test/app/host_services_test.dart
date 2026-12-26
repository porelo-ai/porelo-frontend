import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';

/// Every service a host can list, in the order and under the names porelo-host gives them.
const _listed = [
  HostService('forge-web', 3000, 'browser'),
  HostService('forge-git', 3001, 'git'),
  HostService('transport', 8448, 'messaging'),
  HostService('telemetry', 3310, 'browser'),
  HostService('otlp', 3311, 'telemetry'),
];

OrganizationHost _host(Iterable<HostService> services) => OrganizationHost(name: 'build', services: services.toList());

void main() {
  // Harm: a host's telemetry page is opened as its forge, or git is sent to it.
  test("each port is found in porelo-host's own list, whatever its order", () {
    for (final services in [_listed, _listed.reversed]) {
      final host = _host(services);
      expect((host.webPort, host.gitPort, host.matrixPort), (3000, 3001, 8448));
    }
    final telemetryAlone = _host(_listed.skip(3));
    expect((telemetryAlone.webPort, telemetryAlone.gitPort, telemetryAlone.matrixPort), (null, null, null));
    expect(_host(const [HostService('telemetry', 3310, 'browser'), HostService('web', 8081, 'browser')]).webPort, 8081);
  });

  // Harm: a second forge or homeserver listed first is opened, connected to and changed in place of the host's own.
  test("the host's own name goes before another service of the same kind, whatever the order", () {
    const others = [
      HostService('dashboard', 9000, 'browser'),
      HostService('backup', 3201, 'git'),
      HostService('archive', 8449, 'messaging'),
    ];
    for (final services in [
      [...others, ..._listed],
      [..._listed, ...others],
      [...others, ..._listed].reversed,
    ]) {
      final host = _host(services);
      expect((host.webPort, host.gitPort, host.matrixPort), (3000, 3001, 8448));
      final moved = HostService.changed(host.services, HostService.git, 3002);
      expect(moved, contains(const HostService('forge-git', 3002, 'git')));
      expect(moved, containsAll(others));
    }
  });

  // Harm: a change of one port takes another service off the card.
  test('a change leaves every other service as it stands', () {
    expect(HostService.changed(_listed, HostService.browser, null), _listed.skip(1));
    expect(HostService.changed(_listed.skip(3).toList(), HostService.browser, 3000).map((each) => '$each'), [
      'telemetry=3310:browser',
      'otlp=3311:telemetry',
      'forge-web=3000:browser',
    ]);
  });
}
